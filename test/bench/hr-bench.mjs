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
// Options: --games N per cell (200), --first-seed N (1), --workers N, --out PATH (raw results; default in the temp folder),
// --bag made-up|rulebook (horrified-bags.mjs), --player heuristic|plan|lookahead (plan: the rules-based player steered
// by the team plan, the teamPlan setting of docs/strategy.md phase S10; lookahead: the bench's look-ahead player, for
// comparison), --heroes 1,2,3,4, --monsters 2,3,4, --monster-set dracula,creature for one fixed set of Monsters,
// --settings name=value,... for the rules-based player, and --against heuristic|plan|lookahead, which plays the same
// games with a second player too and reports the paired comparison: only games won by exactly one count, and the
// first player is better when the lower end of the 95% interval of its share of those is above 50%.
import { writeFileSync } from 'node:fs';
import { availableParallelism, constants, setPriority, tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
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

// What a set of games shows: why and when they were lost, the Villagers saved and lost, how far each Monster's task
// got, the Items drawn, and how the players spent their actions.
export function detailOf(results) {
  const n = results.length;
  const mean = pick => results.reduce((total, result) => total + (pick(result) ?? 0), 0) / n;
  const event = name => mean(result => result.events[name]);
  const lost = results.filter(result => !result.won);
  const progress = {};
  for (const result of results) {
    for (const [monster, p] of Object.entries(result.progress ?? {})) {
      const entry = progress[monster] ??= { games: 0, defeated: 0, sums: {} };
      entry.games++;
      if (p.defeated) entry.defeated++;
      for (const [key, value] of Object.entries(p)) if (typeof value === 'number' && key !== 'target' && key !== 'lair') entry.sums[key] = (entry.sums[key] ?? 0) + value;
    }
  }
  const drawn = {};
  for (const result of results) for (const [strength, count] of Object.entries(result.drawn ?? {})) drawn[strength] = (drawn[strength] ?? 0) + count;
  const actions = {};
  for (const result of results) for (const [type, count] of Object.entries(result.actions ?? {})) actions[type] = (actions[type] ?? 0) + count / n;
  return {
    lostToTerror: lost.filter(result => result.reason === 'terror').length, lostToTime: lost.filter(result => result.reason === 'time').length,
    meanRoundLost: lost.length ? lost.reduce((total, result) => total + result.turns, 0) / lost.length : null,
    villagersSaved: event('safe'), villagersLost: event('villager-defeated'), heroesDefeated: event('hero-defeated'), rages: event('rage'),
    attacks: event('attack'), hits: event('hits'), hitsBlocked: event('hitsBlocked'), itemsDrawn: event('item'),
    drawnStrengths: drawn, progress: Object.fromEntries(Object.entries(progress).map(([monster, entry]) => [monster, {
      defeatedShare: entry.defeated / entry.games, ...Object.fromEntries(Object.entries(entry.sums).map(([key, sum]) => [key, sum / entry.games])),
    }])),
    actionsPerGame: actions, unusedActionsPerTurn: mean(result => result.unusedPerTurn),
  };
}

async function main(argv) {
  const { wilson } = await import('../../src/learnings.js');
  const { checkTabletopSimulator } = await import('./harness.mjs');
  const say = text => process.stdout.write(text + '\n');
  const games = Number(option(argv, 'games', '200'));
  const firstSeed = Number(option(argv, 'first-seed', '1'));
  const bag = option(argv, 'bag', 'made-up');
  const player = option(argv, 'player', 'heuristic');
  const fixed = option(argv, 'monster-set');
  // --settings name=value,...: the rules-based player's settings for this run (a tuned set, say).
  const settings = Object.fromEntries((option(argv, 'settings', '') || '').split(',').filter(Boolean).map(pair => { const [name, value] = pair.split('='); return [name, Number(value)]; }));
  const heroCounts = option(argv, 'heroes', '1,2,3,4').split(',').map(Number);
  const monsterCounts = fixed ? [fixed.split(',').length] : option(argv, 'monsters', '2,3,4').split(',').map(Number);
  try { setPriority(constants.priority.PRIORITY_BELOW_NORMAL); } catch {}
  const ttsOpen = Boolean(await checkTabletopSimulator());
  const cores = availableParallelism();
  const workers = Number(option(argv, 'workers', String(ttsOpen ? Math.max(1, Math.floor(cores / 4)) : Math.max(1, Math.min(16, cores - 2)))));
  const out = option(argv, 'out', join(tmpdir(), `hr-bench-${Date.now()}.json`));
  if (![games, firstSeed, workers, ...heroCounts, ...monsterCounts].every(Number.isInteger) || games < 1 || workers < 1) {
    say('--games, --first-seed, --workers, --heroes and --monsters must be whole numbers.');
    return 1;
  }
  const against = option(argv, 'against', null);
  const players = ['heuristic', 'plan', 'lookahead'];
  if (!['made-up', 'rulebook'].includes(bag) || !players.includes(player) || (against !== null && !players.includes(against))) {
    say('--bag is made-up or rulebook; --player and --against are heuristic, plan or lookahead.');
    return 1;
  }
  if (ttsOpen) say(`Tabletop Simulator is open, so the benchmark runs below normal priority on ${workers} of ${cores} cores.`);
  say(`Horrified benchmark: the ${player} player at every seat, the ${bag} Item bag, ${fixed ? 'Monsters ' + fixed : 'Monsters chosen by seed'}, ` +
    `${games} games a cell on seeds ${firstSeed} to ${firstSeed + games - 1}, ${workers} workers.`);
  const started = Date.now();
  const races = pool(workers);
  const cells = [];
  try {
    const jobs = [];
    for (const heroes of heroCounts) {
      for (const monsters of monsterCounts) {
        const cell = { heroes, monsters, results: [], other: [] };
        cells.push(cell);
        for (let seed = firstSeed; seed < firstSeed + games; seed++) {
          const game = gameFor(seed, heroes, monsters);
          if (fixed) game.monsters = fixed.split(',');
          jobs.push(races.play({ ...game, bag, player, settings }).then(result => cell.results.push(result)));
          if (against) jobs.push(races.play({ ...game, bag, player: against, settings }).then(result => cell.other.push(result)));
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
    cell.detail = detailOf(cell.results);
    cell.summary = { games: n, won, winRate: won / n, interval95: [low, high], meanDefeated: mean('defeated'), meanTurns: mean('turns'), ...cell.detail };
    const s = cell.summary;
    say(`${String(cell.heroes).padStart(11)}  ${String(cell.monsters).padStart(8)}  ${String(n).padStart(5)}  ${String(won).padStart(3)}  ${pct(s.winRate).padStart(8)}  ` +
      `${(pct(low) + ' to ' + pct(high)).padEnd(16)}  ${(s.meanDefeated.toFixed(2) + ' of ' + cell.monsters).padStart(17)}  ${String(s.lostToTerror).padStart(14)}  ` +
      `${String(s.lostToTime).padStart(12)}  ${s.meanTurns.toFixed(1).padStart(10)}`);
  }
  say('');
  for (const cell of cells) {
    const d = cell.detail;
    const fixedNumber = x => x === null ? '-' : x.toFixed(1);
    say(`${cell.heroes} seats, ${cell.monsters} Monsters: lost in round ${fixedNumber(d.meanRoundLost)} on average; per game ${fixedNumber(d.villagersSaved)} Villagers saved, ` +
      `${fixedNumber(d.villagersLost)} lost, ${fixedNumber(d.heroesDefeated)} Heroes defeated, ${fixedNumber(d.rages)} rages; ${fixedNumber(d.attacks)} attacks, ` +
      `${fixedNumber(d.hits)} hits (${fixedNumber(d.hitsBlocked)} blocked); ${fixedNumber(d.itemsDrawn)} Items drawn; ${d.unusedActionsPerTurn.toFixed(2)} actions unused a turn.`);
    say(`   tasks: ${Object.entries(d.progress).map(([monster, p]) => `${monster} ${Object.entries(p).map(([k, v]) => `${k} ${k === 'defeatedShare' ? pct(v) : v.toFixed(2)}`).join(' ')}`).join('; ')}`);
    say(`   actions a game: ${Object.entries(d.actionsPerGame).sort((a, b) => b[1] - a[1]).map(([type, count]) => `${type} ${count.toFixed(1)}`).join(', ')}`);
  }
  // The team plan's cost: plans made a game and the time each took.
  const planned = cells.flatMap(cell => cell.results).filter(result => result.plans);
  if (planned.length) {
    const plans = planned.reduce((total, result) => total + result.plans, 0);
    const ms = planned.reduce((total, result) => total + result.planMs, 0);
    say(`Team plans: ${(plans / planned.length).toFixed(1)} a game, ${(ms / plans).toFixed(1)} ms each on average, the slowest ${Math.max(...planned.map(result => result.planMax)).toFixed(0)} ms.`);
  }
  if (against) {
    say('');
    say(`Paired with the ${against} player on the same games (only games won by exactly one count):`);
    for (const cell of cells) {
      const bySeed = new Map(cell.other.map(result => [result.seed, result]));
      let mine = 0;
      let theirs = 0;
      for (const result of cell.results) {
        const other = bySeed.get(result.seed);
        if (!other || result.won === other.won) continue;
        if (result.won) mine++; else theirs++;
      }
      const apart = mine + theirs;
      const [low, high] = apart ? wilson(mine, apart) : [0, 1];
      const otherWon = cell.other.filter(result => result.won).length;
      const terror = list => list.filter(result => !result.won && result.reason === 'terror').length / Math.max(1, list.filter(result => !result.won).length);
      cell.paired = { against, mine, theirs, apart, interval95: [low, high], otherWon, otherWinRate: otherWon / cell.other.length,
        terrorShare: terror(cell.results), otherTerrorShare: terror(cell.other) };
      say(`${cell.heroes} seats, ${cell.monsters} Monsters: ${player} ${cell.results.filter(r => r.won).length} won, ${against} ${otherWon}; ` +
        `apart ${apart}: ${player} ${mine}, ${against} ${theirs} (${apart ? pct(mine / apart) : '-'}, 95% ${pct(low)} to ${pct(high)}) ` +
        `${low > 0.5 ? 'BETTER' : high < 0.5 ? 'WORSE' : 'not settled'}; losses to Terror ${pct(cell.paired.terrorShare)} against ${pct(cell.paired.otherTerrorShare)}.`);
    }
  }
  const allDrawn = {};
  for (const cell of cells) for (const [k, v] of Object.entries(cell.detail.drawnStrengths)) allDrawn[k] = (allDrawn[k] ?? 0) + v;
  const total = Object.values(allDrawn).reduce((a, b) => a + b, 0);
  say(`Items drawn, by strength: ${Object.entries(allDrawn).sort().map(([k, v]) => `${k}: ${pct(v / total)}`).join(', ')}`);
  const minutes = (Date.now() - started) / 60000;
  say(`${cells.reduce((sum, cell) => sum + cell.results.length, 0)} games in ${minutes.toFixed(1)} minutes.`);
  writeFileSync(out, JSON.stringify({ tool: 'test/bench/hr-bench.mjs', argv, startedAt: new Date(started).toISOString(), minutes, games, firstSeed, workers, bag, player,
    against, cells: cells.map(cell => ({ heroes: cell.heroes, monsters: cell.monsters, summary: cell.summary, paired: cell.paired, results: cell.results, other: cell.other })) }, null, 1));
  say('Raw results: ' + out);
  return 0;
}

// Only when started as the command, not when another tool imports gameFor or detailOf.
if (process.argv.includes('--run') && import.meta.url === pathToFileURL(process.argv[1] ?? '').href) process.exitCode = await main(process.argv.slice(2));
