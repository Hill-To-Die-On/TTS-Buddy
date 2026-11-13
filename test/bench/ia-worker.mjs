// One worker thread for the Imperial Assault benchmark (ia-bench.mjs): its own Fengari Lua state with the tactics,
// missions and players (ia-bench.lua), playing whole missions it is sent. node --test loads every file under test/, so
// outside a worker thread this does nothing.
import { isMainThread, parentPort, workerData } from 'node:worker_threads';

if (!isMainThread && parentPort) {
  const { createRequire } = await import('node:module');
  const { fileURLToPath } = await import('node:url');
  const require = createRequire(import.meta.url);
  const { lua, lauxlib, lualib, to_luastring } = require('fengari');
  const root = fileURLToPath(new URL('../../', import.meta.url)).replace(/\\/g, '/');
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const setList = (name, list) => {
    lua.lua_createtable(L, list.length, 0);
    list.forEach((item, i) => { lua.lua_pushstring(L, to_luastring(item)); lua.lua_rawseti(L, -2, i + 1); });
    lua.lua_setglobal(L, to_luastring(name));
  };
  lua.lua_pushstring(L, to_luastring(root));
  lua.lua_setglobal(L, to_luastring('IABENCH_ROOT'));
  setList('IABENCH_MAPS', workerData.maps);
  setList('IABENCH_MISSIONS', workerData.missions);
  const pop = () => { const v = lua.lua_tojsstring(L, -1); lua.lua_pop(L, 1); return v; };
  if (lauxlib.luaL_dofile(L, to_luastring(root + 'test/bench/ia-bench.lua')) !== 0) throw Error(pop());
  const call = (name, arg) => {
    lua.lua_getglobal(L, to_luastring('IABench'));
    lua.lua_getfield(L, -1, to_luastring(name));
    lua.lua_remove(L, -2);
    const n = arg === undefined ? 0 : 1;
    if (n) lua.lua_pushstring(L, to_luastring(arg));
    if (lua.lua_pcall(L, n, 1, 0) !== 0) throw Error(pop());
    return pop();
  };
  parentPort.on('message', ({ id, game, list, campaign, close }) => {
    if (close) return parentPort.close();
    try {
      const result = list ? JSON.parse(call('missions'))
        : campaign ? JSON.parse(call('campaign', JSON.stringify(campaign)))
        : JSON.parse(call('play', JSON.stringify(game)));
      parentPort.postMessage({ id, result });
    } catch (error) {
      parentPort.postMessage({ id, error: error.message });
    }
  });
}
