// Imperial Assault benchmark: whole missions through the real tactics rules (tts/imperial-assault/tactics/), the
// mission tracker and the offline games master (player/match.lua), with Buddy's rules-based Imperial player against
// the scripted Rebel player. Records the Empire's win rate, how games end, game lengths and the time each choice takes.
// Development tool, not part of npm test: without --run it does nothing.
//
//   node test/bench/ia-bench.mjs --run
//   node test/bench/ia-bench.mjs --run --games 200 --workers 12 --settings guard=6,blockDoor=10
//
// Every mission in tts/imperial-assault/missions/ with a grid in tts/imperial-assault/maps/ is played (all 30 Core
// missions and the Tutorial), each on the same seeds. Options: --games N per mission (100), --first-seed N (1), --workers N (4), --missions
// a,b (default: all with a grid), --heroes fenn,gaarkhan,diala, --activations N (each hero's activations a round; left
// out, as the rules give them: three heroes pass a second token round, two heroes should be given 2), --settings name=value,... for the Imperial player, --rebel-settings name=value,... for the
// Rebel player, --check (check the state after every choice; slower), --out PATH (raw results; default in the temp folder).
// --rebels floor|plan and --empire floor|plan pick the player for each side (floor now; plan is refused until the strategy layer is built).
// Per mission the report gives the win rate, each step of the Rebel objective chain (games that reached it and the mean
// round it was first reached), kills and wounds, stalls and refused answers, and the time per choice.
// --step-cap N (3000) ends a game that has made N choices without finishing; it is counted as a stalled game and listed
// with its mission, seed, round reached and last choices (a player or the runner looping on a choice that changes nothing).
// --team buddy: two heroes a game, picked by seed from the six, the first played by a scripted stand-in for a person and
// the second by the Rebel Buddy (IARebel); --team script: the same pairs with both scripted, to compare. --decline: the
// scripted person says no to every proposal.
import { readdirSync, writeFileSync } from 'node:fs';
import { availableParallelism, constants, setPriority, tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { Worker } from 'node:worker_threads';

function option(argv, name, fallback) {
  const i = argv.indexOf('--' + name);
  return i >= 0 && i + 1 < argv.length ? argv[i + 1] : fallback;
}
const pairs = text => Object.fromEntries((text || '').split(',').filter(Boolean).map(pair => {
  const [name, value] = pair.split('=');
  return [name, Number(value)];
}));

const root = fileURLToPath(new URL('../../', import.meta.url));
const luaFiles = dir => readdirSync(join(root, 'tts/imperial-assault', dir)).filter(name => name.endsWith('.lua')).sort();
export const benchFiles = () => ({
  maps: luaFiles('maps').filter(name => name !== 'map.lua'),
  missions: luaFiles('missions').filter(name => name !== 'mission.lua'),
});

export function pool(size, files = benchFiles()) {
  const workers = Array.from({ length: size }, () => new Worker(new URL('./ia-worker.mjs', import.meta.url), { workerData: files }));
  const idle = [...workers];
  const queue = [];
  const running = new Map();
  let nextId = 0;
  const pump = () => {
    while (idle.length && queue.length) {
      const worker = idle.pop();
      const job = queue.shift();
      running.set(job.id, job);
      worker.postMessage({ id: job.id, ...job.message });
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
    worker.on('error', error => { for (const job of running.values()) job.reject(error); });
  }
  const send = message => new Promise((resolve, reject) => { queue.push({ id: nextId++, message, resolve, reject }); pump(); });
  return {
    play: game => send({ game }),
    campaign: campaign => send({ campaign }),
    missions: () => send({ list: true }),
    close: () => { for (const worker of workers) worker.postMessage({ close: true }); },
  };
}

// What a set of games shows.
export function summary(results, wilson) {
  const done = results.filter(r => !r.error);
  const n = done.length;
  const won = done.filter(r => r.winner === 'imperial').length;
  const mean = pick => n ? done.reduce((total, r) => total + (pick(r) ?? 0), 0) / n : 0;
  const endings = {};
  for (const r of done) endings[r.ending ?? (r.stalled ? 'stalled' : 'none')] = (endings[r.ending ?? (r.stalled ? 'stalled' : 'none')] ?? 0) + 1;
  const lengths = {};
  for (const r of done) lengths[r.rounds] = (lengths[r.rounds] ?? 0) + 1;
  const chosen = {};
  for (const r of done) for (const id of r.chosen ?? []) chosen[id] = (chosen[id] ?? 0) + 1;
  const choices = side => done.reduce((t, r) => t + r.choices[side], 0);
  const seconds = side => done.reduce((t, r) => t + r.time[side], 0);
  const slowest = side => done.reduce((t, r) => Math.max(t, r.slowest[side]), 0);
  return {
    games: n, errors: results.length - n, imperialWins: won, imperialWinRate: n ? won / n : 0, interval95: wilson(won, n), endings,
    meanRounds: mean(r => r.rounds), lengths, meanObjectsLeft: mean(r => r.objectsLeft), meanHeroesWounded: mean(r => r.heroesWounded),
    meanImperialDefeated: mean(r => r.imperialDefeated), meanThreatSpent: mean(r => r.threatSpent), chosen,
    imperialChoicesPerGame: choices('imperial') / Math.max(1, n), rebelChoicesPerGame: choices('rebel') / Math.max(1, n),
    msPerImperialChoice: 1000 * seconds('imperial') / Math.max(1, choices('imperial')), msPerRebelChoice: 1000 * seconds('rebel') / Math.max(1, choices('rebel')),
    slowestImperialChoiceMs: 1000 * slowest('imperial'), slowestRebelChoiceMs: 1000 * slowest('rebel'),
    rebelWins: done.filter(r => r.winner === 'rebel').length, stalled: done.filter(r => r.stalled).length,
    refused: done.reduce((t, r) => t + (r.refused ?? 0), 0), meanKills: mean(r => r.kills ?? r.imperialDefeated), meanWounds: mean(r => r.wounds ?? r.heroesWounded),
    objectives: objectiveSummary(done), counters: counterSummary(done),
  };
}

// The Rebel objective chain over a set of games: for each step, the games that reached it and the mean and range of the
// round it was first reached in (steps come from ia-bench.lua: the mission script's events and endings, or its own table).
export function objectiveSummary(done) {
  const order = [];
  const steps = new Map();
  for (const r of done) {
    for (const step of r.objectives ?? []) {
      if (!steps.has(step.id)) { steps.set(step.id, { id: step.id, label: step.label, games: 0, reached: 0, rounds: [] }); order.push(step.id); }
      const s = steps.get(step.id);
      s.games++;
      if (step.round !== null && step.round !== undefined) { s.reached++; s.rounds.push(step.round); }
    }
  }
  return order.map(id => {
    const s = steps.get(id);
    const total = s.rounds.reduce((a, b) => a + b, 0);
    return { id: s.id, label: s.label, games: s.games, reached: s.reached, meanRound: s.reached ? total / s.reached : null,
      earliest: s.reached ? Math.min(...s.rounds) : null, latest: s.reached ? Math.max(...s.rounds) : null };
  });
}

// The tracker's counters at the end of each game (a mission's own score, such as Under Siege's capture sites), averaged.
function counterSummary(done) {
  const sums = {};
  for (const r of done) for (const [k, v] of Object.entries(r.counters ?? {})) sums[k] = (sums[k] ?? 0) + v;
  return Object.fromEntries(Object.entries(sums).map(([k, v]) => [k, v / Math.max(1, done.length)]));
}

// Which player plays each side: floor (today's tuned rules players) now; plan arrives with the strategy phases S4 and S5.
export function checkPlayers({ rebels = 'floor', empire = 'floor' } = {}) {
  const built = { rebels: 'S4', empire: 'S5' };
  for (const [flag, value] of [['rebels', rebels], ['empire', empire]]) {
    if (value === 'plan') throw Error(`--${flag} plan is not built yet (strategy phase ${built[flag]}, docs/strategy.md section 10); use floor.`);
    if (value !== 'floor') throw Error(`--${flag} must be floor (or plan, once it is built), not ${value}.`);
  }
  return { rebels, empire };
}

const allHeroes = ['fenn', 'gaarkhan', 'diala', 'gideon', 'jyn', 'mak'];
// The two heroes of a team game on this seed: a fixed draw, the same for --team buddy and --team script.
export function pairFor(seed) {
  let x = (seed * 7919 + 104729) % 2147483647;
  const next = n => { for (let i = 0; i < 3; i++) x = (x * 48271) % 2147483647; return Math.floor((x / 2147483647) * n); };
  const pool = [...allHeroes];
  return [pool.splice(next(pool.length), 1)[0], pool.splice(next(pool.length), 1)[0]];
}

export async function runBench({ games = 100, firstSeed = 1, workers, missions, heroes, activations, settings = {}, rebelSettings = {}, check = false, team, decline = false, stepCap, onGame } = {}) {
  const races = pool(workers);
  try {
    const available = await races.missions();
    const chosen = missions ?? available;
    for (const id of chosen) if (!available.includes(id)) throw Error(`no mission ${id} with a grid (have ${available.join(', ')})`);
    const cells = [];
    const jobs = [];
    for (const mission of chosen) {
      const cell = { mission, results: [] };
      cells.push(cell);
      for (let seed = firstSeed; seed < firstSeed + games; seed++) {
        let game = { mission, seed, heroes, activations, settings, rebelSettings, check, stepCap };
        if (team) {
          const [person, buddy] = pairFor(seed);
          game = { ...game, heroes: [person, buddy], accept: !decline,
            rebels: team === 'buddy' ? [{ id: 'person', kind: 'person', heroes: [person] }, { id: 'buddy', kind: 'buddy', heroes: [buddy] }] : undefined };
        }
        jobs.push(races.play(game)
          .catch(error => ({ seed, mission, error: error.message }))
          .then(result => { cell.results.push(result); onGame?.(result); }));
      }
    }
    await Promise.all(jobs);
    for (const cell of cells) cell.results.sort((a, b) => a.seed - b.seed);
    return cells;
  } finally {
    races.close();
  }
}

async function main(argv) {
  const { wilson } = await import('../../src/learnings.js');
  const { checkTabletopSimulator } = await import('./harness.mjs');
  const say = text => process.stdout.write(text + '\n');
  const games = Number(option(argv, 'games', '100'));
  const firstSeed = Number(option(argv, 'first-seed', '1'));
  const activations = option(argv, 'activations') ? Number(option(argv, 'activations')) : undefined;
  const heroes = option(argv, 'heroes', 'fenn,gaarkhan,diala').split(',');
  const missions = option(argv, 'missions', '') ? option(argv, 'missions').split(',') : undefined;
  const settings = pairs(option(argv, 'settings', ''));
  const rebelSettings = pairs(option(argv, 'rebel-settings', ''));
  const team = option(argv, 'team');
  const stepCap = option(argv, 'step-cap') ? Number(option(argv, 'step-cap')) : undefined;
  let players = null;
  try { players = checkPlayers({ rebels: option(argv, 'rebels'), empire: option(argv, 'empire') }); } catch (error) { say(error.message); return 1; }
  if (team && !['buddy', 'script'].includes(team)) { say('--team is buddy or script.'); return 1; }
  try { setPriority(constants.priority.PRIORITY_BELOW_NORMAL); } catch {}
  const ttsOpen = Boolean(await checkTabletopSimulator());
  const cores = availableParallelism();
  // Several sessions and The User share this PC: 4 workers unless asked for more (6 at most when the host is quiet).
  const workers = Number(option(argv, 'workers', String(Math.min(4, ttsOpen ? Math.max(1, Math.floor(cores / 4)) : cores))));
  const out = option(argv, 'out', join(tmpdir(), `ia-bench-${Date.now()}.json`));
  if (![games, firstSeed, workers, activations ?? 1].every(Number.isInteger) || games < 1 || workers < 1) {
    say('--games, --first-seed, --workers and --activations must be whole numbers.');
    return 1;
  }
  if (ttsOpen) say(`Tabletop Simulator is open, so the benchmark runs below normal priority on ${workers} of ${cores} cores.`);
  say(`Imperial Assault benchmark: Buddy's Imperial player against the scripted Rebels (${heroes.join(', ')}, ${activations ? `${activations} activation${activations === 1 ? '' : 's'} each` : 'activations as the rules give them'}), ` +
    `${games} games a mission on seeds ${firstSeed} to ${firstSeed + games - 1}, ${workers} workers.`);
  if (Object.keys(settings).length) say(`Imperial settings: ${JSON.stringify(settings)}`);
  if (Object.keys(rebelSettings).length) say(`Rebel settings: ${JSON.stringify(rebelSettings)}`);
  const started = Date.now();
  let played = 0;
  if (team) say(team === 'buddy' ? 'Teams: a scripted person and the Rebel Buddy, two heroes picked by seed.' : 'Teams: the same hero pairs, both scripted.');
  const cells = await runBench({ games, firstSeed, workers, missions, heroes, activations, settings, rebelSettings, check: argv.includes('--check'),
    team, decline: argv.includes('--decline'), stepCap,
    onGame: () => { played++; if (played % 25 === 0) say(`  ${played} games played`); } });
  const pct = x => (100 * x).toFixed(1) + '%';
  say('');
  for (const cell of cells) {
    const s = cell.summary = summary(cell.results, wilson);
    say(`${cell.mission}: the Empire won ${s.imperialWins} of ${s.games}, ${pct(s.imperialWinRate)} (95%: ${pct(s.interval95[0])} to ${pct(s.interval95[1])})` +
      (s.errors ? `; ${s.errors} games failed` : ''));
    say(`  endings: ${Object.entries(s.endings).map(([k, v]) => `${k} ${v}`).join(', ')}; Empire's choices: ${Object.entries(s.chosen).map(([k, v]) => `${k} ${v}`).join(', ') || 'none'}`);
    say(`  rounds: mean ${s.meanRounds.toFixed(2)} (${Object.entries(s.lengths).map(([k, v]) => `${k}: ${v}`).join(', ')}); terminals left ${s.meanObjectsLeft.toFixed(2)}, ` +
      `heroes wounded ${s.meanHeroesWounded.toFixed(2)}, Imperial figures defeated ${s.meanImperialDefeated.toFixed(2)}, threat spent ${s.meanThreatSpent.toFixed(1)}`);
    const rw = s.rebelWins;
    const [rl2, rh2] = wilson(rw, s.games);
    say(`  the Rebels won ${rw} of ${s.games}, ${pct(s.games ? rw / s.games : 0)} (95%: ${pct(rl2)} to ${pct(rh2)}); kills ${s.meanKills.toFixed(2)} and wounds ${s.meanWounds.toFixed(2)} a game; ${s.stalled} stalled, ${s.refused} answers refused`);
    if (s.objectives.length) {
      say('  Rebel objective steps (reached, mean first round):');
      for (const o of s.objectives) {
        say(`    ${o.id.padEnd(22)} ${String(o.reached).padStart(3)} of ${s.games}  ${o.meanRound === null ? 'never' : 'round ' + o.meanRound.toFixed(1) + ' (' + o.earliest + ' to ' + o.latest + ')'}`);
      }
    }
    const counters = Object.entries(s.counters).filter(([, v]) => v);
    if (counters.length) say(`  mission counters, mean at the end: ${counters.map(([k, v]) => `${k} ${v.toFixed(2)}`).join(', ')}`);
    say(`  time per choice: Empire ${s.msPerImperialChoice.toFixed(0)} ms (slowest ${s.slowestImperialChoiceMs.toFixed(0)} ms, ${s.imperialChoicesPerGame.toFixed(0)} a game), ` +
      `Rebels ${s.msPerRebelChoice.toFixed(0)} ms (slowest ${s.slowestRebelChoiceMs.toFixed(0)} ms), in Fengari`);
    if (team) {
      const done = cell.results.filter(r => !r.error);
      const sum = key => done.reduce((t, r) => t + (r[key] ?? 0), 0);
      const [rl, rh] = wilson(s.games - s.imperialWins, s.games);
      say(`  the Rebels won ${s.games - s.imperialWins} of ${s.games}, ${pct(1 - s.imperialWinRate)} (95%: ${pct(rl)} to ${pct(rh)}); ` +
        `per game ${(sum('proposals') / Math.max(1, s.games)).toFixed(2)} proposals, ${(sum('waits') / Math.max(1, s.games)).toFixed(2)} waits`);
    }
    const unsupported = {};
    for (const r of cell.results) for (const [k, v] of Object.entries(r.unsupported ?? {})) unsupported[k] = (unsupported[k] ?? 0) + v;
    const stalled = cell.results.filter(r => r.stalled).length;
    if (stalled || Object.keys(unsupported).length) {
      say(`  not played faithfully: ${stalled} stalled; effects the match doesn't carry out: ${Object.entries(unsupported).map(([k, v]) => `${k} ${v}`).join(', ') || 'none'}`);
    }
    for (const r of cell.results.filter(r => r.stalled && r.stall)) {
      say(`  STALL ${cell.mission} seed ${r.seed}: round ${r.stall.round}, ${r.stall.steps} choices; last: ${(r.stall.last ?? []).join(' | ')}`);
    }
    for (const r of cell.results.filter(r => r.error).slice(0, 3)) say(`  seed ${r.seed} failed: ${r.error}`);
  }
  const minutes = (Date.now() - started) / 60000;
  say(`${played} games in ${minutes.toFixed(1)} minutes.`);
  writeFileSync(out, JSON.stringify({ tool: 'test/bench/ia-bench.mjs', argv, startedAt: new Date(started).toISOString(), minutes, games, firstSeed, workers,
    heroes, activations, settings, rebelSettings, team, players, cells }, null, 1));
  say('Raw results: ' + out);
  return cells.some(cell => cell.summary.errors) ? 1 : 0;
}

if (process.argv.includes('--run') && import.meta.url === pathToFileURL(process.argv[1] ?? '').href) process.exitCode = await main(process.argv.slice(2));
