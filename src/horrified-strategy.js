// Horrified's team plan on the Node side (docs/strategy.md, phase S10): the strategy adapter in tts/horrified/strategy.lua
// on the shared core (tts/strategy/core.lua), run in a Fengari Lua state of its own, so the table's frame never pays for
// planning. Everything in Horrified is public and every seat is a teammate, so one plan covers every Hero; it is built
// from the validated seat view only (src/horrified.js), never from anything a seat may not see.
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const root = fileURLToPath(new URL('../', import.meta.url));
const files = ['tts/workshop/json.lua', 'tts/horrified/data.lua', 'tts/strategy/core.lua', 'tts/strategy/explain.lua', 'tts/horrified/strategy.lua'];

// One Lua state per process, loaded on first use.
let lua = null;
function state() {
  if (lua) return lua;
  const { lua: L, lauxlib, lualib, to_luastring } = require('fengari');
  const S = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(S);
  const pop = () => { const value = L.lua_tojsstring(S, -1); L.lua_pop(S, 1); return value; };
  for (const file of files) {
    if (lauxlib.luaL_dofile(S, to_luastring(join(root, file))) !== 0) throw Error(pop());
  }
  lua = {
    request(text) {
      L.lua_getglobal(S, to_luastring('HorrifiedStrategy'));
      L.lua_getfield(S, -1, to_luastring('request'));
      L.lua_remove(S, -2);
      L.lua_pushstring(S, to_luastring(text));
      if (L.lua_pcall(S, 1, 1, 0) !== 0) throw Error(pop());
      return JSON.parse(pop());
    },
  };
  return lua;
}

// The plan's digest of a validated seat view: public facts only, Items by colour and strength.
export function horrifiedDigest(view) {
  const s = view.state;
  const itemOf = id => {
    const entry = s.items[String(id)];
    return entry ? { colour: entry.colour, strength: entry.strength ?? null, place: entry.place } : null;
  };
  const items = ids => (ids ?? []).map(itemOf).filter(Boolean);
  const person = Object.fromEntries(view.seats.map(seat => [seat.colour, seat.controller === 'person']));
  return {
    round: view.round, terror: s.terror, terrorMax: s.terrorMax, cardsLeft: s.monsterCardsLeft, discard: [...(s.monsterDiscard ?? [])],
    frenzy: s.frenzy, turn: view.turn?.seat ?? null,
    heroes: s.heroes.map(hero => ({ seat: hero.seat, hero: hero.hero, space: hero.space, items: items(hero.items), cure: hero.cure, person: person[hero.seat] === true })),
    monsters: s.monsters.map(monster => ({ name: monster.name, space: monster.space, defeated: monster.defeated })),
    villagers: s.villagers.map(villager => ({ name: villager.name, space: villager.space })),
    itemsAt: Object.fromEntries(Object.entries(s.itemsAt).filter(([, ids]) => ids.length).map(([space, ids]) => [space, items(ids)])),
    coffins: [...s.coffins], tablet: s.tablet, boat: s.boat, boatLength: s.boatLength,
    cureSpots: s.cureSpots.map(id => id === null ? false : (itemOf(id)?.strength ?? true)),
    evidence: Object.fromEntries(Object.keys(s.evidence).map(place => [place, true])), humanity: s.humanity,
  };
}

// Keeps the team plan between turns for one match at a time (a new match starts a new plan).
export class HorrifiedTeamPlanner {
  constructor({ settings = {}, core = {} } = {}) {
    this.settings = settings;
    this.core = core;
    this.match = null;
  }

  // The team plan for the view: {plan, intents: {seat: {task, target, monster, colours, because}}, threat, line, ms, why}.
  // stated: {seat: {monster}} for a person's stated intent ({monster: null} frees it).
  plan(view, { stated } = {}) {
    // A new match, or the same id with other seats (the benchmark reuses ids across seat counts), starts afresh.
    const match = `${view.matchId}|${view.state.heroes.map(hero => hero.seat).join(',')}`;
    const reset = this.match !== match;
    this.match = match;
    const stateIn = stated ? Object.fromEntries(Object.entries(stated).map(([seat, entry]) => [seat, { monster: entry?.monster ?? null }])) : undefined;
    return state().request(JSON.stringify({ match, reset, settings: this.settings, core: this.core, digest: horrifiedDigest(view), stated: stateIn }));
  }
}

// Words a person might use to claim a Monster at the table: "I'll take the Mummy", "leave the Wolf Man to me". Only a
// clear claim counts; anything else is left to the table chat's own questions.
const monsterWords = [
  ['dracula', /\bdracula\b/i], ['mummy', /\bmummy\b/i], ['frankenstein', /\b(frankenstein|bride)\b/i], ['creature', /\bcreature\b/i],
  ['wolfman', /\bwolf ?man\b/i], ['invisibleman', /\binvisible man\b/i],
];
export function horrifiedIntentFrom(text) {
  if (typeof text !== 'string') return null;
  const claim = /\b(i'?ll take|i will take|i take|i'?m on|leave .+ to me|i'?ll do|i'?ll handle|mine)\b/i;
  if (!claim.test(text)) return null;
  const found = monsterWords.filter(([, words]) => words.test(text));
  return found.length === 1 ? { monster: found[0][0] } : null;
}

// The Terror the next Monster Phase is expected to add with people where they stand, from the plan's strike table (the
// same sum as the Lua adapter's HorrifiedStrategy.threat). state is a validated view's state, or one with people moved.
const pathsCache = new Map();
function distancesFrom(map, from, water) {
  const key = `${water ? 'w' : 'l'}:${from}`;
  if (pathsCache.has(key)) return pathsCache.get(key);
  const next = {};
  for (const space of Object.keys(map.spaces)) next[space] = [];
  const link = ([a, b]) => {
    if (!water && (map.spaces[a] === 'water' || map.spaces[b] === 'water')) return;
    next[a]?.push(b);
    next[b]?.push(a);
  };
  map.paths.forEach(link);
  if (water) map.waterPaths.forEach(link);
  const dist = { [from]: 0 };
  const queue = [from];
  while (queue.length) {
    const at = queue.shift();
    for (const n of next[at] ?? []) if (dist[n] === undefined) { dist[n] = dist[at] + 1; queue.push(n); }
  }
  pathsCache.set(key, dist);
  return dist;
}
function binomialAbove(dice, k, q) {
  let total = 0;
  for (let h = k + 1; h <= dice; h++) {
    let c = 1;
    for (let j = 1; j <= h; j++) c = c * (dice - h + j) / j;
    total += c * q ** h * (1 - q) ** (dice - h);
  }
  return total;
}
export function strikeTerror(map, name, space, people, move, dice) {
  if (!space) return 0;
  const dist = distancesFrom(map, space, name === 'creature');
  let best = Infinity;
  for (const p of people) { const d = dist[p.space]; if (d !== undefined && d < best) best = d; }
  if (best === Infinity || best > move) return 0;
  const heroes = people.filter(p => p.hero && dist[p.space] === best);
  if (heroes.length) {
    const most = Math.max(...heroes.map(h => h.items));
    return binomialAbove(dice, most, name === 'wolfman' ? 4 / 6 : 0.5);
  }
  return 1 - 0.5 ** dice;
}
export function horrifiedPeople(state) {
  return [
    ...state.heroes.filter(hero => hero.space).map(hero => ({ hero: hero.seat, space: hero.space, items: hero.items.length })),
    ...state.villagers.map(villager => ({ villager: villager.name, space: villager.space })),
  ];
}
export function expectedHorrifiedTerror(state, strikes, people = horrifiedPeople(state)) {
  let total = 0;
  for (const [name, entries] of Object.entries(strikes ?? {})) {
    const monster = state.monsters.find(entry => entry.name === name && !entry.defeated);
    if (!monster?.space) continue;
    for (const entry of Array.isArray(entries) ? entries : []) total += entry.p * strikeTerror(state.map, name, monster.space, people, entry.move, entry.dice);
  }
  return total;
}
