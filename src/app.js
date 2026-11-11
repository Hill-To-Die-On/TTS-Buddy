import { appendFileSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { createInterface as createPrompt } from 'node:readline/promises';
import { setTimeout as delay } from 'node:timers/promises';
import { Recogniser, pingTable, waitForSupportedTable } from './attach.js';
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

// The launcher: recognise the loaded table first, then start a player, then run that game's loop.
// A Flamme Rouge session that loses its table agent (for example, another table was loaded) goes
// back to recognising the table. Signal Run runs as it always has, until the player types stop.
//
// Before a local model starts, Buddy measures what the PC can spare and keeps the game's reserve free
// (docs/resource-awareness.md). The rules-based Buddy needs no graphics memory, so --baseline measures nothing.
// While playing, both loops pause once if the table answers slowly or graphics memory runs low.
// Each game adapter brings its resources block and, optionally, its own start-up sample turns. Flamme Rouge has
// none yet, so its start-up check is the Signal Run turn, as before.
const games = {
  'signal-run': { resources: signalRunResources, sampleTurns: signalRunSampleTurns },
  'flamme-rouge': { resources: flammeRougeResources },
};
export async function runBuddy({
  argv = process.argv.slice(2), env = process.env, stdin = process.stdin, stdout = process.stdout,
  log = console.log, error = console.error, bridge = new Bridge(), loadSource, sleep = delay,
  pollMs = 1000, recheckMs = 3000, historyFile = 'tts-buddy-history.jsonl', selectPlayer = selectLocalPlayer,
  measure = () => measureHardware(), strain: strainOptions = {},
} = {}) {
  const baseline = argv.includes('--baseline');
  const local = argv.includes('--local');
  const customUrl = env.TTS_BUDDY_OLLAMA_URL;
  const model = env.TTS_BUDDY_MODEL || (local && customUrl ? defaultModel : undefined);
  const baseUrl = customUrl || 'http://127.0.0.1:11434';
  if (!baseline && !local && !model) {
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
  const context = { bridge, log, error, appendHistory, setLine, isStopped, stop, sleep, pollMs };
  let player;
  let hardware = null;
  let previous;
  // The back-off watcher for each session. The graphics memory check only runs for a model on this PC.
  const watch = () => new Strain({
    ...strainOptions,
    ...(player.usesGraphics && hardware?.graphics && { readGraphics: async () => (await measure())?.graphics ?? null }),
  });
  try {
    listen();
    while (!stopped) {
      setLine(line => {
        if (/^(stop|quit)$/i.test(line.trim())) stop();
        else log('Buddy is looking for a table it can play. Type stop to quit.');
      });
      const table = await waitForSupportedTable({ recogniser, log, sleep, stopped: isStopped, recheckMs });
      if (!table) break;
      if (!player) {
        // Model start-up may ask a question on the console, so Buddy stops reading commands meanwhile.
        setLine(() => {});
        input.close();
        const game = games[table.game] ?? { resources: defaultResources };
        const reading = () => measure().catch(() => ({ graphics: null, problem: 'nvidia-smi gave no reading' }));
        if (!baseline) hardware = await reading();
        player = await preparePlayer({
          baseline, local, model, baseUrl, env, stdin, stdout, log, error, selectPlayer, hardware, ...game, measure: reading,
          // The table is attached by now, so the start-up check can time its answers while a model thinks.
          watchTable: () => startTableWatch({ ping: pingTable(bridge, table.game), ...strainOptions }),
        });
        if (!player) return 1;
        listen();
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

async function preparePlayer({
  baseline, local, model, baseUrl, env, stdin, stdout, log, error, selectPlayer, hardware, resources, sampleTurns, measure, watchTable,
}) {
  if (baseline) return { label: 'deterministic', choose: async snapshot => chooseBaseline(snapshot) };
  if (model) {
    // The baseline has no model, so in tutorial mode the table just shows the lesson text.
    const player = {
      label: 'local model ' + model,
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
  log('Looking for local models in Ollama, LM Studio and Unsloth Studio...');
  const selected = await selectPlayer({
    report: log,
    progress: () => startLoadingBar(stdout),
    lmStudioKey: env.TTS_BUDDY_LM_STUDIO_API_KEY,
    unslothKey: env.TTS_BUDDY_UNSLOTH_API_KEY,
    hardware,
    resources,
    measure,
    watchTable,
    ...(sampleTurns && { sampleTurns }),
    confirmDownload: stdin.isTTY && stdout.isTTY ? async ({ model, size }) => {
      const prompt = createPrompt({ input: stdin, output: stdout });
      try {
        const answer = await prompt.question('Download ' + model + ' through Ollama (about ' + size + ')? [y/N] ');
        return /^(y|yes)$/i.test(answer.trim());
      } finally {
        prompt.close();
      }
    } : undefined,
  });
  if (selected?.refused) {
    error('Buddy did not start a local model, so that the game keeps running smoothly.');
    return null;
  }
  if (!selected) {
    error('Buddy could not start a local model.');
    error('Start Ollama or the LM Studio local server. For Unsloth Studio, enable its local API and load a text model.');
    error('See START HERE.txt or docs/quick-start.md for server and API key setup. For deterministic play, run start-buddy.cmd --baseline.');
    return null;
  }
  return { label: selected.label, choose: selected.choose, explain: selected.explain, pick: selected.pick, release: selected.release, usesGraphics: true };
}

// Signal Run, exactly as before Workshop tables were added.
async function runSignalRun({ bridge, player, strain, log, appendHistory, setLine, isStopped, stop, sleep, pollMs }) {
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

// Flamme Rouge on its Workshop table. With a model, Buddy picks its cards through the selected
// provider; with --baseline (or no model), the rules-based Buddy plays. Returns the session, which
// says whether it ended because the table agent was lost.
async function runFlammeRouge({ client, hello, player, previous, strain, log, appendHistory, setLine, stop, sleep, pollMs }) {
  const choose = player.pick
    ? view => chooseFlammeRougeModel(view, player.pick)
    : async view => chooseRulesBased(view);
  const session = new FlammeRougeSession(client, choose, { log, record: appendHistory, strain });
  setLine(line => {
    if (/^(stop|quit)$/i.test(line.trim())) stop();
    session.command(line);
  });
  log(`Buddy joined Flamme Rouge (${player.label}, table agent ${hello.agent}). Commands: ${flammeRougeCommands.join(', ')}.`);
  if (previous) session.carryOver(previous);
  await session.run({ pollMs, sleep });
  return session;
}
