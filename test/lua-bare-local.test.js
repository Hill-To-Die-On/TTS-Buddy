import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';

// Tabletop Simulator's Lua (MoonSharp) does not reset a `local x` declared with no value inside a `for ... in`
// loop: it keeps the value the slot last held, even from another loop. Fengari behaves like standard Lua, so
// offline tests can't see it. Found live on 12 November 2026 (docs/imperial-assault.md). Every local in `tts/`
// is therefore given a value, `local x = nil`, which changes nothing in standard Lua.

const bare = /^\s*local\s+(?!function\b)[A-Za-z_]\w*(\s*,\s*[A-Za-z_]\w*)*\s*(--.*)?$/;

function luaFiles(dir) {
  return readdirSync(dir).flatMap(name => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return luaFiles(path);
    return name.endsWith('.lua') ? [path] : [];
  });
}

test('no Lua in tts/ declares a local without a value (MoonSharp keeps stale values in loops)', () => {
  const found = luaFiles('tts').flatMap(file =>
    readFileSync(file, 'utf8').split(/\r?\n/).flatMap((line, i) => (bare.test(line) ? [`${file}:${i + 1}: ${line.trim()}`] : [])));
  assert.deepEqual(found, [], 'give each of these a value, e.g. local x = nil');
});
