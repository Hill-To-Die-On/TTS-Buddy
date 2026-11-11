// Horrified benchmark: whole games of Universal Monsters through the real rules logic (tts/horrified/rules.lua), with
// no Tabletop Simulator, and the rules-based cooperative Buddy at every seat. Records the win rate by the number of
// Buddy seats (1 to 4) and Monsters (2, 3 or 4). Development tool, not part of npm test: without --run it does nothing.
//
//   node test/bench/hr-bench.mjs --run
//   node test/bench/hr-bench.mjs --run --games 100 --workers 8
//
// Each cell plays the same fixed seeds. A seed picks the Heroes (from the seven, never the Courier alone) and the
// Monsters (from the six; Frankenstein brings the Bride). The Item bag is made up (see horrified-engine.lua): most
// real tokens haven't been seen yet, so the numbers are a guide for comparing players, not a measure of the real game.
// Options: --games N per cell (200), --first-seed N (1), --workers N, --out PATH (raw results; default in the temp folder).
import { writeFileSync } from 'node:fs';
import { availableParallelism, constants, setPriority, tmpdir } from 'node:os';
import { join } from 'node:path';
import { Worker } from 'node:worker_threads';

function option(argv, name, fallback) {
  const i = argv.indexOf('--' + name);
  return i >= 0 && i + 1 < argv.length ? argv[i + 1] : fallback;
}

// Park-Miller, so the seeds choose the same Heroes and Monsters every time.
function chooser(seed) {
  let x = seed % 2147483647;
  if (x <= 0) x += 2147483646;
  return n => {
    x = (x * 48271) % 2147483647;
    return x % n;
  };
}
const heroColours = ['Yellow', 'Blue', 'Orange', 'Pink', 'Green', 'Red', 'Purple'];
const allMonsters = ['dracula', 'mummy', 'frankenstein', 'creature', 'wolfman', 'invisibleman'];
function pick(list, count, next) {
  const pool = [...list];
  const out = [];
  while (out.length < count) out.push(pool.splice(next(pool.length), 1)[0]);
  return out;
}
export function gameFor(seed, heroes, monsters) {
  const next = chooser(seed * 7919 + heroes * 104729 + monsters * 1299709);
  let seats = pick(heroColours, heroes, next);
  if (heroes === 1 && seats[0] === 'Pink') seats = ['Red'];
  return { seed, seats, monsters: pick(allMonsters, monsters, next) };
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

async function main(argv) {
  const { wilson } = await import('../../src/learnings.js');
  const { checkTabletopSimulator } = await import('./harness.mjs');
  const say = text => process.stdout.write(text + '\n');
  const games = Number(option(argv, 'games', '200'));
  const firstSeed = Number(option(argv, 'first-seed', '1'));
  try { setPriority(constants.priority.PRIORITY_BELOW_NORMAL); } catch {}
  const ttsOpen = Boolean(await checkTabletopSimulator());
  const cores = availableParallelism();
  const workers = Number(option(argv, 'workers', String(ttsOpen ? Math.max(1, Math.floor(cores / 4)) : Math.max(1, Math.min(16, cores - 2)))));
  const out = option(argv, 'out', join(tmpdir(), `hr-bench-${Date.now()}.json`));
  if (![games, firstSeed, workers].every(Number.isInteger) || games < 1 || workers < 1) { say('--games, --first-seed and --workers must be whole numbers.'); return 1; }
  if (ttsOpen) say(`Tabletop Simulator is open, so the benchmark runs below normal priority on ${workers} of ${cores} cores.`);
  say(`Horrified benchmark: the rules-based Buddy at every seat, ${games} games a cell on seeds ${firstSeed} to ${firstSeed + games - 1}, ${workers} workers.`);
  const started = Date.now();
  const races = pool(workers);
  const cells = [];
  try {
    const jobs = [];
    for (const heroes of [1, 2, 3, 4]) {
      for (const monsters of [2, 3, 4]) {
        const cell = { heroes, monsters, results: [] };
        cells.push(cell);
        for (let seed = firstSeed; seed < firstSeed + games; seed++) {
          jobs.push(races.play(gameFor(seed, heroes, monsters)).then(result => cell.results.push(result)));
        }
      }
    }
    await Promise.all(jobs);
  } finally {
    races.close();
  }
  const pct = x => (100 * x).toFixed(1) + '%';
  say('');
  say('Buddy seats  Monsters  Games  Won  Win rate  95% interval      Monsters defeated  Lost to Terror  Lost to time  Mean turns');
  for (const cell of cells) {
    const n = cell.results.length;
    const won = cell.results.filter(result => result.won).length;
    const [low, high] = wilson(won, n);
    const mean = key => cell.results.reduce((total, result) => total + result[key], 0) / n;
    cell.summary = {
      games: n, won, winRate: won / n, interval95: [low, high], meanDefeated: mean('defeated'), meanTurns: mean('turns'),
      lostToTerror: cell.results.filter(result => !result.won && result.reason === 'terror').length,
      lostToTime: cell.results.filter(result => !result.won && result.reason === 'time').length,
    };
    const s = cell.summary;
    say(`${String(cell.heroes).padStart(11)}  ${String(cell.monsters).padStart(8)}  ${String(n).padStart(5)}  ${String(won).padStart(3)}  ${pct(s.winRate).padStart(8)}  ` +
      `${(pct(low) + ' to ' + pct(high)).padEnd(16)}  ${(s.meanDefeated.toFixed(2) + ' of ' + cell.monsters).padStart(17)}  ${String(s.lostToTerror).padStart(14)}  ` +
      `${String(s.lostToTime).padStart(12)}  ${s.meanTurns.toFixed(1).padStart(10)}`);
  }
  const minutes = (Date.now() - started) / 60000;
  say(`${cells.reduce((total, cell) => total + cell.results.length, 0)} games in ${minutes.toFixed(1)} minutes.`);
  writeFileSync(out, JSON.stringify({ tool: 'test/bench/hr-bench.mjs', argv, startedAt: new Date(started).toISOString(), minutes, games, firstSeed, workers,
    cells: cells.map(cell => ({ heroes: cell.heroes, monsters: cell.monsters, summary: cell.summary, results: cell.results })) }, null, 1));
  say('Raw results: ' + out);
  return 0;
}

if (process.argv.includes('--run')) process.exitCode = await main(process.argv.slice(2));
