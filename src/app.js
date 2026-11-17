import { appendFileSync, existsSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { createInterface as createPrompt } from 'node:readline/promises';
import { setTimeout as delay } from 'node:timers/promises';
import { assistantPlayer, assistantPrivacyLine, brainLine } from './assistant.js';
import { commandBlock, consoleLog, helpHint, moment, say } from './console-format.js';
import { Recogniser, pingTable, waitForSupportedTable } from './attach.js';
import { BrainPort, brainFilePath, defaultBrainPort } from './brain.js';
import { Bridge } from './bridge.js';
import { chooseFlammeRougeModel, chooseRulesBased, defaultFlammeRougeSettings, flammeRougeResources } from './flamme-rouge.js';
import { FlammeRougeSession } from './fr-session.js';
import { GameMemory, countOldHistory, describeMemory, gameFolder, isGameId, memoryHome as memoryHomePath, oldHistoryName } from './game-memory.js';
import { knownPacks, packFor } from './game-packs.js';
import {
  agreeHorrifiedRules, chooseHorrifiedModel, chooseHorrifiedRules, consentQuestion, defaultHorrifiedSettings, horrifiedAdapter, horrifiedResources,
} from './horrified.js';
import {
  campaignKeeper, chooseImperial, chooseSuggested, imperialAssaultAdapter, imperialAssaultResources, imperialBrainLine, imperialPrivacyLine,
  parseFact, parseHeroes, rebelSeatProblem,
} from './imperial-assault.js';
import { isPlayGroup, loadCampaign as loadCampaignRecord } from './ia-campaign.js';
import { MultiSeatSession, parseMonsters, parseSeats } from './multi-seat.js';
import { historyRecord } from './history.js';
import { flammeRougeSettingsFrom, horrifiedSettingsFrom, rememberedItems, saveLearnedItems, testedModels } from './learnings.js';
import { createHandover, freeBorrowed } from './handover.js';
import { borrowOllama, checkPinnedModel, defaultModel, listLoadedModels, pinnedRelease, selectLocalPlayer } from './local-models.js';
import { chooseBaseline, chooseOllama, pickOllama, preloadOllama, publicDescription, signalRunSampleTurns } from './player.js';
import { Strain, defaultResources, measureHardware, startTableWatch } from './resources.js';
import { Session, signalRunResources } from './session.js';
import { playerChoice, readSettings, saveSetting, settingsPath } from './settings.js';
import { createStatus } from './buddy-status.js';
import { gameStartOptions, horrifiedMonsters, seatColours } from './saved-defaults.js';
import { startLoadingBar } from './startup-progress.js';
import { chatModes, TableChat, talkOllama } from './table-chat.js';
import { chatProfiles } from './table-chat-games.js';
import { isStudyCommand, runStudyCommand } from './mod-study/command.js';
import { studyLine, tableInteractionsOf } from './mod-study/memory.js';
import { explainOllama } from './tutor.js';

// The launcher: recognise the loaded table first, then choose a player, then run that game's loop.
// A Flamme Rouge session that loses its table agent (for example, another table was loaded) goes
// back to recognising the table. Signal Run runs as it always has, until the player types stop.
//
// Before a local model starts, Buddy measures what the PC can spare and keeps the game's reserve free
// (docs/resource-awareness.md). The rules-based Buddy needs no graphics memory, so --baseline measures nothing.
// While playing, both loops pause once if the table answers slowly or graphics memory runs low.
//
// Choosing the player (docs/desktop-assistants.md): what the player asked for (--baseline, --assistant or
// TTS_BUDDY_MODEL), then a local model that fits without unloading anything and passes its sample turn, then a
// desktop assistant that is connected, then a local model that fits once another app's model is unloaded (only with
// the player's permission, docs/resource-awareness.md "Making room"), then the rules-based player, which always
// works. One plain line says which, and why. An assistant comes before unloading anyone else's model because it
// costs the PC nothing and disturbs no other app.
//
// Each game adapter brings its resources block, the player it needs ('any', or 'assistant' for a game a local
// model can't play well) and, optionally, its own start-up sample turns. Flamme Rouge has none yet, so its
// start-up check is the Signal Run turn, as before.
const defaultGames = {
  'signal-run': { resources: signalRunResources, player: 'any', sampleTurns: signalRunSampleTurns },
  'flamme-rouge': { resources: flammeRougeResources, player: 'any' },
  horrified: { resources: horrifiedResources, player: 'any' },
  'imperial-assault': { resources: imperialAssaultResources, player: 'any' },
};
const gameNames = { 'signal-run': 'Signal Run', 'flamme-rouge': 'Flamme Rouge', horrified: 'Horrified', 'imperial-assault': 'Imperial Assault' };

const rulesPlayer = () => ({ label: 'deterministic', kind: 'rules', choose: async snapshot => chooseBaseline(snapshot) });

export async function runBuddy({
  argv = process.argv.slice(2), env = process.env, stdin = process.stdin, stdout = process.stdout,
  log = consoleLog(), error = console.error, bridge = new Bridge(), loadSource, sleep = delay,
  pollMs = 1000, recheckMs = 3000, historyFile, selectPlayer = selectLocalPlayer,
  measure = options => measureHardware(options), strain: strainOptions = {}, games = defaultGames,
  brainPort = defaultBrainPort, brainFile = brainFilePath({ env }), assistantTimeoutMs = 60_000,
  memoryHome = memoryHomePath({ env }), oldHistoryFile = oldHistoryName,
  // One typed answer to a start-up or stop question, or undefined without a console to ask on.
  ask = stdin.isTTY && stdout.isTTY ? question => askConsole(stdin, stdout, question) : undefined,
  // How long Buddy waits at start-up for an assistant when another app's model takes the room.
  assistantWaitMs = 120_000,
  // What each local provider has loaded now (read-only), for the mid-game hand-over.
  listLoaded = () => listLoadedModels({ lmStudioKey: env.TTS_BUDDY_LM_STUDIO_API_KEY, unslothKey: env.TTS_BUDDY_UNSLOTH_API_KEY }),
  // Where Buddy tells the settings page how it is doing (src/buddy-status.js). Only start-buddy.cmd's Buddy writes one.
  statusFile,
} = {}) {
  // Studying a mod's scripts (docs/mod-study.md) needs no table, so it comes first too.
  if (isStudyCommand(argv)) return runStudyCommand({ argv, env, home: memoryHome, log, error, stdin });
  // Resetting or forgetting a game's memory needs nothing else, so it comes first.
  for (const [flag, action] of [['--reset-learnings', 'reset'], ['--forget-game', 'forget']]) {
    const at = argv.indexOf(flag);
    if (at >= 0) return manageMemory({ action, game: argv[at + 1], home: memoryHome, oldHistoryFile, stdin, log, error });
  }
  // The settings page (docs/settings-page.md): its status file, and the saved settings start-up uses as defaults.
  // A flag given at start-up always wins over a saved setting.
  const status = statusFile ? createStatus({ file: statusFile }) : null;
  if (status) {
    log = status.wrap(log);
    error = status.wrap(error);
  }
  const savedSettings = readSettings(memoryHome);
  const savedPlayer = playerChoice(savedSettings);
  const baseline = argv.includes('--baseline');
  const assistant = argv.includes('--assistant');
  // --local means "let Buddy choose a local player itself": start-buddy.cmd always passes it. It stops the
  // "Set TTS_BUDDY_MODEL" error below, and with TTS_BUDDY_OLLAMA_URL set it pins and preloads the default model.
  const local = argv.includes('--local');
  // Permission to unload another app's model to make room: for this start, or saved in Buddy's settings.
  const mayUnload = () => argv.includes('--may-unload-models') || env.TTS_BUDDY_MAY_UNLOAD === '1' || readSettings(memoryHome).mayUnloadModels === true;
  const customUrl = env.TTS_BUDDY_OLLAMA_URL;
  const model = env.TTS_BUDDY_MODEL || (local && customUrl ? defaultModel : undefined);
  const baseUrl = customUrl || 'http://127.0.0.1:11434';
  if (!baseline && !local && !model && !assistant) {
    error('Set TTS_BUDDY_MODEL to an installed local Ollama model, or start with --baseline.');
    return 1;
  }
  // --seats Red=person,Blue=buddy,... for a game with several seats (docs/multi-seat.md). A Buddy seat may name its
  // player, as Blue=buddy:rules; otherwise every Buddy seat uses the player chosen in the usual order.
  let seats = { assign: {}, players: {} };
  // --monsters dracula,creature: which Monsters, and so how hard, sent with the table's start (docs/multi-seat.md).
  let monsters;
  // --heroes Blue=fenn,Red=gaarkhan: which hero each Imperial Assault Rebel seat plays, sent with the table's start.
  let heroes;
  // --campaign <group>: start or carry on the Imperial Assault campaign kept for that play group (docs/imperial-assault.md).
  let campaignGroup;
  // --guided: a guided first game, where the table pauses before each turn and each Monster Phase step and Buddy
  // explains each pause (docs/notes/horrified-agent.md, Teaching).
  let guided = argv.includes('--guided');
  // Imperial Assault's Black seat sees the Empire's secrets, so while Buddy plays it the shared window shows neither the
  // assistant's reasons nor the question page's address (its key opens Black's questions). Known from the table, or
  // earlier from --campaign or --heroes.
  let secret = argv.includes('--campaign') || argv.includes('--heroes');
  // Buddy in the table chat (docs/table-chat.md): --chat on|quiet|off and --no-taunts. Without --chat, chat is on, and
  // quiet in a guided or teaching game.
  const chatOptions = { mode: null, taunts: !argv.includes('--no-taunts') };
  try {
    const chatAt = argv.indexOf('--chat');
    if (chatAt >= 0) {
      chatOptions.mode = String(argv[chatAt + 1] ?? '').toLowerCase();
      if (!chatModes.includes(chatOptions.mode)) throw Error('Say how much Buddy talks in the table chat: --chat on, --chat quiet or --chat off.');
    }
    const seatsAt = argv.indexOf('--seats');
    if (seatsAt >= 0) seats = parseSeats(argv[seatsAt + 1], seatColours);
    const monstersAt = argv.indexOf('--monsters');
    if (monstersAt >= 0) monsters = parseMonsters(argv[monstersAt + 1], horrifiedMonsters);
    const heroesAt = argv.indexOf('--heroes');
    if (heroesAt >= 0) heroes = parseHeroes(argv[heroesAt + 1]);
    const campaignAt = argv.indexOf('--campaign');
    if (campaignAt >= 0) {
      campaignGroup = String(argv[campaignAt + 1] ?? '').toLowerCase();
      if (!isPlayGroup(campaignGroup)) throw Error('Name the play group after --campaign, in lower-case letters, digits and dashes, for example --campaign friday-group.');
    }
  } catch (problem) {
    error(problem.message);
    return 1;
  }
  // What the flags gave, before each game's saved defaults fill in the rest (src/saved-defaults.js).
  const fromFlags = { seats, monsters, heroes, guided, campaignGroup };
  // A saved player choice applies only when no flag or TTS_BUDDY_MODEL chose the player.
  const order = baseline || assistant || model ? null : savedPlayer.order;

  try {
    await bridge.start();
  } catch {
    error('Cannot listen on 127.0.0.1:39998. Close another external editor or Buddy instance.');
    return 1;
  }

  let stopped = false;
  const isStopped = () => stopped;
  const stop = () => { stopped = true; };
  let input;
  let onLine = () => {};
  const setLine = handler => { onLine = handler; };
  const listen = () => {
    input = createInterface({ input: stdin, output: stdout });
    input.on('line', line => onLine(line));
  };
  // A question on the console (at start-up, or when Buddy frees a model mid-game) stops Buddy reading commands
  // meanwhile. The command handler is put back afterwards.
  const withoutInput = async work => {
    const previous = onLine;
    setLine(() => {});
    input.close();
    try {
      return await work();
    } finally {
      listen();
      setLine(previous);
    }
  };
  // Each game's memory (docs/game-memory.md) is opened once, when its table is first recognised. Its public
  // history goes in its folder; historyFile, when given, sends it to that one file instead.
  const memories = new Map();
  let memory = null;
  let flammeRougeSettings = defaultFlammeRougeSettings;
  let horrifiedSettings = defaultHorrifiedSettings;
  const openMemory = game => {
    if (!memories.has(game)) {
      const opened = GameMemory.open({ home: memoryHome, pack: packFor(game, gameNames[game]), report: log });
      memories.set(game, opened);
      if (game === 'flamme-rouge') {
        const loaded = flammeRougeSettingsFrom(opened);
        flammeRougeSettings = loaded.settings;
        log(loaded.line);
      }
      if (game === 'horrified') {
        const loaded = horrifiedSettingsFrom(opened);
        horrifiedSettings = loaded.settings;
        log(loaded.line);
      }
    }
    memory = memories.get(game);
  };
  let historyError = false;
  const appendHistory = entry => {
    if (historyError || (!historyFile && !memory)) return;
    try {
      if (historyFile) appendFileSync(historyFile, JSON.stringify(entry) + '\n', 'utf8');
      else memory.appendHistory(entry);
    } catch {
      historyError = true;
      error('Could not write the local turn history.');
    }
  };
  const showMemory = game => {
    log('');
    for (const line of describeMemory(memory, { oldHistory: countOldHistory(oldHistoryFile, game), title: gameNames[game] })) log(line);
  };

  const recogniser = new Recogniser({ bridge, ...(loadSource && { loadSource }) });
  let player;
  // The local model Buddy chose, whose release runs at most once: at a hand-over, at baseline or when Buddy stops.
  let own;
  // Moves Buddy's moves from its local model to a desktop assistant mid-game (src/handover.js).
  let handover = null;
  // Put back models of another app's that Buddy unloaded (to make room, or after using them), when Buddy stops.
  const restores = [];
  let hardware = null;
  let previous;
  let brain = null;
  let brainSaid = false;
  // Typing baseline hands the rest of the game to the rules-based player. A local model is released, since the
  // rules-based player needs no graphics memory.
  const switchToRules = () => {
    player = rulesPlayer();
    handover?.stop();
    void releaseModel(own, log);
  };
  const context = { bridge, log, error, appendHistory, setLine, isStopped, stop, sleep, pollMs, switchToRules, showMemory, chatOptions };
  // The back-off watcher for each session. The graphics memory check only runs for a model on this PC.
  // With a local model and the brain port open, the hand-over decides what a low reading means.
  const watch = () => {
    const strain = new Strain({
      ...strainOptions,
      // A graphics-only reading: the processor sample would hold up Buddy's move.
      ...(player.usesGraphics && hardware?.graphics && { readGraphics: async () => (await measure({ processorMs: 0 }))?.graphics ?? null }),
    });
    if (handover) {
      const read = strain.memory.bind(strain);
      strain.memory = async () => handover.check(await read());
    }
    return strain;
  };
  try {
    listen();
    // The old shared history file is still read by the memory command, but no longer written.
    if (existsSync(oldHistoryFile)) {
      log(`Buddy found its old history file, ${oldHistoryName}, and left it in place. It still reads it, but new records now go in each game's memory folder.`);
    }
    // The brain port opens at start-up whenever an assistant may play: when asked for, when Buddy chooses the
    // player itself, so an assistant can connect before the choice is made, and beside a pinned model, so one can
    // take over mid-game if the graphics card runs short.
    if (!baseline) {
      try {
        brain = await BrainPort.open({ port: brainPort, file: brainFile, onReason: reason => { if (!secret) log(`Buddy says: ${reason}`); } });
      } catch {
        if (assistant) {
          error('Buddy could not open its port for a desktop assistant on 127.0.0.1.');
          return 1;
        }
        log('Buddy could not open its port for a desktop assistant, so it will not offer one this time.');
      }
    }
    while (!stopped) {
      setLine(line => {
        if (/^(stop|quit)$/i.test(line.trim())) stop();
        else log('Buddy is looking for a table it can play. Type stop to quit.');
      });
      status?.set({ state: 'looking', game: null, seats: null });
      const table = await waitForSupportedTable({ recogniser, log, sleep, stopped: isStopped, recheckMs });
      if (!table) break;
      brain?.setGame(gameNames[table.game] ?? null);
      // This game's saved defaults from the settings page, where no flag was given (src/saved-defaults.js).
      ({ seats, monsters, heroes, guided, campaignGroup } = gameStartOptions({ game: table.game, argv, settings: savedSettings, base: fromFlags, chatOptions, log }));
      status?.set({ state: 'attached', game: gameNames[table.game] ?? table.game, seats: Object.keys(seats.assign).length ? seats.assign : null });
      if (table.game === 'imperial-assault') {
        secret = true;
        // Before a player is chosen: a Rebel seat can't share the Empire's model or assistant.
        const refused = rebelSeatProblem(seats);
        if (refused) {
          error(refused);
          return 1;
        }
      }
      // Said once the game is known, so Imperial Assault's line can leave out the question page's address.
      if (brain && !brainSaid) {
        brainSaid = true;
        log(secret ? imperialBrainLine(brain) : brainLine(brain));
      }
      openMemory(table.game);
      // What Buddy knows about this table's mod (docs/mod-study.md), in one line here and on the settings page.
      const study = studyLine(tableInteractionsOf(memory)[0] ?? null);
      log(study);
      status?.set({ study });
      if (!player) {
        const known = games[table.game] ?? { resources: defaultResources, player: 'any' };
        // The models this game's memory lists as tested come first among those that fit (docs/game-memory.md).
        const tested = testedModels(memory);
        const game = tested.length ? { ...known, resources: { ...known.resources, testedModels: tested } } : known;
        const reading = options => measure(options).catch(() => ({ graphics: null, problem: 'nvidia-smi gave no reading' }));
        // Measured only when a local model may play: one pinned with TTS_BUDDY_MODEL, or one Buddy looks for.
        if (!baseline && !assistant && (model || game.player !== 'assistant')) hardware = await reading();
        player = await preparePlayer({
          baseline, assistant, local, model, baseUrl, env, stdin, stdout, log, error, selectPlayer, hardware, ...game,
          need: game.player, measure: reading, brain, assistantTimeoutMs, withoutInput, setLine, isStopped, stop,
          mayUnload, ask, memoryHome, assistantWaitMs, restores, secret,
          order, preferModel: savedPlayer.model, assistantWhenShort: savedPlayer.assistantWhenShort,
          // The table is attached by now, so the start-up check can time its answers while a model thinks.
          watchTable: () => startTableWatch({ ping: pingTable(bridge, table.game), ...strainOptions }),
        });
        if (!player) return stopped ? 0 : 1;
        status?.set({ player: player.label });
        if (player.restore) restores.push(player.restore);
        own = player.release ? { ...player, release: once(player.release) } : player;
        // A local model on this PC can hand its moves to an assistant mid-game. The models loaded now are known, so
        // only one loaded later counts as another app's new model. The settings page can turn this off, and a saved
        // player order without an assistant leaves it out.
        if (own.kind === 'model' && own.usesGraphics && brain && savedPlayer.assistantWhenShort && (!order || order.includes('assistant'))) {
          const known = await Promise.resolve().then(listLoaded).catch(() => []);
          handover = createHandover({
            model: own, brain, log, listLoaded, known: Array.isArray(known) ? known : [],
            measure: () => measure({ processorMs: 0 }), mayUnload, onRestore: restore => restores.push(restore),
            ...(ask && { ask: question => withoutInput(() => ask(question)) }),
            useAssistant: () => {
              log(secret ? imperialPrivacyLine : assistantPrivacyLine);
              return assistantPlayer({ brain, timeoutMs: assistantTimeoutMs });
            },
          });
          player = handover.player;
        }
        // An unused port is closed straight away.
        if (!handover && player.kind !== 'assistant' && brain) {
          await brain.close();
          brain = null;
        }
      }
      if (table.game === 'signal-run') {
        await runSignalRun({ ...context, player, strain: watch() });
        break;
      }
      // Each request carries the protocol version the recognised game uses.
      recogniser.client.protocol = table.protocol ?? 1;
      if (table.protocol === 2 && table.game === 'imperial-assault') {
        const session = await runImperialAssault({ ...context, client: recogniser.client, hello: table.hello, strain: watch(), seats, heroes, player, campaignGroup, memoryHome });
        if (!session.lost) break;
        log('Buddy lost touch with its helper on the table and will look at the table again.');
        continue;
      }
      if (table.protocol === 2) {
        const session = await runHorrified({ ...context, player, client: recogniser.client, hello: table.hello, strain: watch(), seats, monsters, guided, memory, settings: horrifiedSettings });
        if (!session.lost) break;
        log('Buddy lost touch with its helper on the table and will look at the table again.');
        continue;
      }
      previous = await runFlammeRouge({
        ...context, player, client: recogniser.client, hello: table.hello, previous, strain: watch(), settings: flammeRougeSettings,
      });
      if (!previous.lost) break;
      log('Buddy lost touch with its helper on the table and will look at the table again.');
    }
    return 0;
  } finally {
    input?.close();
    await releaseModel(own, log);
    // Buddy's own model is unloaded first, so the other app's model has its room back.
    for (const restore of restores) await restoreModel(restore, { log, permitted: mayUnload(), ask });
    await brain?.close();
    bridge.close();
    status?.close();
  }
}

// When Buddy stops it reloads another app's model it unloaded: at once with the saved permission, otherwise after
// a yes. A failure is one plain line and never stops Buddy from exiting.
async function restoreModel(restore, { log, permitted, ask }) {
  if (!restore) return;
  try {
    await restore({ report: log, permitted, ask });
  } catch (failure) {
    log(`Buddy could not reload the model it unloaded (${failure?.message ?? failure}). Load it again yourself if another app needs it.`);
  }
}

// Runs a release at most once, however many times it is called.
function once(work) {
  let done;
  return (...args) => (done ??= Promise.resolve().then(() => work(...args)));
}

async function askConsole(stdin, stdout, question) {
  const prompt = createPrompt({ input: stdin, output: stdout });
  try {
    return await prompt.question(question);
  } finally {
    prompt.close();
  }
}

// When Buddy stops it unloads a model it loaded itself. A failed unload never stops Buddy from exiting.
async function releaseModel(player, log) {
  if (!player?.release) return;
  try {
    await player.release(log);
  } catch (failure) {
    log(`Buddy could not unload its model (${failure?.message ?? failure}). Unload it yourself if you don't need it.`);
  }
}

// A model on another machine (TTS_BUDDY_OLLAMA_URL) uses none of this PC's graphics memory.
function onThisPc(url) {
  try {
    return ['127.0.0.1', 'localhost', '[::1]', '::1'].includes(new URL(url).hostname);
  } catch {
    return false;
  }
}

const needLine = 'This game needs a desktop assistant to play well.';

async function preparePlayer({
  baseline, assistant, local, model, baseUrl, env, stdin, stdout, log, error, selectPlayer, hardware, resources, sampleTurns,
  measure, watchTable, need, brain, assistantTimeoutMs, withoutInput, setLine, isStopped, stop, mayUnload, ask, memoryHome,
  assistantWaitMs, restores = [], secret = false, order = null, preferModel = null, assistantWhenShort = true,
}) {
  const needsAssistant = need === 'assistant';
  // The privacy line is said once, when Buddy starts using an assistant.
  const useAssistant = () => {
    log(secret ? imperialPrivacyLine : assistantPrivacyLine);
    return assistantPlayer({ brain, timeoutMs: assistantTimeoutMs });
  };

  // 1. What the player asked for.
  if (baseline) {
    log(needsAssistant
      ? `${needLine} Buddy will still use the rules-based player because you started it with --baseline.`
      : 'Buddy will use the rules-based player for its moves because you started it with --baseline.');
    return rulesPlayer();
  }
  if (assistant) {
    log('Buddy will use a desktop assistant for its moves because you started it with --assistant.');
    return useAssistant();
  }
  if (model) {
    log(needsAssistant
      ? `${needLine} Buddy will still use ${model} because TTS_BUDDY_MODEL is set.`
      : `Buddy will use ${model} for its moves because TTS_BUDDY_MODEL is set.`);
    // The baseline has no model, so in tutorial mode the table just shows the lesson text.
    const player = {
      label: 'local model ' + model,
      kind: 'model',
      provider: 'Ollama',
      name: model,
      choose: snapshot => chooseOllama(snapshot, { model, baseUrl }),
      explain: step => explainOllama(step, { model, baseUrl }),
      pick: question => pickOllama(question, { model, baseUrl }),
      talk: prompt => talkOllama(prompt, { model, baseUrl }),
      usesGraphics: onThisPc(baseUrl),
      // Unloaded when Buddy stops only if Buddy's own requests loaded it.
      release: await pinnedRelease({ model, baseUrl }),
    };
    // Loaded before Buddy started: freed when Buddy moves to an assistant, only with permission.
    if (!player.release && player.usesGraphics) player.borrowed = borrowOllama({ model, baseUrl });
    // An explicit choice still wins, after the same findings and a clear warning if it doesn't fit.
    if (player.usesGraphics) {
      await checkPinnedModel({ model, baseUrl, hardware, resources, report: log, lmStudioKey: env.TTS_BUDDY_LM_STUDIO_API_KEY });
    }
    if (local) {
      log('Loading ' + model + ' in Ollama. This can take up to two minutes.');
      const stopProgress = startLoadingBar(stdout);
      try {
        await preloadOllama({ model, baseUrl }).finally(stopProgress);
      } catch (failure) {
        const detail = failure.status ? 'HTTP ' + failure.status : failure.name === 'TimeoutError' ? 'timed out' : failure.message;
        error('Ollama could not load the configured model ' + model + ' (' + detail + ').');
        error('Check the model and server settings, or clear them to let Buddy discover local models.');
        return null;
      }
    }
    return player;
  }

  // A player order saved on the settings page, when no flag chose the player (docs/settings-page.md).
  if (order && !needsAssistant) {
    return prepareInOrder({
      order, preferModel, env, stdout, log, selectPlayer, hardware, resources, sampleTurns, measure, watchTable, brain, assistantWaitMs,
      withoutInput, setLine, isStopped, stop, mayUnload, ask, memoryHome, restores, useAssistant,
    });
  }

  // 2. A local model that fits on this PC without unloading anything and passes its sample turn, unless the game
  // needs more.
  let selected;
  if (!needsAssistant) {
    log('Looking for local models in Ollama, LM Studio and Unsloth Studio...');
    selected = await withoutInput(() => selectPlayer({
      report: log,
      progress: () => startLoadingBar(stdout),
      lmStudioKey: env.TTS_BUDDY_LM_STUDIO_API_KEY,
      unslothKey: env.TTS_BUDDY_UNSLOTH_API_KEY,
      hardware,
      resources,
      measure,
      watchTable,
      ...(sampleTurns && { sampleTurns }),
      confirmDownload: ask ? async ({ model: offered, size }) =>
        /^(y|yes)$/i.test(String(await ask('Download ' + offered + ' through Ollama (about ' + size + ')? [y/N] ') ?? '').trim()) : undefined,
    }));
    if (selected?.choose) {
      log(`Buddy will use ${selected.label} for its moves because it passed its sample turn on this PC.`);
      return modelFrom(selected);
    }
    if (selected?.refused) {
      log('Buddy did not start a local model, so that the game keeps running smoothly.');
    } else {
      log('Buddy could not start a local model.');
      // With another app's model loaded, the servers are clearly running.
      if (!selected?.replace) {
        log('Start Ollama or the LM Studio local server. For Unsloth Studio, enable its local API and load a text model.');
        log('See START HERE.txt or docs/quick-start.md for server and API key setup.');
      }
    }
  }
  const replace = selected?.replace;
  // Moving to an assistant frees the already-loaded models Buddy tried, with permission, before its first move.
  const freeUsed = async () => {
    for (const lent of selected?.used ?? []) {
      await freeBorrowed(lent, {
        log, measure: () => measure({ processorMs: 0 }), mayUnload,
        ...(ask && { ask: question => withoutInput(() => ask(question)) }), onRestore: restore => restores.push(restore),
      });
    }
  };

  // 3. A desktop assistant that is connected, or, for a game that needs one, one the player connects now.
  if (brain?.connected()) {
    const why = needsAssistant ? 'this game needs one' : replace ? "no local model fits without unloading another app's model," : 'no local model could be used';
    await freeUsed();
    log(`Buddy will use a desktop assistant for its moves because ${why} and one is connected.`);
    return useAssistant();
  }
  if (needsAssistant) {
    if (!brain) {
      error(`${needLine} Buddy could not open its port for one, so it will not play this game.`);
      return null;
    }
    log(`${needLine.slice(0, -1)}, so Buddy is waiting for one to connect. Type stop to quit.`);
    setLine(line => {
      if (/^(stop|quit)$/i.test(line.trim())) stop();
      else log('Buddy is waiting for a desktop assistant to connect. Type stop to quit.');
    });
    if (!await brain.waitForConnection({ stopped: isStopped })) return null;
    log('A desktop assistant connected, so Buddy will use it for its moves.');
    return useAssistant();
  }

  // When another app's model takes the room, Buddy moves onto a desktop assistant rather than unload it (The User's
  // rule, 2026-11-12). It waits for one to connect, even with permission to unload saved. baseline gives the
  // rules-based player; only when the wait runs out does Buddy go on to offer unloading. The settings page can turn
  // this move off (assistantWhenShort).
  if (replace && brain && assistantWhenShort) {
    const wait = durationText(assistantWaitMs);
    log(`Graphics memory is taken by ${replace.name} in ${replace.provider}, another app's model, so Buddy will use a desktop assistant instead.`);
    log(`To connect Claude or ChatGPT, add the tool helper (node src\\brain-mcp.js) to it and ask it to play as Buddy, or ask it to open the question page${secret ? `, whose address is in ${brain.file}` : `: ${brain.pageUrl}`}`);
    log(`Buddy is waiting up to ${wait} for one to connect. Type baseline to use the rules-based player now, or stop to quit.`);
    let declined = false;
    const deadline = Date.now() + assistantWaitMs;
    setLine(line => {
      const text = line.trim().toLowerCase();
      if (/^(stop|quit)$/.test(text)) stop();
      else if (text === 'baseline') declined = true;
      else log('Buddy is waiting for a desktop assistant to connect. Type baseline to use the rules-based player now, or stop to quit.');
    });
    const connected = await brain.waitForConnection({
      stopped: () => isStopped() || declined || Date.now() >= deadline, everyMs: Math.min(500, Math.max(10, assistantWaitMs)),
    });
    if (connected) {
      await freeUsed();
      log('A desktop assistant connected, so Buddy will use it for its moves.');
      return useAssistant();
    }
    if (isStopped()) return null;
    if (declined) {
      log('Buddy will use the rules-based player for its moves because you typed baseline.');
      return rulesPlayer();
    }
    log(`No desktop assistant connected within ${wait}.`);
  }

  // 4. A local model that fits once another app's model is unloaded, only with the player's permission: the saved
  // setting, or a yes to a question that names the model, its provider and that another app may be using it.
  if (replace) {
    const replaced = await replaceModel(replace, { log, mayUnload, ask, memoryHome, withoutInput });
    if (replaced) {
      log(`Buddy will use ${replaced.label} for its moves because it passed its sample turn on this PC after Buddy made room for it.`);
      return modelFrom(replaced);
    }
  }

  // 5. The rules-based player, which always works.
  log('Buddy will use the rules-based player for its moves because no local model could be used and no desktop assistant is connected.');
  log(connectLine);
  return rulesPlayer();
}

// The player order saved on the settings page: each step in turn, then making room (only with permission, when a
// local model was in the order), then the rules-based player, which always works. Steps: model (the saved model
// alone), local (any other local model that fits), assistant (one that is connected, or connects within the usual
// wait), rules. One plain line says what Buddy chose and why, as in the usual order.
async function prepareInOrder({
  order, preferModel, env, stdout, log, selectPlayer, hardware, resources, sampleTurns, measure, watchTable, brain, assistantWaitMs,
  withoutInput, setLine, isStopped, stop, mayUnload, ask, memoryHome, restores, useAssistant,
}) {
  const used = [];
  const tried = [];
  let replace;
  const why = first => `because your saved settings choose it${first ? '' : ' next'}`;
  const freeUsed = async () => {
    for (const lent of used) {
      await freeBorrowed(lent, {
        log, measure: () => measure({ processorMs: 0 }), mayUnload,
        ...(ask && { ask: question => withoutInput(() => ask(question)) }), onRestore: restore => restores.push(restore),
      });
    }
  };
  for (const [at, step] of order.entries()) {
    const first = at === 0;
    if (step === 'rules') {
      log(`Buddy will use the rules-based player for its moves ${why(first)}.`);
      return rulesPlayer();
    }
    if (step === 'model' || step === 'local') {
      if (step === 'model' && !preferModel) continue;
      log('Looking for local models in Ollama, LM Studio and Unsloth Studio...');
      const selected = await withoutInput(() => selectPlayer({
        report: log, progress: () => startLoadingBar(stdout), lmStudioKey: env.TTS_BUDDY_LM_STUDIO_API_KEY, unslothKey: env.TTS_BUDDY_UNSLOTH_API_KEY,
        hardware, resources, measure, watchTable, ...(sampleTurns && { sampleTurns }),
        ...(step === 'model' ? { only: preferModel } : { skip: [...tried] }),
      }));
      if (selected?.choose) {
        log(`Buddy will use ${selected.label} for its moves ${why(first)} and it passed its sample turn on this PC.`);
        return modelFrom(selected);
      }
      if (step === 'model') tried.push(preferModel);
      replace ??= selected?.replace;
      used.push(...(selected?.used ?? []));
      log(step === 'model'
        ? `Buddy could not use ${preferModel.provider} ${preferModel.name}, so it will try the next player in your saved settings.`
        : 'Buddy could not start a local model, so it will try the next player in your saved settings.');
      continue;
    }
    if (step === 'assistant') {
      if (!brain) {
        log('Buddy could not open its port for a desktop assistant, so it will try the next player in your saved settings.');
        continue;
      }
      if (!brain.connected()) {
        const wait = durationText(assistantWaitMs);
        log(`To connect Claude or ChatGPT, add the tool helper (node src\\brain-mcp.js) to it and ask it to play as Buddy, or ask it to open the question page, whose address is in ${brain.file}`);
        log(`Buddy is waiting up to ${wait} for a desktop assistant to connect. Type next to try the next player now, or stop to quit.`);
        let skipped = false;
        const deadline = Date.now() + assistantWaitMs;
        setLine(line => {
          const text = line.trim().toLowerCase();
          if (/^(stop|quit)$/.test(text)) stop();
          else if (text === 'next') skipped = true;
          else log('Buddy is waiting for a desktop assistant to connect. Type next to try the next player now, or stop to quit.');
        });
        const connected = await brain.waitForConnection({
          stopped: () => isStopped() || skipped || Date.now() >= deadline, everyMs: Math.min(500, Math.max(10, assistantWaitMs)),
        });
        if (isStopped()) return null;
        if (!connected) {
          log(skipped ? 'Buddy will try the next player in your saved settings because you typed next.' : `No desktop assistant connected within ${wait}, so Buddy will try the next player in your saved settings.`);
          continue;
        }
      }
      await freeUsed();
      log(`Buddy will use a desktop assistant for its moves ${why(first)} and one is connected.`);
      return useAssistant();
    }
  }
  if (replace) {
    const replaced = await replaceModel(replace, { log, mayUnload, ask, memoryHome, withoutInput });
    if (replaced) {
      log(`Buddy will use ${replaced.label} for its moves because it passed its sample turn on this PC after Buddy made room for it.`);
      return modelFrom(replaced);
    }
  }
  log('Buddy will use the rules-based player for its moves because none of the players in your saved settings could be used.');
  return rulesPlayer();
}

const connectLine = 'To let a desktop assistant such as Claude or ChatGPT play instead, start Buddy with --assistant and connect it through ' +
  'the tool helper (node src\\brain-mcp.js) or the question page. See docs/desktop-assistants.md.';

const durationText = ms => (ms >= 60_000 && ms % 60_000 === 0
  ? `${ms / 60_000} ${ms === 60_000 ? 'minute' : 'minutes'}`
  : `${ms / 1000} ${ms === 1000 ? 'second' : 'seconds'}`);

const modelFrom = selected => ({
  label: selected.label, kind: 'model', provider: selected.provider, name: selected.name,
  choose: selected.choose, explain: selected.explain, pick: selected.pick, talk: selected.talk,
  release: selected.release, restore: selected.restore, borrowed: selected.borrowed, usesGraphics: true,
});

// Asks for permission (unless it is saved), then runs the offer: unload the other app's model, load the one that
// fits and test it. Without a console and without permission, it says how to allow it and unloads nothing.
async function replaceModel(replace, { log, mayUnload, ask, memoryHome, withoutInput }) {
  const { provider, name, label } = replace;
  if (!mayUnload()) {
    if (!ask) {
      log(`${provider} has ${name} loaded, and Buddy could load ${label} in its place, but another app may be using it. ` +
        'To let Buddy unload it, start with --may-unload-models or set TTS_BUDDY_MAY_UNLOAD=1.');
      return undefined;
    }
    const answer = await withoutInput(() => ask(`${provider} has ${name} loaded, and another app may be using it. Unload it so Buddy can load ${label}? ` +
      'Type y for yes, always to allow this from now on, or press Enter to leave it: '));
    const choice = String(answer ?? '').trim().toLowerCase();
    if (choice === 'always') {
      try {
        saveSetting(memoryHome, 'mayUnloadModels', true);
        log(`Buddy saved your answer: from now on it may unload another app's model to make room, and reloads it when it stops. ` +
          `To change that, remove mayUnloadModels from ${settingsPath(memoryHome)}.`);
      } catch {
        log('Buddy could not save your answer, so it will ask again next time.');
      }
    } else if (!/^(y|yes)$/.test(choice)) {
      log(`Buddy left ${name} loaded in ${provider}.`);
      return undefined;
    }
  }
  return withoutInput(() => replace.run({ report: log }));
}

const signalRunCommands = [['Buddy', ['pause', 'resume', 'memory', 'stop']]];

// Signal Run, exactly as before Workshop tables were added, plus the memory command.
async function runSignalRun({ bridge, player, strain, log, appendHistory, setLine, isStopped, stop, sleep, pollMs, switchToRules, showMemory }) {
  let lastRevision = '';
  const session = new Session(bridge, player.choose, snapshot => {
    const revisionKey = `${snapshot.matchId}:${snapshot.revision}`;
    if (revisionKey === lastRevision) return;
    lastRevision = revisionKey;
    if (snapshot.status === 'tutorial') {
      const { step, total, title } = snapshot.tutorial;
      log(`Tutorial step ${step} of ${total}: ${title}`);
      return;
    }
    if (snapshot.phase !== 'setup') appendHistory(historyRecord(snapshot));
    const status = snapshot.phase === 'finished'
      ? 'winner ' + snapshot.winner
      : 'turn ' + snapshot.activeSeat + ', ' + snapshot.status;
    log(`Score Human ${snapshot.scores.human}, Buddy ${snapshot.scores.buddy}; ${status}`);
    const action = publicDescription(snapshot);
    if (action) log(action);
  }, { explain: player.explain, strain });

  // baseline works with any player but the rules-based one: an assistant, or a local model (docs/resource-awareness.md).
  let assistantPlays = player.kind !== 'rules';
  setLine(line => {
    switch (line.trim().toLowerCase()) {
      case 'pause':
        session.pause();
        log('Buddy paused.');
        break;
      case 'resume':
        session.resume();
        log('Buddy resumed; the table will be inspected again.');
        break;
      case 'memory':
        showMemory('signal-run');
        break;
      case 'baseline':
        if (!assistantPlays) {
          say(log, commandBlock(signalRunCommands));
          break;
        }
        assistantPlays = false;
        session.choose = async snapshot => chooseBaseline(snapshot);
        switchToRules();
        log('Buddy will use the rules-based player for the rest of this game.');
        session.resume();
        break;
      case 'quit':
      case 'stop':
        session.pause();
        stop();
        break;
      default:
        // help, and anything that is not a command, shows the commands.
        say(log, commandBlock(signalRunCommands));
    }
  });

  say(log, [...moment(`Buddy started (${player.label}).`), 'Use the table controls for takeover.', helpHint]);
  while (!isStopped()) {
    if (session.mode === 'running') {
      await session.turn();
      if (session.mode === 'paused') {
        log(session.reason ?? 'Buddy paused after an uncertain response. Check the table, then type resume.');
      }
    }
    await sleep(pollMs);
  }
}

// Flamme Rouge on its Workshop table. With a model or a desktop assistant, Buddy picks its cards through the
// pick seam; with --baseline (or no model), the rules-based Buddy plays. Returns the session, which says
// whether it ended because the table agent was lost.
// Buddy in the table chat (docs/table-chat.md): one per game session. It talks with the player Buddy chose, read each
// time so a mid-game hand-over is followed; TableChat decides where a desktop assistant may speak.
function tableChat(game, player, { log, chatOptions = {} }) {
  const voice = () => (typeof player?.talk === 'function' ? { kind: player.kind === 'assistant' ? 'assistant' : 'local', talk: player.talk } : null);
  return new TableChat({ profile: chatProfiles[game], voice, log, mode: chatOptions.mode ?? null, taunts: chatOptions.taunts !== false });
}

async function runFlammeRouge({
  client, hello, player, previous, strain, log, appendHistory, setLine, stop, sleep, pollMs, switchToRules, showMemory, settings, chatOptions,
}) {
  const rules = async view => chooseRulesBased(view, settings);
  const choose = player.pick ? view => chooseFlammeRougeModel(view, player.pick, settings) : rules;
  const session = new FlammeRougeSession(client, choose, {
    log, record: appendHistory, strain, chat: tableChat('flamme-rouge', player, { log, chatOptions }),
    ...(player.kind !== 'rules' && { fallback: rules, onFallback: switchToRules }),
  });
  setLine(line => {
    if (/^(stop|quit)$/i.test(line.trim())) stop();
    if (/^memory$/i.test(line.trim())) showMemory('flamme-rouge');
    else session.command(line);
  });
  say(log, [...moment(`Buddy joined Flamme Rouge (${player.label}, table agent ${hello.agent}).`), helpHint]);
  if (previous) session.carryOver(previous);
  await session.run({ pollMs, sleep });
  return session;
}

// Horrified on protocol version 2: one loop for every Buddy seat (src/multi-seat.js). Every Buddy seat gets its own
// player of the kind chosen in the usual order, unless --seats names one for it (only rules can be named apart for
// now). With a desktop assistant, typing baseline moves every seat to the rules-based player.
async function runHorrified({
  client, hello, player, strain, seats, monsters, guided = false, memory, settings = defaultHorrifiedSettings, log, appendHistory, setLine, stop, sleep, pollMs,
  switchToRules, showMemory, chatOptions,
}) {
  let everyoneRules = player.kind === 'rules' || !player.pick;
  const rules = () => ({
    label: 'the rules-based player',
    choose: async (view, options) => chooseHorrifiedRules(view, settings, options),
    agree: async () => agreeHorrifiedRules(settings),
  });
  const chosen = () => ({
    label: player.kind === 'assistant' ? 'the desktop assistant' : player.label,
    choose: (view, options) => chooseHorrifiedModel(view, player.pick, settings, options),
    agree: async (view, request) => {
      const question = consentQuestion(view, request);
      return question.answers[question.letters.indexOf(await player.pick(question))] === true;
    },
  });
  const playerFor = colour => everyoneRules || seats.players[colour] === 'rules' ? rules() : chosen();
  // Item numbers the table was told are kept in Horrified's memory, and told to the table again in the next game.
  const onLearned = learned => {
    if (!memory) return;
    try {
      saveLearnedItems(memory, learned);
    } catch {
      log('Buddy could not keep the Item numbers in its memory this time.');
    }
  };
  const session = new MultiSeatSession(client, horrifiedAdapter, {
    playerFor, log, record: appendHistory, strain, assign: seats.assign, options: { ...(monsters && { monsters }), ...(guided && { guided: true }) },
    remembered: rememberedItems(memory), onLearned, chat: tableChat('horrified', player, { log, chatOptions }),
    // A local model explains the tutorial's steps and a guided game's pauses (src/tutor.js); the baseline has none.
    explain: player.explain ?? null,
  });
  if (guided && !player.explain) log("This is a guided game. With --baseline Buddy has no model, so each pause shows the table's own words without a note from Buddy.");
  setLine(line => {
    const text = line.trim();
    if (/^(stop|quit)$/i.test(text)) stop();
    if (/^memory$/i.test(text)) showMemory('horrified');
    else if (/^baseline$/i.test(text) && player.kind !== 'rules' && !everyoneRules) {
      everyoneRules = true;
      session.players.clear();
      session.introduced.clear();
      session.explain = null;
      switchToRules();
      log('Every Buddy seat will use the rules-based player for the rest of this game.');
    } else session.command(text);
  });
  say(log, [...moment(`Buddy joined Horrified (${player.label}, table agent ${hello.agent}).`), helpHint]);
  await session.run({ pollMs, sleep });
  return session;
}

// Imperial Assault on protocol version 2 (src/imperial-assault.js). Black is always Buddy, the Empire and games
// master: it plays Buddy's Imperial player's pick, made on the table beside the rules (tts/imperial-assault/player/),
// and puts each bigger choice's lettered question (where groups deploy, the threat plan, a mission's choice, the
// upgrades between missions) to the chosen local model or desktop assistant when there is one, as Horrified's
// questions go. A Rebel seat set to buddy plays Buddy's Rebel teammate's pick, from its own seat's view only, and the
// table asks the person first where its move touches their hero or the party's credits. --campaign <group> starts or
// carries on that play group's campaign: the record is loaded from game memory, sent with start, and saved again by
// the campaign keeper whenever the campaign moves on; the keeper also sends each mission's files to the table.
async function runImperialAssault({
  client, hello, strain, seats, heroes, player, campaignGroup, memoryHome, log, appendHistory, setLine, stop, sleep, pollMs, showMemory, chatOptions,
}) {
  const pick = player?.pick && player.kind !== 'rules' ? player.pick : null;
  const imperial = {
    label: pick ? `Buddy's Imperial player, with ${player.kind === 'assistant' ? 'the desktop assistant' : player.label} for the bigger choices` : "Buddy's Imperial player",
    choose: async view => chooseImperial(view, pick), agree: async () => true,
  };
  const rebel = { label: "Buddy's Rebel teammate", choose: async view => chooseSuggested(view), agree: async () => true };
  let options = { ...(heroes && { heroes }) };
  if (campaignGroup) {
    const record = loadCampaignRecord({ home: memoryHome, group: campaignGroup, report: log });
    options = { ...options, campaign: { group: campaignGroup, ...(record && { record }) } };
    log(record ? `Buddy will carry on the campaign for ${campaignGroup} when you type start.` : `Buddy will begin a new Core campaign for ${campaignGroup} when you type start.`);
  }
  const keeper = campaignKeeper({ client, group: campaignGroup, home: memoryHome, log });
  const session = new MultiSeatSession(client, imperialAssaultAdapter, {
    playerFor: colour => colour === 'Black' ? imperial : rebel, log, record: appendHistory, strain, assign: seats.assign,
    options, onView: view => keeper.view(view), chat: tableChat('imperial-assault', player, { log, chatOptions }),
    // help lists what this launcher handles itself beside the table commands.
    extraCommands: [['Imperial Assault', ['fact <destroyed|doorOpened> <id>', 'continue', 'setup core']]],
  });
  keeper.attach(session);
  // What Buddy was started with goes to the table first: defaults and suggestions for the mod's own setup, where the
  // heroes on the organisers have the last word (tts/imperial-assault/agent/setup-flow.lua).
  session.queue('options', { ...(heroes && { heroes }), ...(options.campaign && { campaign: options.campaign }) }, null);
  setLine(line => {
    const text = line.trim();
    // stop ends the launcher and, through session.command, the table loop.
    if (/^(stop|quit)$/i.test(text)) {
      stop();
      session.command(text);
    } else if (/^memory$/i.test(text)) showMemory('imperial-assault');
    else if (/^continue$/i.test(text)) session.queue('continue');
    // setup core: Buddy unticks the eight expansions on the mod's menu and presses its Done (a Core campaign).
    else if (/^setup\s+core$/i.test(text)) session.queue('setupCore', {}, 'setup core');
    else if (/^fact\b/i.test(text)) {
      try {
        session.queue('fact', { fact: parseFact(text.replace(/^fact\s*/i, '')) });
      } catch (problem) {
        log(problem.message);
      }
    } else session.command(text);
  });
  say(log, [...moment(`Buddy joined Imperial Assault (table agent ${hello.agent}).`, [`Black is Buddy, the Empire and games master, using ${imperial.label}.`]), helpHint]);
  await session.run({ pollMs, sleep });
  return session;
}

// --reset-learnings <game> and --forget-game <game> (docs/game-memory.md, what the player controls). Each says
// exactly what it will remove and waits for a typed yes; anything else, or no answer, changes nothing. Built-in
// packs live in the repository and are never touched.
async function manageMemory({ action, game, home, oldHistoryFile, stdin, log, error }) {
  const known = Object.keys(knownPacks).join(', ');
  const flag = action === 'reset' ? '--reset-learnings' : '--forget-game';
  if (game === undefined || game.startsWith('--')) {
    error(`Say which game, for example ${flag} flamme-rouge. Games Buddy knows: ${known}.`);
    return 1;
  }
  const exists = isGameId(game) && existsSync(gameFolder(home, game));
  if (!exists && !knownPacks[game]) {
    error(`Buddy has no memory of a game called ${plainName(game)}. Games it knows: ${known}.`);
    return 1;
  }
  const title = knownPacks[game]?.title ?? game;
  if (!exists) {
    log(`Buddy has no memory of ${title} on this PC, so there is nothing to ${action}.`);
    return 0;
  }
  const memory = GameMemory.open({ home, pack: packFor(game, title), report: log });
  if (!memory) return 1;
  const ask = async () => {
    log('Type yes to go ahead, or anything else to leave it as it is.');
    const answer = await readAnswer(stdin);
    if (answer.trim().toLowerCase() === 'yes') return true;
    log('Nothing was changed.');
    return false;
  };
  if (action === 'reset') {
    const parts = memory.learnedParts();
    if (!parts.length) {
      log(`Buddy has not learned anything about ${title} yet, so there is nothing to reset.`);
      return 0;
    }
    const names = listText(parts.map(part => part.title.toLowerCase()));
    log(`This removes what Buddy has learned about ${title} on this PC: ${names}. Its history and the built-in game pack stay.`);
    if (!await ask()) return 0;
    memory.reset();
    log(`Buddy removed its ${names} for ${title}.`);
    return 0;
  }
  const old = countOldHistory(oldHistoryFile, game);
  log(`This deletes Buddy's memory of ${title} on this PC, in ${memory.folder}, including its history. The built-in game pack stays, ` +
    'and Buddy starts a new memory the next time it plays this game.' +
    (old ? ` The ${old} ${old === 1 ? 'record' : 'records'} in the old ${oldHistoryName} ${old === 1 ? 'is left as it is' : 'are left as they are'}.` : ''));
  if (!await ask()) return 0;
  GameMemory.forget({ home, game });
  log(`Buddy forgot ${title}. Its built-in game pack is still there.`);
  return 0;
}

const plainName = value => String(value).replace(/[^\x20-\x7e]/g, '?').slice(0, 60);
const listText = items => items.length < 2 ? items.join('') : items.slice(0, -1).join(', ') + ' and ' + items.at(-1);

// One typed line, or nothing if the input ends first.
function readAnswer(stdin) {
  return new Promise(resolve => {
    const reader = createInterface({ input: stdin });
    let answered = false;
    reader.once('line', line => {
      answered = true;
      reader.close();
      resolve(line);
    });
    reader.once('close', () => { if (!answered) resolve(''); });
  });
}
