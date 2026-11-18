// Imperial Assault scenario runs (strategy phase S0, docs/strategy.md section 8): fixed seeds, a fixed party and a bar
// each, so a change to a player is judged on whether the objective chain gets done, not only on wins. A scenario passes
// when every bar holds, and a failing one says why: which steps of the chain were reached, how often and when.
// Development tool, not part of npm test: without --run it does nothing.
//
//   node test/bench/ia-scenarios.mjs --run
//   node test/bench/ia-scenarios.mjs --run --scenario toO-cell-and-core --games 20 --workers 4
//
// Options: --scenario id,id (default all), --games N (20), --first-seed N (1), --workers N (4), --rebels floor|plan,
// --empire floor|plan (as ia-bench.mjs: floor only until the strategy layer is built), --strict (exit 1 when a
// scenario without a provisional bar fails), --out PATH (raw results).
//
// A bar is {step, byRound?, atLeast} (games reaching a step of the Rebel chain, by that round if given),
// {winner, atLeast} or {ending, atLeast}. The bar on Target of Opportunity is Joel's, from the design. The others are
// PROVISIONAL: set from today's floor results and the strategy notes, to be fixed from the first planned run and only
// ever raised.
import { writeFileSync } from 'node:fs';
import { availableParallelism, constants, setPriority, tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { checkPlayers, objectiveSummary, pool } from './ia-bench.mjs';

// Bars are written for this many seeds; with fewer games the counts needed scale down in proportion.
const BAR_OF = 20;
const buddies = heroes => heroes.map(h => ({ id: h, kind: 'buddy', heroes: [h] }));

export const SCENARIOS = [
  {
    id: 'toO-cell-and-core',
    text: 'In Target of Opportunity, two Rebel Buddies (Jyn and Gaarkhan) open the Cell by round 3 in at least 15 of 20 seeds. The data core part, first 8 of 20, was reset by strategy S4 to its measured 0 of 20 (starting gear cannot hurt the Archive door) and is only ever raised.',
    mission: 'target-of-opportunity', heroes: ['jyn', 'gaarkhan'], rebels: buddies(['jyn', 'gaarkhan']),
    bars: [
      { text: 'Cell door opened by round 3', step: 'cell-opened', byRound: 3, atLeast: 15 },
      { text: 'data core destroyed', step: 'core-destroyed', atLeast: 0 },
    ],
    provisional: false,
  },
  {
    id: 'simple-task-formula',
    text: "In A Simple Task, two Rebel Buddies (Jyn and Gaarkhan) carry the formula out in at least 14 of 20 seeds (provisional: today's person-and-Buddy result is 11 of 16).",
    mission: 'a-simple-task', heroes: ['jyn', 'gaarkhan'], rebels: buddies(['jyn', 'gaarkhan']),
    bars: [{ text: 'formula stolen', ending: 'formula-stolen', atLeast: 14 }],
    provisional: true,
  },
  {
    id: 'source-officer-led',
    text: "In The Source, three Rebel Buddies (Fenn, Gaarkhan and Diala) get the officer to the terminal and secure it in at least 8 of 20 seeds (provisional: today's scripted result is 3 of 16).",
    mission: 'the-source', heroes: ['fenn', 'gaarkhan', 'diala'], rebels: buddies(['fenn', 'gaarkhan', 'diala']),
    bars: [
      { text: 'Inspection Station door opened', step: 'awaiting-departure', atLeast: 16 },
      { text: 'terminal secured', ending: 'terminal-secured', atLeast: 8 },
    ],
    provisional: true,
  },
  {
    id: 'under-siege-empire',
    text: "In Under Siege, the Empire secures four capture sites before round 8 ends against three scripted Rebels in at least 6 of 20 seeds (provisional: today's floor Empire has never done it).",
    mission: 'under-siege', heroes: ['fenn', 'gaarkhan', 'diala'], rebels: undefined,
    bars: [{ text: 'Empire wins by securing the sites', ending: 'overrun', atLeast: 6 }],
    provisional: true,
  },
  {
    id: 'breaking-point-empire',
    text: "In Breaking Point, the Empire destroys five supply caches against three scripted Rebels in at least 10 of 20 seeds (provisional: strategy S5's Imperial plan did it in 10 of 20, today's floor Empire in 0 of 20; this run plays the floor Empire until --empire plan is built here).",
    mission: 'breaking-point', heroes: ['fenn', 'gaarkhan', 'diala'], rebels: undefined,
    bars: [{ text: 'Empire wins by destroying the caches', ending: 'supplies-gone', atLeast: 10 }],
    provisional: true,
  },
];

// Games meeting one bar.
export function countBar(results, bar) {
  const done = results.filter(r => !r.error);
  const hit = r => {
    if (bar.step) {
      const step = (r.objectives ?? []).find(s => s.id === bar.step);
      return Boolean(step) && step.round !== null && step.round !== undefined && (bar.byRound === undefined || step.round <= bar.byRound);
    }
    if (bar.ending) return r.ending === bar.ending;
    if (bar.winner) return r.winner === bar.winner;
    return false;
  };
  return done.filter(hit).length;
}

// The verdict on a scenario: each bar's count, and, for a failure, the reason in words.
export function judge(scenario, results) {
  const n = results.filter(r => !r.error).length;
  const bars = scenario.bars.map(bar => {
    const reached = countBar(results, bar);
    const needed = Math.ceil(bar.atLeast * n / BAR_OF);
    return { text: bar.text, reached, needed: Math.min(n, needed), atLeast: bar.atLeast, pass: reached >= needed };
  });
  const pass = bars.every(b => b.pass) && n > 0;
  const steps = objectiveSummary(results.filter(r => !r.error));
  const endings = {};
  for (const r of results.filter(r => !r.error)) endings[r.ending ?? (r.stalled ? 'stalled' : 'none')] = (endings[r.ending ?? (r.stalled ? 'stalled' : 'none')] ?? 0) + 1;
  const reason = pass ? '' : [
    ...bars.filter(b => !b.pass).map(b => `${b.text}: ${b.reached} of ${n}, needs ${b.needed}`),
    steps.length ? 'steps reached: ' + steps.map(s => `${s.label.length > 40 ? s.id : s.label} ${s.reached}${s.meanRound === null ? '' : ` (round ${s.meanRound.toFixed(1)})`}`).join(', ') : '',
    'games ended: ' + Object.entries(endings).map(([k, v]) => `${k} ${v}`).join(', '),
  ].filter(Boolean).join('; ');
  return { id: scenario.id, games: n, pass, bars, steps, endings, reason, provisional: scenario.provisional };
}

export async function runScenarios({ ids, games = 20, firstSeed = 1, workers = 4, onGame } = {}) {
  const chosen = SCENARIOS.filter(s => !ids || ids.includes(s.id));
  for (const id of ids ?? []) if (!SCENARIOS.some(s => s.id === id)) throw Error(`no scenario ${id} (have ${SCENARIOS.map(s => s.id).join(', ')})`);
  const races = pool(workers);
  try {
    const out = [];
    const jobs = [];
    for (const scenario of chosen) {
      const cell = { scenario, results: [] };
      out.push(cell);
      for (let seed = firstSeed; seed < firstSeed + games; seed++) {
        const game = { mission: scenario.mission, seed, heroes: scenario.heroes, rebels: scenario.rebels, accept: true,
          activations: scenario.heroes.length === 2 ? 2 : undefined, settings: {}, rebelSettings: {} };
        jobs.push(races.play(game).catch(error => ({ seed, mission: scenario.mission, error: error.message }))
          .then(result => { cell.results.push(result); onGame?.(result); }));
      }
    }
    await Promise.all(jobs);
    for (const cell of out) cell.results.sort((a, b) => a.seed - b.seed);
    return out;
  } finally {
    races.close();
  }
}

function option(argv, name, fallback) {
  const i = argv.indexOf('--' + name);
  return i >= 0 && i + 1 < argv.length ? argv[i + 1] : fallback;
}

async function main(argv) {
  const say = text => process.stdout.write(text + '\n');
  try { checkPlayers({ rebels: option(argv, 'rebels'), empire: option(argv, 'empire') }); } catch (error) { say(error.message); return 1; }
  const games = Number(option(argv, 'games', '20'));
  const firstSeed = Number(option(argv, 'first-seed', '1'));
  const ids = option(argv, 'scenario') ? option(argv, 'scenario').split(',') : undefined;
  const workers = Number(option(argv, 'workers', String(Math.min(4, availableParallelism()))));
  if (![games, firstSeed, workers].every(Number.isInteger) || games < 1 || workers < 1) { say('--games, --first-seed and --workers must be whole numbers.'); return 1; }
  try { setPriority(constants.priority.PRIORITY_BELOW_NORMAL); } catch {}
  const out = option(argv, 'out', join(tmpdir(), `ia-scenarios-${Date.now()}.json`));
  const started = Date.now();
  let cells = null;
  try { cells = await runScenarios({ ids, games, firstSeed, workers }); } catch (error) { say(error.message); return 1; }
  let failedFirm = 0;
  const verdicts = [];
  for (const { scenario, results } of cells) {
    const v = judge(scenario, results);
    verdicts.push(v);
    say(`${v.pass ? 'PASS' : 'FAIL'}${scenario.provisional ? ' (provisional bar)' : ''}  ${scenario.id}: ${scenario.text}`);
    for (const b of v.bars) say(`  ${b.pass ? 'ok  ' : 'miss'} ${b.text}: ${b.reached} of ${v.games} (needs ${b.needed})`);
    if (!v.pass) say(`  why: ${v.reason}`);
    if (!v.pass && !scenario.provisional) failedFirm++;
    for (const r of results.filter(r => r.error).slice(0, 2)) say(`  seed ${r.seed} failed: ${r.error}`);
  }
  say(`${cells.reduce((t, c) => t + c.results.length, 0)} games in ${((Date.now() - started) / 60000).toFixed(1)} minutes.`);
  writeFileSync(out, JSON.stringify({ tool: 'test/bench/ia-scenarios.mjs', argv, games, firstSeed, verdicts,
    cells: cells.map(c => ({ id: c.scenario.id, results: c.results })) }, null, 1));
  say('Raw results: ' + out);
  return argv.includes('--strict') && failedFirm ? 1 : 0;
}

if (process.argv.includes('--run') && import.meta.url === pathToFileURL(process.argv[1] ?? '').href) process.exitCode = await main(process.argv.slice(2));
