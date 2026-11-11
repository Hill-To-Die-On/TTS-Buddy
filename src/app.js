import { appendFileSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { createInterface as createPrompt } from 'node:readline/promises';
import { setTimeout as delay } from 'node:timers/promises';
import { assistantPlayer, assistantPrivacyLine, brainLine } from './assistant.js';
import { Recogniser, pingTable, waitForSupportedTable } from './attach.js';
import { BrainPort, brainFilePath, defaultBrainPort } from './brain.js';
import { Bridge } from './bridge.js';
import { chooseFlammeRougeModel, chooseRulesBased, flammeRougeResources } from './flamme-rouge.js';
import { FlammeRougeSession, flammeRougeCommands } from './fr-session.js';
import { historyRecord } from './history.js';
import { checkPinnedModel, defaultModel, pinnedRelease, selectLocalPlayer } from './local-models.js';
import { chooseBaseline, chooseOllama, pickOllama, preloadOllama, publicDescription, signalRunSampleTurns } from './player.js';
import { Strain, defaultResources, measureHardware, startTableWatch } from './resources.js';
import { Session, signalRunResources } from './session.js';
import { startLoadingBar } from './startup-progress.js';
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
// TTS_BUDDY_MODEL), then a local model that fits and passes its sample turn, then a desktop assistant that is
// connected, then the rules-based player, which always works. One plain line says which, and why.
//
// Each game adapter brings its resources block, the player it needs ('any', or 'assistant' for a game a local
// model can't play well) and, optionally, its own start-up sample turns. Flamme Rouge has none yet, so its
// start-up check is the Signal Run turn, as before.
const defaultGames = {
  'signal-run': { resources: signalRunResources, player: 'any', sampleTurns: signalRunSampleTurns },
  'flamme-rouge': { resources: flammeRougeResources, player: 'any' },
};
const gameNames = { 'signal-run': 'Signal Run', 'flamme-rouge': 'Flamme Rouge' };

const rulesPlayer = () => ({ label: 'deterministic', kind: 'rules', choose: async snapshot => chooseBaseline(snapshot) });

export async function runBuddy({
  argv = process.argv.slice(2), env = process.env, stdin = process.stdin, stdout = process.stdout,
  log = console.log, error = console.error, bridge = new Bridge(), loadSource, sleep = delay,
  pollMs = 1000, recheckMs = 3000, historyFile = 'tts-buddy-history.jsonl', selectPlayer = selectLocalPlayer,
  measure = () => measureHardware(), strain: strainOptions = {}, games = defaultGames,
  brainPort = defaultBrainPort, brainFile = brainFilePath({ env }), assistantTimeoutMs = 60_000,
} = {}) {
  const baseline = argv.includes('--baseline');
  const assistant = argv.includes('--assistant');
  const local = argv.includes('--local');
  const customUrl = env.TTS_BUDDY_OLLAMA_URL;
  const model = env.TTS_BUDDY_MODEL || (local && customUrl ? defaultModel : undefined);
  const baseUrl = customUrl || 'http://127.0.0.1:11434';
  if (!baseline && !local && !model && !assistant) {
    error('Set TTS_BUDDY_MODEL to an installed local Ollama model, or start with --baseline.');
    return 1;
  }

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
  // Model start-up may ask a question on the console, so Buddy stops reading commands meanwhile.
  const withoutInput = async work => {
    setLine(() => {});
    input.close();
    try {
      return await work();
    } finally {
      listen();
    }
  };
  let historyError = false;
  const appendHistory = entry => {
    if (historyError) return;
    try {
      appendFileSync(historyFile, JSON.stringify(entry) + '\n', 'utf8');
    } catch {
      historyError = true;
      error('Could not write the local turn history.');
    }
  };

  const recogniser = new Recogniser({ bridge, ...(loadSource && { loadSource }) });
  let player;
  let hardware = null;
  let previous;
  let brain = null;
  // With a desktop assistant, typing baseline hands the rest of the game to the rules-based player.
  const switchToRules = () => { player = rulesPlayer(); };
  const context = { bridge, log, error, appendHistory, setLine, isStopped, stop, sleep, pollMs, switchToRules };
  // The back-off watcher for each session. The graphics memory check only runs for a model on this PC.
  const watch = () => new Strain({
    ...strainOptions,
    ...(player.usesGraphics && hardware?.graphics && { readGraphics: async () => (await measure())?.graphics ?? null }),
  });
  try {
    listen();
    // The brain port opens at start-up when an assistant may play: when asked for, or when Buddy chooses the
    // player itself, so an assistant can connect before the choice is made.
    if (assistant || (!baseline && !model)) {
      try {
        brain = await BrainPort.open({ port: brainPort, file: brainFile, onReason: reason => log(`Buddy says: ${reason}`) });
        log(brainLine(brain));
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
      const table = await waitForSupportedTable({ recogniser, log, sleep, stopped: isStopped, recheckMs });
      if (!table) break;
      brain?.setGame(gameNames[table.game] ?? null);
      if (!player) {
        const game = games[table.game] ?? { resources: defaultResources, player: 'any' };
        const reading = () => measure().catch(() => ({ graphics: null, problem: 'nvidia-smi gave no reading' }));
        // Measured only when a local model may play: one pinned with TTS_BUDDY_MODEL, or one Buddy looks for.
        if (!baseline && !assistant && (model || game.player !== 'assistant')) hardware = await reading();
        player = await preparePlayer({
          baseline, assistant, local, model, baseUrl, env, stdin, stdout, log, error, selectPlayer, hardware, ...game,
          need: game.player, measure: reading, brain, assistantTimeoutMs, withoutInput, setLine, isStopped, stop,
          // The table is attached by now, so the start-up check can time its answers while a model thinks.
          watchTable: () => startTableWatch({ ping: pingTable(bridge, table.game), ...strainOptions }),
        });
        if (!player) return stopped ? 0 : 1;
        // An unused port is closed straight away.
        if (player.kind !== 'assistant' && brain) {
          await brain.close();
          brain = null;
        }
      }
      if (table.game === 'signal-run') {
        await runSignalRun({ ...context, player, strain: watch() });
        break;
      }
      previous = await runFlammeRouge({ ...context, player, client: recogniser.client, hello: table.hello, previous, strain: watch() });
      if (!previous.lost) break;
      log('Buddy lost touch with its helper on the table and will look at the table again.');
    }
    return 0;
  } finally {
    input?.close();
    await releaseModel(player, log);
    await brain?.close();
    bridge.close();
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
  measure, watchTable, need, brain, assistantTimeoutMs, withoutInput, setLine, isStopped, stop,
}) {
  const needsAssistant = need === 'assistant';
  // The privacy line is said once, when Buddy starts using an assistant.
  const useAssistant = () => {
    log(assistantPrivacyLine);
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
      choose: snapshot => chooseOllama(snapshot, { model, baseUrl }),
      explain: step => explainOllama(step, { model, baseUrl }),
      pick: question => pickOllama(question, { model, baseUrl }),
      usesGraphics: onThisPc(baseUrl),
      // Unloaded when Buddy stops only if Buddy's own requests loaded it.
      release: await pinnedRelease({ model, baseUrl }),
    };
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

  // 2. A local model that fits on this PC and passes its sample turn, unless the game needs more.
  if (!needsAssistant) {
    log('Looking for local models in Ollama, LM Studio and Unsloth Studio...');
    const selected = await withoutInput(() => selectPlayer({
      report: log,
      progress: () => startLoadingBar(stdout),
      lmStudioKey: env.TTS_BUDDY_LM_STUDIO_API_KEY,
      unslothKey: env.TTS_BUDDY_UNSLOTH_API_KEY,
      hardware,
      resources,
      measure,
      watchTable,
      ...(sampleTurns && { sampleTurns }),
      confirmDownload: stdin.isTTY && stdout.isTTY ? async ({ model: offered, size }) => {
        const prompt = createPrompt({ input: stdin, output: stdout });
        try {
          const answer = await prompt.question('Download ' + offered + ' through Ollama (about ' + size + ')? [y/N] ');
          return /^(y|yes)$/i.test(answer.trim());
        } finally {
          prompt.close();
        }
      } : undefined,
    }));
    if (selected && !selected.refused) {
      log(`Buddy will use ${selected.label} for its moves because it passed its sample turn on this PC.`);
      return {
        label: selected.label, kind: 'model', choose: selected.choose, explain: selected.explain, pick: selected.pick,
        release: selected.release, usesGraphics: true,
      };
    }
    if (selected?.refused) {
      log('Buddy did not start a local model, so that the game keeps running smoothly.');
    } else {
      log('Buddy could not start a local model.');
      log('Start Ollama or the LM Studio local server. For Unsloth Studio, enable its local API and load a text model.');
      log('See START HERE.txt or docs/quick-start.md for server and API key setup.');
    }
  }

  // 3. A desktop assistant that is connected, or, for a game that needs one, one the player connects now.
  if (brain?.connected()) {
    log(`Buddy will use a desktop assistant for its moves because ${needsAssistant ? 'this game needs one' : 'no local model could be used'} and one is connected.`);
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

  // 4. The rules-based player, which always works.
  log('Buddy will use the rules-based player for its moves because no local model could be used and no desktop assistant is connected. ' +
    'To use one, start with --assistant.');
  return rulesPlayer();
}

// Signal Run, exactly as before Workshop tables were added.
async function runSignalRun({ bridge, player, strain, log, appendHistory, setLine, isStopped, stop, sleep, pollMs, switchToRules }) {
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
    log(`Score Human ${snapshot.scores.human} — Buddy ${snapshot.scores.buddy}; ${status}`);
    const action = publicDescription(snapshot);
    if (action) log(action);
  }, { explain: player.explain, strain });

  let assistantPlays = player.kind === 'assistant';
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
      case 'baseline':
        if (!assistantPlays) {
          log('Commands: pause, resume, stop');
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
        log('Commands: pause, resume, stop');
    }
  });

  log('Buddy started (' + player.label + '). Commands: pause, resume, stop. Use the table controls for takeover.');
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
async function runFlammeRouge({ client, hello, player, previous, strain, log, appendHistory, setLine, stop, sleep, pollMs, switchToRules }) {
  const rules = async view => chooseRulesBased(view);
  const choose = player.pick ? view => chooseFlammeRougeModel(view, player.pick) : rules;
  const session = new FlammeRougeSession(client, choose, {
    log, record: appendHistory, strain,
    ...(player.kind === 'assistant' && { fallback: rules, onFallback: switchToRules }),
  });
  setLine(line => {
    if (/^(stop|quit)$/i.test(line.trim())) stop();
    session.command(line);
  });
  log(`Buddy joined Flamme Rouge (${player.label}, table agent ${hello.agent}). Commands: ${flammeRougeCommands.join(', ')}.`);
  if (previous) session.carryOver(previous);
  await session.run({ pollMs, sleep });
  return session;
}
