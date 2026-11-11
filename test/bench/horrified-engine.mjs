// Horrified with no Tabletop Simulator: the real rules logic and the real table agent's legal actions in Fengari,
// with views in the agent's shape (horrified-engine.lua). Used by the Horrified benchmark (hr-bench.mjs) and the
// Horrified player's tests. Node's version 2 loop is tested against the real agent itself (test/real-horrified.mjs).
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = fileURLToPath(new URL('../../', import.meta.url));
const files = ['tts/workshop/json.lua', 'tts/horrified/data.lua', 'tts/horrified/rules.lua', 'tts/horrified/actions.lua', 'test/bench/horrified-engine.lua'];

// Each seat colour plays its own Hero, as on the mod's table; seatOrder is the agent's turn order.
export const heroSeats = {
  Red: 'mayor', Yellow: 'archaeologist', Green: 'explorer', Blue: 'scientist', Purple: 'professor', Pink: 'courier', Orange: 'inspector',
};
export const seatOrder = ['Red', 'Yellow', 'Green', 'Blue', 'Purple', 'Pink', 'Orange'];

export class HorrifiedEngine {
  constructor() {
    this.L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(this.L);
    for (const file of files) {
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
    lua.lua_getglobal(L, to_luastring('HorrifiedBench'));
    lua.lua_getfield(L, -1, to_luastring(name));
    lua.lua_remove(L, -2);
    for (const arg of args) {
      if (arg === undefined || arg === null) lua.lua_pushnil(L);
      else if (typeof arg === 'boolean') lua.lua_pushboolean(L, arg);
      else if (Number.isInteger(arg)) lua.lua_pushinteger(L, arg);
      else lua.lua_pushstring(L, to_luastring(String(arg)));
    }
    if (lua.lua_pcall(L, args.length, 1, 0) !== 0) throw Error(this.pop());
    return this.pop();
  }

  // seats: [{colour, controller}] in turn order. Any other option (at, boardItems, heroItems, items, startItems,
  // monsterDeck, perkDeck, shuffle) sets up a position.
  newGame({ seed, seats, monsters, blockFromTerror, started = true, ...position }) {
    const config = {
      seed, monsters, blockFromTerror, started, ...position,
      seats: seats.map(seat => ({ colour: seat.colour, hero: heroSeats[seat.colour], controller: seat.controller ?? 'buddy' })),
    };
    this.call('new', JSON.stringify(config));
  }

  public() { return JSON.parse(this.call('public')); }
  view(colour) { return JSON.parse(this.call('view', colour)); }
  act(colour, actionId, asPerson = false) { return this.call('act', colour, actionId, asPerson); }
  personAct(colour, n) { return this.call('personAct', colour, n); }
  control(command, colour) { return this.call('control', command, colour); }
  touch() { return this.call('touch'); }
  state() { return JSON.parse(this.call('state')); }
  trace() { return JSON.parse(this.call('trace')); }
  // The bench's look-ahead player (Lua, benchmark only): the action it would take for a seat now.
  lookahead(colour, weights) { return this.call('lookahead', colour, weights ? JSON.stringify(weights) : null); }
}
