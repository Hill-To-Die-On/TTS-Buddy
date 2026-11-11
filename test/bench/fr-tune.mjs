// Tunes the rules-based Flamme Rouge Buddy's settings against the real rules engine and keeps them in the game's
// memory (docs/game-memory.md, first step 4). Development tool, not part of npm test: without --run it does nothing.
//
//   node test/bench/fr-tune.mjs --run
//   node test/bench/fr-tune.mjs --run --pairs 300 --workers 12 --dry-run
//
// Starting from the settings Buddy uses now (tuned ones in memory, or the built-in ones), every candidate one step
// away races the current settings over seeds --first-seed onwards (--pairs seeds, each raced twice with the sides
// swapped). The best candidate that wins more often, with the lower end of its 95% interval above 50%, becomes
// current, until none passes. The result must pass the same rule again on separate confirmation seeds
// (--confirm-first-seed, the same number of pairs) before it is written to the game's memory as a learned part at trust level tested.
// Last, it races the settings before and after against the built-in rules-based Buddy and "always the biggest
// card" on a third set of seeds (--check-first-seed, --check-pairs 500), for the record.
//
// Other options: --memory-home PATH (default: Buddy's memory home, TTS_BUDDY_HOME or local app data),
// --workers N (a quarter of the cores while Tabletop Simulator is open), --max-passes N (8), --dry-run (write nothing to memory), --out PATH (raw results as JSON; default in the temp folder).
// No model is used and nothing is sent anywhere. The raw output is a development record and stays out of Git.
import { writeFileSync } from 'node:fs';
import { availableParallelism, constants, setPriority, tmpdir } from 'node:os';
import { join } from 'node:path';
import { Worker } from 'node:worker_threads';

function option(argv, name, fallback) {
  const i = argv.indexOf('--' + name);
  return i >= 0 && i + 1 < argv.length ? argv[i + 1] : fallback;
}

// A pool of worker threads, each with its own engine. Seeds go out in small batches from one queue, so a worker
// that finishes early takes the next batch.
function racePool(size) {
  const workers = Array.from({ length: size }, () => new Worker(new URL('./race-worker.mjs', import.meta.url)));
  let nextId = 0;
  let races = 0;
  const queue = [];
  const idle = [...workers];
  const running = new Map();
  const pump = () => {
    while (idle.length && queue.length) {
      const worker = idle.pop();
      const job = queue.shift();
      running.set(job.id, { ...job, worker });
      worker.postMessage({ id: job.id, ...job.message });
    }
  };
  for (const worker of workers) {
    worker.on('message', ({ id, results, error }) => {
      const job = running.get(id);
      running.delete(id);
      idle.push(worker);
      if (error) job.reject(Error(error)); else job.resolve(results);
      pump();
    });
    worker.on('error', error => {
      for (const job of [...running.values(), ...queue]) job.reject(error);
      running.clear();
      queue.length = 0;
    });
  }
  const send = message => new Promise((resolve, reject) => {
    queue.push({ id: nextId++, message, resolve, reject });
    pump();
  });
  return {
    get races() { return races; },
    async evaluate(subject, opponent, { firstSeed, pairs }) {
      const batches = [];
      for (let seed = firstSeed; seed < firstSeed + pairs; seed += 4) {
        batches.push(Array.from({ length: Math.min(4, firstSeed + pairs - seed) }, (_, i) => seed + i));
      }
      const results = (await Promise.all(batches.map(seeds => send({ subject, opponent, seeds })))).flat();
      races += results.length;
      return { races: results.length, wins: results.filter(result => result.subjectWon).length, results };
    },
    close() { for (const worker of workers) worker.postMessage({ close: true }); },
  };
}

async function main(argv) {
  const { defaultFlammeRougeSettings, describeFlammeRougeSettings } = await import('../../src/flamme-rouge.js');
  const { GameMemory, memoryHome } = await import('../../src/game-memory.js');
  const { builtInPack } = await import('../../src/game-packs.js');
  const { runTuning, resultText } = await import('./tune.mjs');
  const say = text => process.stdout.write(text + '\n');
  const pairs = Number(option(argv, 'pairs', '200'));
  const firstSeed = Number(option(argv, 'first-seed', '1'));
  const confirmFirstSeed = Number(option(argv, 'confirm-first-seed', '5001'));
  const checkFirstSeed = Number(option(argv, 'check-first-seed', '10001'));
  const checkPairs = Number(option(argv, 'check-pairs', '500'));
  const maxPasses = Number(option(argv, 'max-passes', '8'));
  // The tuner runs below normal priority, and uses a quarter of the cores while Tabletop Simulator is open.
  try { setPriority(constants.priority.PRIORITY_BELOW_NORMAL); } catch {}
  const { checkTabletopSimulator } = await import('./harness.mjs');
  const ttsOpen = Boolean(await checkTabletopSimulator());
  const cores = availableParallelism();
  const workerCount = Number(option(argv, 'workers', String(ttsOpen ? Math.max(1, Math.floor(cores / 4)) : Math.max(1, Math.min(16, cores - 2)))));
  if (ttsOpen) say(`Tabletop Simulator is open, so the tuner runs below normal priority on ${workerCount} of ${cores} cores.`);
  const home = option(argv, 'memory-home', memoryHome());
  const dryRun = argv.includes('--dry-run');
  const out = option(argv, 'out', join(tmpdir(), `fr-tune-${Date.now()}.json`));
  if (![pairs, firstSeed, confirmFirstSeed, checkFirstSeed, checkPairs, maxPasses, workerCount].every(Number.isInteger) || pairs < 1 || checkPairs < 1 || workerCount < 1) {
    say('--pairs, --workers, --max-passes and the seed options must be whole numbers.');
    return 1;
  }
  const lines = [];
  const pack = builtInPack('flamme-rouge');
  const memory = GameMemory.open({ home, pack, report: say });
  if (!memory) return 1;
  const pool = racePool(workerCount);
  const started = Date.now();
  const log = line => { lines.push(line); say(line); };
  try {
    say(`Flamme Rouge settings tuner: ${workerCount} workers, memory in ${memory.folder}${dryRun ? ' (dry run)' : ''}.`);
    const outcome = await runTuning({ memory, evaluate: pool.evaluate, pairs, firstSeed, confirmFirstSeed, maxPasses, dryRun, log });

    // The record: before and after against the built-in rules-based Buddy and "always the biggest card".
    const checks = {};
    const builtIn = { kind: 'settings', settings: defaultFlammeRougeSettings };
    const biggest = { kind: 'biggest' };
    const range = { firstSeed: checkFirstSeed, pairs: checkPairs };
    say(`Checks on seeds ${checkFirstSeed} to ${checkFirstSeed + checkPairs - 1}, each raced twice with the sides swapped:`);
    const check = async (name, subject, opponent) => {
      const { races, wins } = await pool.evaluate(subject, opponent, range);
      checks[name] = { races, wins, firstSeed: checkFirstSeed, pairs: checkPairs };
      log(`  ${name.padEnd(52)} won ${resultText({ races, wins })}`);
    };
    const startSpec = { kind: 'settings', settings: outcome.start };
    const endSpec = { kind: 'settings', settings: outcome.settings };
    await check('settings before, against the built-in rules-based Buddy', startSpec, builtIn);
    await check('settings before, against always the biggest card', startSpec, biggest);
    if (JSON.stringify(outcome.settings) !== JSON.stringify(outcome.start)) {
      await check('settings after, against the built-in rules-based Buddy', endSpec, builtIn);
      await check('settings after, against always the biggest card', endSpec, biggest);
      await check('settings after, against the settings before', endSpec, startSpec);
    }
    // The checks go into the kept part's data too, so the memory holds the whole evidence.
    if (outcome.kept) {
      const data = memory.read('settings');
      data.tuning.checks = checks;
      const { saveTunedSettings } = await import('../../src/learnings.js');
      saveTunedSettings(memory, {
        settings: data.settings, previous: data.tuning.previous, races: data.tuning.races, wins: data.tuning.wins,
        firstSeed: data.tuning.seeds.first, pairs: data.tuning.seeds.pairs, steps: data.tuning.steps, checks,
      });
    }
    const minutes = (Date.now() - started) / 60000;
    say(`${pool.races} races in ${minutes.toFixed(1)} minutes.`);
    say(`Settings now: ${describeFlammeRougeSettings(outcome.kept ? outcome.settings : outcome.start)}.`);
    writeFileSync(out, JSON.stringify({
      tool: 'test/bench/fr-tune.mjs', argv, startedAt: new Date(started).toISOString(), minutes, races: pool.races, workers: workerCount,
      pairs, firstSeed, confirmFirstSeed, checkFirstSeed, checkPairs, kept: outcome.kept, start: outcome.start, settings: outcome.settings,
      steps: outcome.steps, confirmation: outcome.confirmation ? { ...outcome.confirmation, results: undefined } : null, checks, lines,
    }, null, 1));
    say('Raw results: ' + out);
    return 0;
  } finally {
    pool.close();
  }
}

if (process.argv.includes('--run')) process.exitCode = await main(process.argv.slice(2));
