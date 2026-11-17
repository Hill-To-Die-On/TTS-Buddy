// The Flamme Rouge model benchmark harness (test/bench; never part of npm test). Plays whole races with no
// Tabletop Simulator: the real rules engine runs in Fengari, and the real Node players choose from the same
// validated view Buddy gets at the table. See fr-bench.mjs for the command line.
import { execFile } from 'node:child_process';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chooseFlammeRougeModel, choosePlanned, chooseRulesBased, validateView } from '../../src/flamme-rouge.js';
import { FlammeRougePlanner } from '../../src/fr-strategy.js';

const require = createRequire(import.meta.url);
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = fileURLToPath(new URL('../../', import.meta.url));

// One Lua state holding the JSON helpers, the real rules engine and the bench's view code.
export class LuaEngine {
  constructor() {
    this.L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(this.L);
    for (const file of ['tts/workshop/json.lua', 'tts/flamme-rouge/rules.lua', 'test/bench/fr-bench-engine.lua']) {
      if (lauxlib.luaL_dofile(this.L, to_luastring(join(root, file))) !== 0) throw Error(this.pop());
    }
  }

  pop() {
    const value = lua.lua_tojsstring(this.L, -1);
    lua.lua_pop(this.L, 1);
    return value;
  }

  call(name, ...args) {
    const L = this.L;
    lua.lua_getglobal(L, to_luastring('Bench'));
    lua.lua_getfield(L, -1, to_luastring(name));
    lua.lua_remove(L, -2);
    for (const arg of args) {
      if (arg === undefined || arg === null) lua.lua_pushnil(L);
      else if (Number.isInteger(arg)) lua.lua_pushinteger(L, arg);
      else lua.lua_pushstring(L, to_luastring(String(arg)));
    }
    if (lua.lua_pcall(L, args.length, 1, 0) !== 0) throw Error(this.pop());
    return this.pop();
  }

  newRace(seed, first = 'human', deckSeeds) { this.call('new', seed, first, deckSeeds ? JSON.stringify(deckSeeds) : null); }
  view(team) { return JSON.parse(this.call('view', team)); }
  act(team, actionId) { return this.call('act', team, actionId); }
  state() { return JSON.parse(this.call('state')); }
}

// Small seeded generator for the random player.
function mulberry32(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const emptyStats = () => ({ asked: 0, times: [], invalid: 0, timeouts: 0, fallbacks: 0, choices: 0, biggest: 0 });

export function randomPlayer(seed = 1) {
  const next = mulberry32(seed);
  return { name: 'random', stats: emptyStats(), async choose(view) {
    return view.legalActions[Math.floor(next() * view.legalActions.length)].id;
  } };
}

export function rulesPlayer() {
  return { name: 'rules', stats: emptyStats(), async choose(view) { return chooseRulesBased(view); } };
}

// The rules-based Buddy with other settings, for the tuner (fr-tune.mjs).
export function settingsPlayer(settings, name = 'settings') {
  return { name, stats: emptyStats(), async choose(view) { return chooseRulesBased(view, settings); } };
}

// The planned player (docs/strategy.md, section 1.4): the rules-based Buddy with these settings for placement and draws,
// its cards steered by its own planner (src/fr-strategy.js), which sees only this side's validated view.
// plannerSettings are the planner's own (FRStrategy.DEFAULTS). stats.roundMs holds the planning time of each round
// (both card choices together), race by race; stats.times each card choice's.
export function planPlayer(settings, plannerSettings = null, name = 'plan') {
  const stats = { ...emptyStats(), roundMs: [] };
  let planner = null;
  let race = 0;
  let last = null;
  return { name, stats, async choose(view) {
    if (!view.legalActions.some(action => action.type === 'commit')) return chooseRulesBased(view, { ...settings, plan: false });
    planner ??= new FlammeRougePlanner({ settings: plannerSettings });
    if (last !== null && view.round < last) race++;
    if (last !== view.round) stats.roundMs.push(0);
    last = view.round;
    const t0 = performance.now();
    const id = choosePlanned(view, settings, planner);
    const ms = performance.now() - t0;
    stats.times.push(ms);
    stats.roundMs[stats.roundMs.length - 1] += ms;
    return id;
  } };
}

// A reference point, not one of Buddy's players: always the biggest card; placement and draws as the rules-based Buddy.
export function biggestPlayer() {
  return { name: 'biggest', stats: emptyStats(), async choose(view) {
    const commits = view.legalActions.filter(action => action.type === 'commit');
    if (!commits.length) return chooseRulesBased(view);
    return commits.reduce((best, action) => action.card > best.card ? action : best).id;
  } };
}

const isTimeout = error => error?.name === 'TimeoutError' || error?.name === 'AbortError' || /timed? ?out/i.test(error?.message ?? '');

// The local-model Buddy exactly as at the table (chooseFlammeRougeModel with a provider's pick). A failed reply is
// asked again once, as a player's resume would; after that the first legal card is played and counted.
export function modelPlayer(pick, { name = 'model' } = {}) {
  const stats = emptyStats();
  const timedPick = async question => {
    stats.asked++;
    const t0 = performance.now();
    try {
      return await pick(question);
    } finally {
      stats.times.push(performance.now() - t0);
    }
  };
  // How often the model played the biggest card on offer, among choices it was actually asked about.
  const note = (view, id, askedBefore) => {
    if (stats.asked === askedBefore) return id;
    const commits = view.legalActions.filter(action => action.type === 'commit');
    const chosen = commits.find(action => action.id === id);
    stats.choices++;
    if (chosen && chosen.card === Math.max(...commits.map(action => action.card))) stats.biggest++;
    return id;
  };
  return { name, stats, async choose(view) {
    for (let attempt = 0; attempt < 2; attempt++) {
      const askedBefore = stats.asked;
      try {
        return note(view, await chooseFlammeRougeModel(view, timedPick), askedBefore);
      } catch (error) {
        if (isTimeout(error)) stats.timeouts++;
        else stats.invalid++;
      }
    }
    stats.fallbacks++;
    return view.legalActions[0].id;
  } };
}

// One race. players = {human, buddy}. Each team acts in turn on its own validated view until the race ends.
export async function playRace({ engine, seed, players, first = 'human' }) {
  engine.newRace(seed, first);
  for (let steps = 0; ; steps++) {
    if (steps > 2000) throw Error('race did not finish');
    if (engine.state().phase === 'finished') break;
    let acted = false;
    for (const team of ['human', 'buddy']) {
      for (;;) {
        const view = validateView(engine.view(team));
        if (!view.legalActions.length || view.phase === 'finished') break;
        const actionId = await players[team].choose(view);
        if (!view.legalActions.some(action => action.id === actionId)) throw Error(`${players[team].name} chose an action that was not offered`);
        const result = engine.act(team, actionId);
        if (result !== 'applied') throw Error(`the engine ${result} ${actionId}`);
        acted = true;
      }
    }
    if (!acted && engine.state().phase !== 'finished') throw Error('nobody could act');
  }
  return engine.state();
}

// Both races of a seed: the subject plays the first-placing side, then the other side, with the same shuffles.
export async function playPair({ engine, seed, subject, opponent }) {
  const results = [];
  for (const subjectTeam of ['human', 'buddy']) {
    const opponentTeam = subjectTeam === 'human' ? 'buddy' : 'human';
    const state = await playRace({ engine, seed, players: { [subjectTeam]: subject, [opponentTeam]: opponent } });
    const best = team => Math.max(state.positions[team + '-R'], state.positions[team + '-S']);
    results.push({
      seed, subjectTeam, winner: state.winner, subjectWon: state.winner === subjectTeam,
      margin: best(subjectTeam) - best(opponentTeam), rounds: state.round, finishOrder: state.finishOrder,
    });
  }
  return results;
}

// The paired verdict (docs/strategy.md, section 8): each seed is raced twice with the sides swapped and the same
// shuffles, so a seed won twice by one player was decided by play, not by the seat or the cards. Only those seeds count:
// the subject's share of them, with its 95% interval. Race-level wins are given too.
export function paired(results) {
  const bySeed = new Map();
  for (const r of results) bySeed.set(r.seed, (bySeed.get(r.seed) ?? 0) + (r.subjectWon ? 1 : 0));
  const races = new Map();
  for (const r of results) races.set(r.seed, (races.get(r.seed) ?? 0) + 1);
  let swept = 0, lost = 0, split = 0;
  for (const [seed, wins] of bySeed) {
    if (races.get(seed) !== 2) continue;
    if (wins === 2) swept++; else if (wins === 0) lost++; else split++;
  }
  const decisive = swept + lost;
  const wins = results.filter(r => r.subjectWon).length;
  const pairedInterval = wilson(swept, decisive);
  const raceInterval = wilson(wins, results.length);
  return {
    seeds: swept + lost + split, swept, lost, split, decisive, share: decisive ? swept / decisive : null, interval95: pairedInterval,
    races: results.length, wins, raceShare: results.length ? wins / results.length : null, raceInterval95: raceInterval,
    keep: decisive > 0 && swept > lost && pairedInterval[0] > 0.5,
  };
}

// Wilson score interval for a win rate.
export function wilson(wins, n, z = 1.96) {
  if (n === 0) return [0, 1];
  const p = wins / n;
  const centre = (p + z * z / (2 * n)) / (1 + z * z / n);
  const half = z * Math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n);
  return [Math.max(0, centre - half), Math.min(1, centre + half)];
}

const median = list => {
  if (!list.length) return null;
  const sorted = [...list].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
};
const mean = list => list.length ? list.reduce((a, b) => a + b, 0) / list.length : null;

export function summarise(results, stats = emptyStats()) {
  const wins = results.filter(r => r.subjectWon).length;
  const [low, high] = wilson(wins, results.length);
  return {
    races: results.length, wins, winRate: results.length ? wins / results.length : null, interval95: [low, high],
    meanMargin: mean(results.map(r => r.margin)), meanRounds: mean(results.map(r => r.rounds)),
    asked: stats.asked, medianMs: median(stats.times), slowestMs: stats.times.length ? Math.max(...stats.times) : null,
    invalid: stats.invalid, timeouts: stats.timeouts, fallbacks: stats.fallbacks,
    biggestShare: stats.choices ? stats.biggest / stats.choices : null,
  };
}

const tasklist = () => new Promise(resolve => {
  execFile('tasklist', ['/FI', 'IMAGENAME eq Tabletop Simulator.exe', '/NH'], { windowsHide: true }, (error, stdout) => resolve(error ? '' : stdout));
});

// A model run beside the game is what stalled it, so a model run refuses while it is open.
export async function checkTabletopSimulator(list = tasklist) {
  const output = await list();
  return /Tabletop Simulator\.exe/i.test(output)
    ? 'Tabletop Simulator is running. Close it before a model benchmark: a model run beside the game is what stalled it.'
    : null;
}
