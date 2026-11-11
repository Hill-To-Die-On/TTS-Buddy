// Tunes the rules-based Horrified Buddy's settings (src/horrified.js) against the real rules logic and keeps them in
// Horrified's memory (docs/game-memory.md), as fr-tune.mjs does for Flamme Rouge. Development tool, not part of
// npm test: without --run it does nothing.
//
//   node test/bench/hr-tune.mjs --run
//   node test/bench/hr-tune.mjs --run --games 200 --heroes 2,3 --monster-set dracula,creature --dry-run
//   node test/bench/hr-tune.mjs --run --compare reserveBonus=0,bareExposure=1
//
// Horrified is cooperative, so a candidate is played against the current settings on the same games: the same seeds,
// Heroes, Monsters and bag. Only games where exactly one of them wins tell them apart. Starting from the settings
// Buddy uses now (tuned ones in memory, or the built-in ones), a candidate one step away becomes current when it wins
// more of those, with the lower end of the 95% interval above an even split (the keep rule from tune.mjs), until none
// passes. The result must pass the same rule against the settings it started from on separate confirmation seeds
// (--confirm-first-seed, the same number of games) before it is written to the game's memory as a learned part at
// trust level tested.
//
// Other options: --games N a seat count (200), --first-seed N (1), --confirm-first-seed N (5001), --max-passes N (3),
// --memory-home PATH (Buddy's memory home), --dry-run (write nothing to memory), --out PATH (raw results as JSON),
// --workers N (a quarter of the cores while Tabletop Simulator is open). --compare a=1,b=2 only compares those
// settings with the current ones, or with --base a=1,b=2 over them when given, and writes nothing.
import { writeFileSync } from 'node:fs';
import { availableParallelism, constants, setPriority, tmpdir } from 'node:os';
import { join } from 'node:path';
import { Worker } from 'node:worker_threads';

function option(argv, name, fallback) {
  const i = argv.indexOf('--' + name);
  return i >= 0 && i + 1 < argv.length ? argv[i + 1] : fallback;
}

function pool(size) {
  const workers = Array.from({ length: size }, () => new Worker(new URL('./hr-worker.mjs', import.meta.url)));
  const idle = [...workers];
  const queue = [];
  const running = new Map();
  let nextId = 0;
  const pump = () => {
    while (idle.length && queue.length) {
      const worker = idle.pop();
      const job = queue.shift();
      running.set(job.id, job);
      worker.postMessage({ id: job.id, game: job.game });
    }
  };
  for (const worker of workers) {
    worker.on('message', ({ id, result, error }) => {
      const job = running.get(id);
      running.delete(id);
      idle.push(worker);
      if (error) job.reject(Error(error)); else job.resolve(result);
      pump();
    });
  }
  return {
    play: game => new Promise((resolve, reject) => { queue.push({ id: nextId++, game, resolve, reject }); pump(); }),
    close: () => { for (const worker of workers) worker.postMessage({ close: true }); },
  };
}

// Which of two players' games tell them apart: won by one and lost by the other.
export function paired(a, b) {
  let onlyA = 0;
  let onlyB = 0;
  a.forEach((won, i) => { if (won && !b[i]) onlyA++; if (!won && b[i]) onlyB++; });
  return { onlyA, onlyB, winsA: a.filter(Boolean).length, winsB: b.filter(Boolean).length, games: a.length };
}

// One step up and down for each numeric setting; whole-number settings step by one.
export function horrifiedNeighbours(settings) {
  const whole = new Set(['dawnFromTerror', 'blockFromTerror', 'reserveItems']);
  const out = [];
  for (const [name, value] of Object.entries(settings)) {
    if (typeof value !== 'number' || name === 'defeat') continue;
    const options = whole.has(name) ? [value - 1, value + 1].filter(v => v >= 0)
      : name === 'distanceDecay' ? [Math.max(0.3, +(value - 0.1).toFixed(2)), Math.min(0.95, +(value + 0.1).toFixed(2))]
        : value === 0 ? [1] : [+(value * 0.5).toFixed(3), +(value * 1.5).toFixed(3)];
    for (const next of [...new Set(options)].filter(v => v !== value)) out.push({ change: `${name} ${value} to ${next}`, settings: { ...settings, [name]: next } });
  }
  return out;
}

// The climb, the confirmation and the keeping. play(settings, firstSeed) plays the same games for any settings:
// seeds games from firstSeed for each seat count, and returns whether each was won.
export async function runHorrifiedTuning({
  memory, play, seeds, heroCounts, set, bag, firstSeed, confirmFirstSeed, maxPasses, base = {}, dryRun = false, log = () => {},
}) {
  const { checkHorrifiedSettings, describeHorrifiedSettings } = await import('../../src/horrified.js');
  const { horrifiedSettingsFrom, saveHorrifiedSettings } = await import('../../src/learnings.js');
  const { keepCandidate, resultText } = await import('./tune.mjs');
  const loaded = horrifiedSettingsFrom(memory);
  const start = checkHorrifiedSettings({ ...loaded.settings, ...base });
  if (!start) throw Error('--base gives settings Buddy cannot use');
  log(loaded.source === 'tuned' ? `Starting from the tuned settings in memory: ${describeHorrifiedSettings(loaded.settings)}.` : 'Starting from the built-in settings.');
  const games = seeds * heroCounts.length;
  log(`Tuning on seeds ${firstSeed} to ${firstSeed + seeds - 1} for ${heroCounts.join(' and ')} seats (${games} games a candidate).`);
  let current = start;
  let currentWins = await play(current, firstSeed);
  log(`Current settings win ${currentWins.filter(Boolean).length} of ${games}.`);
  const steps = [];
  for (let pass = 1; pass <= maxPasses; pass++) {
    const candidates = horrifiedNeighbours(current);
    const results = await Promise.all(candidates.map(candidate => play(candidate.settings, firstSeed)));
    const tried = candidates.map((candidate, i) => ({ ...candidate, wins: results[i], ...paired(results[i], currentWins) }));
    for (const entry of tried) log(`  pass ${pass}: ${entry.change.padEnd(30)} wins ${String(entry.winsA).padStart(3)} (current ${entry.winsB}); apart ${entry.onlyA}:${entry.onlyB}${keepCandidate({ wins: entry.onlyA, races: entry.onlyA + entry.onlyB }) ? ', passes' : ''}`);
    const passing = tried.filter(entry => entry.winsA > entry.winsB && keepCandidate({ wins: entry.onlyA, races: entry.onlyA + entry.onlyB })).sort((a, b) => b.winsA - a.winsA);
    if (!passing.length) break;
    const best = passing[0];
    steps.push({ change: best.change, wins: best.winsA, before: best.winsB, apart: [best.onlyA, best.onlyB] });
    log(`Pass ${pass} keeps ${best.change}: ${best.winsA} wins against ${best.winsB}, ${best.onlyA}:${best.onlyB} where they differ.`);
    current = best.settings;
    currentWins = best.wins;
  }
  if (!steps.length) {
    log('No candidate beat the current settings, so nothing was kept.');
    return { kept: false, start, settings: start, steps };
  }
  const [after, before] = await Promise.all([play(current, confirmFirstSeed), play(start, confirmFirstSeed)]);
  const p = paired(after, before);
  const confirmation = { ...p, firstSeed: confirmFirstSeed };
  log(`Confirmation on seeds ${confirmFirstSeed} to ${confirmFirstSeed + seeds - 1}: ${p.winsA} wins against ${p.winsB}; of the ${p.onlyA + p.onlyB} games that tell them apart, the new settings won ${resultText({ wins: p.onlyA, races: p.onlyA + p.onlyB })}.`);
  if (!(p.winsA > p.winsB && keepCandidate({ wins: p.onlyA, races: p.onlyA + p.onlyB }))) {
    log('The new settings did not beat the settings before on the confirmation seeds, so nothing was kept.');
    return { kept: false, start, settings: current, steps, confirmation };
  }
  if (dryRun) {
    log(`Would keep: ${describeHorrifiedSettings(current)} (dry run, nothing written).`);
    return { kept: false, dryRun: true, start, settings: current, steps, confirmation };
  }
  const part = saveHorrifiedSettings(memory, {
    settings: current, previous: start, onlyNew: p.onlyA, onlyOld: p.onlyB, games: p.games, firstSeed: confirmFirstSeed, seeds,
    seats: heroCounts, monsters: set, bag, steps,
  });
  log(`Kept: ${describeHorrifiedSettings(current)}. Written to ${memory.folder} as ${part.file}.`);
  return { kept: true, start, settings: current, steps, confirmation, part };
}

async function main(argv) {
  const { checkHorrifiedSettings, describeHorrifiedSettings } = await import('../../src/horrified.js');
  const { GameMemory, memoryHome } = await import('../../src/game-memory.js');
  const { packFor } = await import('../../src/game-packs.js');
  const { horrifiedSettingsFrom } = await import('../../src/learnings.js');
  const { checkTabletopSimulator } = await import('./harness.mjs');
  const { gameFor } = await import('./hr-bench.mjs');
  const { resultText } = await import('./tune.mjs');
  const say = text => process.stdout.write(text + '\n');
  const games = Number(option(argv, 'games', '200'));
  const firstSeed = Number(option(argv, 'first-seed', '1'));
  const heroCounts = option(argv, 'heroes', '2,3').split(',').map(Number);
  const set = option(argv, 'monster-set', 'dracula,creature').split(',');
  const bag = option(argv, 'bag', 'rulebook');
  const maxPasses = Number(option(argv, 'max-passes', '3'));
  const confirmFirstSeed = Number(option(argv, 'confirm-first-seed', '5001'));
  const dryRun = argv.includes('--dry-run');
  const memory = GameMemory.open({ home: option(argv, 'memory-home', memoryHome()), pack: packFor('horrified'), report: say });
  if (!memory) return 1;
  const compare = option(argv, 'compare');
  // --base a=1,b=2: these settings over the ones Buddy uses now (for --compare and the climb).
  const base = Object.fromEntries((option(argv, 'base', '') || '').split(',').filter(Boolean).map(pair => { const [name, value] = pair.split('='); return [name, Number(value)]; }));
  try { setPriority(constants.priority.PRIORITY_BELOW_NORMAL); } catch {}
  const ttsOpen = Boolean(await checkTabletopSimulator());
  const cores = availableParallelism();
  const workers = Number(option(argv, 'workers', String(ttsOpen ? Math.max(1, Math.floor(cores / 4)) : Math.max(1, Math.min(16, cores - 2)))));
  const out = option(argv, 'out', join(tmpdir(), `hr-tune-${Date.now()}.json`));
  if (ttsOpen) say(`Tabletop Simulator is open, so the tuner runs below normal priority on ${workers} of ${cores} cores.`);
  const races = pool(workers);
  const specsFrom = from => heroCounts.flatMap(heroes => Array.from({ length: games }, (_, i) => ({ ...gameFor(from + i, heroes, set.length), monsters: set, bag })));
  const play = (settings, from = firstSeed) => Promise.all(specsFrom(from).map(spec => races.play({ ...spec, settings }).then(result => result.won)));
  const count = games * heroCounts.length;
  const lines = [];
  const log = line => { lines.push(line); say(line); };
  const started = Date.now();
  try {
    say(`Horrified settings tuner: ${count} games a candidate (${heroCounts.join(' and ')} seats, ${set.join(' and ')}, the ${bag} bag), ${workers} workers, memory in ${memory.folder}${dryRun ? ' (dry run)' : ''}.`);
    if (compare) {
      const current = checkHorrifiedSettings({ ...horrifiedSettingsFrom(memory).settings, ...base });
      const changed = { ...current };
      for (const pair of compare.split(',')) { const [name, value] = pair.split('='); changed[name] = Number(value); }
      if (!current || !checkHorrifiedSettings(changed)) {
        say('--base or --compare gives settings Buddy cannot use.');
        return 1;
      }
      const [wins, currentWins] = await Promise.all([play(changed), play(current)]);
      const p = paired(wins, currentWins);
      log(`${compare}: wins ${p.winsA} of ${count} against ${p.winsB}; of the ${p.onlyA + p.onlyB} games that tell them apart, ${compare} won ${resultText({ wins: p.onlyA, races: p.onlyA + p.onlyB })}.`);
      return 0;
    }
    const outcome = await runHorrifiedTuning({ memory, play, seeds: games, heroCounts, set, bag, firstSeed, confirmFirstSeed, maxPasses, base, dryRun, log });
    say(`Settings now: ${describeHorrifiedSettings(outcome.kept ? outcome.settings : outcome.start)}.`);
    writeFileSync(out, JSON.stringify({
      tool: 'test/bench/hr-tune.mjs', argv, minutes: (Date.now() - started) / 60000, games: count, firstSeed, confirmFirstSeed,
      kept: outcome.kept, start: outcome.start, settings: outcome.settings, steps: outcome.steps, confirmation: outcome.confirmation ?? null, lines,
    }, null, 1));
    say('Raw results: ' + out);
    return 0;
  } finally {
    races.close();
  }
}

if (process.argv.includes('--run')) process.exitCode = await main(process.argv.slice(2));
