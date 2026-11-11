// Tunes the rules-based Horrified Buddy's settings (src/horrified.js) against the real rules logic, as fr-tune.mjs does
// for Flamme Rouge. Development tool, not part of npm test: without --run it does nothing.
//
//   node test/bench/hr-tune.mjs --run
//   node test/bench/hr-tune.mjs --run --games 80 --heroes 2,3 --monster-set dracula,creature --compare reserveBonus=0,bareExposure=1
//
// Horrified is cooperative, so a candidate is raced against the current settings on the same games: the same seeds,
// Heroes, Monsters and bag. Only games where exactly one of them wins tell them apart. A candidate is kept when it
// wins more of those, with the lower end of the 95% interval above an even split (the keep rule from tune.mjs), and
// the climb repeats until none passes. --compare a=1,b=2 only compares those settings with the defaults, or with
// --base a=1,b=2 when given.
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

async function main(argv) {
  const { defaultHorrifiedSettings } = await import('../../src/horrified.js');
  const { checkTabletopSimulator } = await import('./harness.mjs');
  const { gameFor } = await import('./hr-bench.mjs');
  const { keepCandidate, resultText } = await import('./tune.mjs');
  const say = text => process.stdout.write(text + '\n');
  const games = Number(option(argv, 'games', '80'));
  const firstSeed = Number(option(argv, 'first-seed', '1'));
  const heroCounts = option(argv, 'heroes', '2,3').split(',').map(Number);
  const set = option(argv, 'monster-set', 'dracula,creature').split(',');
  const bag = option(argv, 'bag', 'rulebook');
  const maxPasses = Number(option(argv, 'max-passes', '3'));
  const compare = option(argv, 'compare');
  // --base a=1,b=2: start from these settings instead of the defaults (for --compare and the climb).
  const base = Object.fromEntries((option(argv, 'base', '') || '').split(',').filter(Boolean).map(pair => { const [name, value] = pair.split('='); return [name, Number(value)]; }));
  try { setPriority(constants.priority.PRIORITY_BELOW_NORMAL); } catch {}
  const ttsOpen = Boolean(await checkTabletopSimulator());
  const cores = availableParallelism();
  const workers = Number(option(argv, 'workers', String(ttsOpen ? Math.max(1, Math.floor(cores / 4)) : Math.max(1, Math.min(16, cores - 2)))));
  const out = option(argv, 'out', join(tmpdir(), `hr-tune-${Date.now()}.json`));
  if (ttsOpen) say(`Tabletop Simulator is open, so the tuner runs below normal priority on ${workers} of ${cores} cores.`);
  const races = pool(workers);
  const specs = [];
  for (const heroes of heroCounts) for (let seed = firstSeed; seed < firstSeed + games; seed++) specs.push({ ...gameFor(seed, heroes, set.length), monsters: set, bag });
  const play = settings => Promise.all(specs.map(spec => races.play({ ...spec, settings }).then(result => result.won)));
  const lines = [];
  const log = line => { lines.push(line); say(line); };
  const started = Date.now();
  try {
    say(`Horrified settings tuner: ${specs.length} games a candidate (${heroCounts.join(' and ')} seats, ${set.join(' and ')}, the ${bag} bag), ${workers} workers.`);
    let current = { ...defaultHorrifiedSettings, ...base };
    let currentWins = await play(current);
    log(`Current settings win ${currentWins.filter(Boolean).length} of ${specs.length}.`);
    if (compare) {
      const changed = { ...current };
      for (const pair of compare.split(',')) { const [name, value] = pair.split('='); changed[name] = Number(value); }
      const wins = await play(changed);
      const p = paired(wins, currentWins);
      log(`${compare}: wins ${p.winsA} of ${specs.length} against ${p.winsB}; of the ${p.onlyA + p.onlyB} games that tell them apart, ${compare} won ${resultText({ wins: p.onlyA, races: p.onlyA + p.onlyB })}.`);
      return 0;
    }
    const steps = [];
    for (let pass = 1; pass <= maxPasses; pass++) {
      const candidates = horrifiedNeighbours(current);
      const results = await Promise.all(candidates.map(candidate => play(candidate.settings)));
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
    const changed = Object.fromEntries(Object.entries(current).filter(([name, value]) => defaultHorrifiedSettings[name] !== value));
    log(`Settings now: ${JSON.stringify(changed)} (the rest as the defaults).`);
    writeFileSync(out, JSON.stringify({ tool: 'test/bench/hr-tune.mjs', argv, minutes: (Date.now() - started) / 60000, games: specs.length, steps, settings: current, changed, lines }, null, 1));
    say('Raw results: ' + out);
    return 0;
  } finally {
    races.close();
  }
}

if (process.argv.includes('--run')) process.exitCode = await main(process.argv.slice(2));
