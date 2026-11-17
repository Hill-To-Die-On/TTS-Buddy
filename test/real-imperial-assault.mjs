// The real Imperial Assault table agent (tts/imperial-assault/agent-files.json), run in Fengari on the fake table
// (test/fake-tts.lua and test/fake-imperial-assault.lua, read only). Node's tests talk to it exactly as Buddy talks to
// the game: TTSBuddy.handle with a JSON request, a JSON reply back.
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { imperialAssaultManifest, loadAgentSource } from '../src/agent.js';

const require = createRequire(import.meta.url);
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = fileURLToPath(new URL('../', import.meta.url));
let bundle = null;

function luaString(text) {
  return '"' + String(text).replace(/[\\"]/g, c => '\\' + c).replace(/\n/g, '\\n').replace(/\r/g, '\\r') + '"';
}

export class RealImperialAssault {
  static async create(options = {}) {
    bundle ??= await loadAgentSource({ root, manifest: imperialAssaultManifest });
    return new RealImperialAssault(options);
  }

  // players: who sits at the table in TTS (the host chooses the seats).
  // modSetup and unused: the mod's own campaign setup on the fake table (test/fake-imperial-assault.lua).
  constructor({ players = [{ color: 'Blue', host: true }], modSetup, unused } = {}) {
    this.L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(this.L);
    for (const file of ['test/fake-tts.lua', 'test/fake-imperial-assault.lua']) this.run(`dofile(${luaString(join(root, file).replaceAll('\\', '/'))})`);
    this.run(bundle);
    this.run(`W = FakeTTS.imperialAssault(IAProfile, Workshop.json.decode(${luaString(JSON.stringify({ players, ...(modSetup && { modSetup }), ...(unused === false && { unused }) }))}))
      W.installIA()
      TTSBuddy.imperialAssault = IAAgent.newState()`);
    this.calls = 0;
  }

  run(source) {
    if (lauxlib.luaL_dostring(this.L, to_luastring(source)) !== 0) {
      const message = lua.lua_tojsstring(this.L, -1);
      lua.lua_pop(this.L, 1);
      throw Error(message);
    }
  }

  eval(source) {
    this.run(source);
    const value = lua.lua_tojsstring(this.L, -1);
    lua.lua_pop(this.L, 1);
    return value;
  }

  handle(request) {
    const json = JSON.stringify({ ...request, callId: request.callId ?? `c${++this.calls}` });
    const reply = this.eval(`local r = TTSBuddy.handle(${luaString(json)}); W.frame(); return r`);
    return JSON.parse(reply);
  }

  public() { return this.handle({ op: 'public', protocol: 2 }); }
  view(seat) { return this.handle({ op: 'view', protocol: 2, seat }); }

  // The labels on Buddy's board, and a press of the first button whose label contains part, by colour.
  buttons() {
    return JSON.parse(this.eval(`local out = {} local b = W.byGuid[TTSBuddy.imperialAssault.board]
      for i,x in ipairs(b and b.buttonList or {}) do out[i] = {label=x.label, id=TTSBuddy.imperialAssault.buttons[i]} end
      return Workshop.json.encode(Workshop.json.array(out))`));
  }
  press(colour, part) {
    const n = this.buttons().findIndex(b => b.id && b.label.includes(part)) + 1;
    if (!n) throw Error(`no button with ${part}`);
    this.run(`TTSBuddyIA${n}(W.byGuid[TTSBuddy.imperialAssault.board], ${luaString(colour)}); W.frame()`);
  }
  // Puts the seat's figures where a test wants them (to reach an event quickly).
  place(figure, x, y) {
    this.run(`local f = TTSBuddy.imperialAssault.play.s.figures[${luaString(figure)}]; f.x, f.y = ${x}, ${y}
      IATable.sync(TTSBuddy.imperialAssault, Workshop.tts(), TTSBuddy.imperialAssault.play)`);
  }
  said() {
    return JSON.parse(this.eval('local out = {} for i,s in ipairs(W.said) do out[i] = s.text end return Workshop.json.encode(Workshop.json.array(out))'));
  }
}
