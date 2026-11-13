// Imperial Assault benchmark: whole missions through the real tactics rules (tts/imperial-assault/tactics/), the
// mission tracker and the offline games master (player/match.lua), with Buddy's rules-based Imperial player against
// the scripted Rebel player. Records the Empire's win rate, how games end, game lengths and the time each choice takes.
// Development tool, not part of npm test: without --run it does nothing.
//
//   node test/bench/ia-bench.mjs --run
//   node test/bench/ia-bench.mjs --run --games 200 --workers 12 --settings guard=6,blockDoor=10
//
// Every mission in tts/imperial-assault/missions/ with a grid in tts/imperial-assault/maps/ is played (Aftermath for
// now), each on the same seeds. Options: --games N per mission (100), --first-seed N (1), --workers N (4), --missions
// a,b (default: all with a grid), --heroes fenn,gaarkhan,diala, --activations N (each hero's activations a round; left
// out, as the rules give them: three heroes pass a second token round, two heroes should be given 2), --settings name=value,... for the Imperial player, --rebel-settings name=value,... for the
// Rebel player, --check (check the state after every choice; slower), --out PATH (raw results; default in the temp folder).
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
  };
}

const allHeroes = ['fenn', 'gaarkhan', 'diala', 'gideon', 'jyn', 'mak'];
// The two heroes of a team game on this seed: a fixed draw, the same for --team buddy and --team script.
export function pairFor(seed) {
  let x = (seed * 7919 + 104729) % 2147483647;
  const next = n => { for (let i = 0; i < 3; i++) x = (x * 48271) % 2147483647; return Math.floor((x / 2147483647) * n); };
  const pool = [...allHeroes];
  return [pool.splice(next(pool.length), 1)[0], pool.splice(next(pool.length), 1)[0]];
}

export async function runBench({ games = 100, firstSeed = 1, workers, missions, heroes, activations, settings = {}, rebelSettings = {}, check = false, team, decline = false, onGame } = {}) {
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
        let game = { mission, seed, heroes, activations, settings, rebelSettings, check };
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
    team, decline: argv.includes('--decline'),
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
    for (const r of cell.results.filter(r => r.error).slice(0, 3)) say(`  seed ${r.seed} failed: ${r.error}`);
  }
  const minutes = (Date.now() - started) / 60000;
  say(`${played} games in ${minutes.toFixed(1)} minutes.`);
  writeFileSync(out, JSON.stringify({ tool: 'test/bench/ia-bench.mjs', argv, startedAt: new Date(started).toISOString(), minutes, games, firstSeed, workers,
    heroes, activations, settings, rebelSettings, team, cells }, null, 1));
  say('Raw results: ' + out);
  return cells.some(cell => cell.summary.errors) ? 1 : 0;
}

if (process.argv.includes('--run') && import.meta.url === pathToFileURL(process.argv[1] ?? '').href) process.exitCode = await main(process.argv.slice(2));
