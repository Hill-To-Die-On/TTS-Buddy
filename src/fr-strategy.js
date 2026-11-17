// The Flamme Rouge planner on the Node side (docs/strategy.md, sections 1.4 and 9; phase S9). One Fengari Lua state
// per seat, holding the rules engine, the shared strategy core and the Flamme Rouge adapter
// (tts/flamme-rouge/strategy.lua), with that seat's memory of what it has seen revealed. It plans from the validated
// view only (src/flamme-rouge.js, validateView), so it sees exactly what the seat may see.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
let fengari = null;
const load = () => (fengari ??= createRequire(import.meta.url)('fengari'));

// Null fields are left out, as the Lua JSON decoder would drop them anyway.
const withoutNulls = (key, value) => (value === null ? undefined : value);

export class FlammeRougePlanner {
  constructor({ settings = null } = {}) {
    const { lua, lauxlib, lualib, to_luastring } = load();
    this.f = { lua, to_luastring };
    this.settings = settings ? JSON.stringify(settings) : null;
    const L = (this.L = lauxlib.luaL_newstate());
    lualib.luaL_openlibs(L);
    const files = JSON.parse(readFileSync(join(root, 'tts/flamme-rouge/strategy-files.json'), 'utf8'));
    for (const file of files) {
      if (lauxlib.luaL_dofile(L, to_luastring(join(root, file))) !== 0) throw Error(this.pop());
    }
    if (lauxlib.luaL_dostring(L, to_luastring('FRPlannerMemory = FRStrategy.memory()')) !== 0) throw Error(this.pop());
  }

  pop() {
    const value = this.f.lua.lua_tojsstring(this.L, -1);
    this.f.lua.lua_pop(this.L, 1);
    return value;
  }

  // The plan for this round and, for the hand on offer, each card's chance, preview and steer term. ms is the time
  // this call took.
  advise(view) {
    const { lua, to_luastring } = this.f;
    const L = this.L;
    const started = performance.now();
    lua.lua_getglobal(L, to_luastring('FRStrategy'));
    lua.lua_getfield(L, -1, to_luastring('adviseJson'));
    lua.lua_remove(L, -2);
    lua.lua_getglobal(L, to_luastring('FRPlannerMemory'));
    lua.lua_pushstring(L, to_luastring(JSON.stringify(view, withoutNulls)));
    if (this.settings) lua.lua_pushstring(L, to_luastring(this.settings)); else lua.lua_pushnil(L);
    if (lua.lua_pcall(L, 3, 1, 0) !== 0) throw Error(this.pop());
    const advice = JSON.parse(this.pop());
    advice.ms = performance.now() - started;
    return advice;
  }
}
