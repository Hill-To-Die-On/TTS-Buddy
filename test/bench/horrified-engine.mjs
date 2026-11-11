// Horrified with no Tabletop Simulator: the real rules logic and data in Fengari, with the bench engine's version 2
// views (horrified-engine.lua). Used by the Horrified benchmark (hr-bench.mjs) and the fake version 2 agent.
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = fileURLToPath(new URL('../../', import.meta.url));
const files = ['tts/workshop/json.lua', 'tts/horrified/data.lua', 'tts/horrified/rules.lua', 'test/bench/horrified-engine.lua'];

export const heroSeats = {
  Yellow: 'archaeologist', Blue: 'scientist', Orange: 'inspector', Pink: 'courier', Green: 'explorer', Red: 'mayor', Purple: 'professor',
};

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

  // seats: [{colour, controller}] in turn order; each colour plays its own Hero.
  // Any other option (at, boardItems, heroItems, items, startItems, monsterDeck, perkDeck, shuffle) sets up a position.
  newGame({ seed, seats, monsters, blockFromTerror, started = true, ...position }) {
    const config = {
      seed, monsters, blockFromTerror, started, ...position,
      seats: seats.map(seat => ({ colour: seat.colour, hero: heroSeats[seat.colour], controller: seat.controller ?? 'buddy' })),
    };
    this.call('new', JSON.stringify(config));
  }

  public() { return JSON.parse(this.call('public')); }
  view(colour) { return JSON.parse(this.call('view', colour)); }
  act(colour, actionId, consent, asPerson = false) { return this.call('act', colour, actionId, consent, asPerson); }
  setController(colour, controller) { return this.call('setController', colour, controller); }
  touch() { return this.call('touch'); }
  personAct(colour, n) { return this.call('personAct', colour, n); }
  ask(from, to, actionId) { return this.call('ask', from, to, actionId); }
  answer(to, answer) { return this.call('answer', to, answer); }
  withdraw(from) { return this.call('withdraw', from); }
  control(command, colour) { return this.call('control', command, colour); }
  state() { return JSON.parse(this.call('state')); }
}
