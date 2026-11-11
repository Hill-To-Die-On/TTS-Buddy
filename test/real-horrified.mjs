// The real Horrified table agent (tts/horrified/agent-files.json), run in Fengari on the Lua session's fake table
// (test/fake-tts.lua and test/fake-horrified.lua, read only). Node's version 2 tests and the Horrified benchmark talk
// to it exactly as Buddy talks to the game: TTSBuddy.handle with a JSON request, a JSON reply back. The fake table's
// clock is moved on after each request until the agent's queued piece moves have played out.
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { loadAgentSource } from '../src/agent.js';

const require = createRequire(import.meta.url);
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = fileURLToPath(new URL('../', import.meta.url));
const bundles = new Map();
let bundle = null;

export class RealHorrified {
  // agentRoot: a folder holding another tts/ tree, to try a table agent from another branch on the same fake table.
  static async create({ agentRoot = root, ...options } = {}) {
    if (!bundles.has(agentRoot)) bundles.set(agentRoot, await loadAgentSource({ root: agentRoot, manifest: 'tts/horrified/agent-files.json' }));
    bundle = bundles.get(agentRoot);
    return new RealHorrified(options);
  }

  // players: who is at the table in TTS (the host chooses the seats). bagOrder, monsterOrder, perkOrder: the
  // physical orders on the fake table.
  constructor({ players = [{ color: 'Blue', host: true }], bagOrder, monsterOrder, perkOrder } = {}) {
    this.L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(this.L);
    for (const file of ['test/fake-tts.lua', 'test/fake-horrified.lua']) this.run(`dofile(${JSON.stringify(join(root, file).replaceAll('\\', '/'))})`);
    this.run(bundle);
    this.run(`FakeOptions = Workshop.json.decode(${luaString(JSON.stringify({ players, bagOrder, monsterOrder, perkOrder }))})
      W = FakeTTS.horrified(HorrifiedProfile, HorrifiedData, FakeOptions)
      W.install()
      TTSBuddy.horrified = HorrifiedAgent.newState(HorrifiedProfile)`);
    this.requests = [];
    this.calls = 0;
  }

  run(source) {
    if (lauxlib.luaL_dostring(this.L, to_luastring(source)) !== 0) {
      const message = lua.lua_tojsstring(this.L, -1);
      lua.lua_pop(this.L, 1);
      throw Error(message);
    }
  }

  // Runs Lua and returns the string it returns.
  eval(source) {
    if (lauxlib.luaL_dostring(this.L, to_luastring(source)) !== 0) {
      const message = lua.lua_tojsstring(this.L, -1);
      lua.lua_pop(this.L, 1);
      throw Error(message);
    }
    const value = lua.lua_tojsstring(this.L, -1);
    lua.lua_pop(this.L, 1);
    return value;
  }

  // Lets queued piece moves play out on the fake table's clock.
  settle() {
    this.run(`W.frame()
      for _=1,400 do if #TTSBuddy.horrified.queue==0 then break end W.advance(2); TTSBuddy.tick(); W.frame() end`);
  }

  handle(request) {
    this.requests.push(request);
    const json = JSON.stringify({ ...request, callId: request.callId ?? `c${++this.calls}` });
    const reply = this.eval(`return TTSBuddy.handle(${luaString(json)})`);
    this.settle();
    return JSON.parse(reply);
  }

  public() { return this.handle({ op: 'public', protocol: 2 }); }
  view(seat) { return this.handle({ op: 'view', protocol: 2, seat }); }

  // A person clicks one of the buttons on their seat's panel ("Red|a:3" is their third legal action, "Red|done").
  click(colour, id) {
    this.run(`TTSBuddyClick({color=${luaString(colour)}}, nil, ${luaString(id)}); W.frame()`);
    this.settle();
  }

  // What the table said, newest last.
  said() {
    return JSON.parse(this.eval('local out = {} for i,s in ipairs(W.said) do out[i] = s.text end return Workshop.json.encode(Workshop.json.array(out))'));
  }
}

function luaString(text) {
  return '"' + String(text).replace(/[\\"]/g, c => '\\' + c).replace(/\n/g, '\\n').replace(/\r/g, '\\r') + '"';
}
