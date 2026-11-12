import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';

// Tabletop Simulator's Lua (MoonSharp) does not reset a `local` declared without a value on each pass of a
// `for ... in` loop: it keeps whatever was last in that slot, even a table from another loop (found on the live table,
// 12 November 2026, where it broke Buddy's Imperial player). Fengari, which runs our Lua tests, behaves like standard
// Lua, so only this check catches it. Every local in these files gets an explicit value, nil if nothing else.
const bare = /^\s*local\s+[A-Za-z_][A-Za-z0-9_]*(\s*,\s*[A-Za-z_][A-Za-z0-9_]*)*\s*(--.*)?$/;
const folders = ['tts/imperial-assault/agent'];

test('every local in the Imperial Assault table agent starts with a value (MoonSharp keeps stale ones in loops)', () => {
  const found = [];
  for (const folder of folders) {
    for (const name of readdirSync(folder).filter(file => file.endsWith('.lua'))) {
      readFileSync(join(folder, name), 'utf8').split(/\r?\n/).forEach((line, i) => {
        if (bare.test(line) && !/local\s+function\b/.test(line)) found.push(`${folder}/${name}:${i + 1}: ${line.trim()}`);
      });
    }
  }
  assert.deepEqual(found, [], `write local x = nil:\n${found.join('\n')}`);
});
