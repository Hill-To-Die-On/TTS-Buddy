import assert from 'node:assert/strict';
import { existsSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { GameMemory, describeMemory } from '../src/game-memory.js';
import { builtInPack, builtInPacks, knownPacks, learnedPacks, packFor, profileFingerprint } from '../src/game-packs.js';

// Signal Run and Flamme Rouge as built-in packs (docs/game-memory.md, first step 2): their existing files,
// described where they already are, each part reviewed.
const root = fileURLToPath(new URL('../', import.meta.url));

test('both games are built-in packs whose parts are reviewed and point at files that exist', () => {
  assert.deepEqual(Object.keys(builtInPacks), ['signal-run', 'flamme-rouge']);
  for (const [game, pack] of Object.entries(builtInPacks)) {
    assert.equal(pack.game, game);
    assert.deepEqual(pack.parts.map(part => part.kind), ['profile', 'rules', 'rules-tests', 'lessons']);
    for (const part of pack.parts) {
      assert.match(part.createdAt, /^2026-11-\d\d$/);
      assert.ok(part.basis.length > 10 && part.basis.length <= 300);
      assert.doesNotMatch(part.basis, /—/);
      assert.ok(part.paths.length > 0);
      for (const path of part.paths) assert.ok(existsSync(join(root, path)), `${game} ${part.id}: ${path}`);
    }
  }
  assert.equal(builtInPacks['flamme-rouge'].title, 'Flamme Rouge');
  assert.equal(builtInPacks['flamme-rouge'].workshopId, '1203556563');
  assert.equal(builtInPacks['signal-run'].workshopId, null);
});

test("Flamme Rouge's fingerprint is the GUIDs its profile relies on, and is stable", () => {
  const print = builtInPack('flamme-rouge').fingerprint;
  assert.equal(print.method, 'profile GUIDs');
  assert.ok(print.guids >= 20, `${print.guids} GUIDs`);
  assert.match(print.sha256, /^[0-9a-f]{16}$/);
  assert.deepEqual(profileFingerprint("a = '844a47', b = '46a058', c = '844a47'"), profileFingerprint("b = '46a058' a = '844a47'"));
  assert.equal(profileFingerprint("x = '844a47'").guids, 1);
  assert.equal(builtInPack('signal-run').fingerprint.method, 'table script');
  assert.equal(builtInPack('no-such-game'), null);
});

test('opening a built-in game puts every part in its index as built in and reviewed', t => {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-packs-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  assert.deepEqual(memory.parts.map(part => [part.title, part.source, part.trust]), [
    ['Table profile', 'built-in', 'reviewed'], ['Rules', 'built-in', 'reviewed'],
    ['Rules tests', 'built-in', 'reviewed'], ['Lessons', 'built-in', 'reviewed'],
  ]);
  assert.equal(memory.index.workshopId, '1203556563');
});

// Horrified is a learned pack: Buddy drafted its parts with its tools, so each is learned and drafted, kept in the
// repository with the code, and never deleted by a reset.
test('Horrified is a learned pack whose parts are drafted and point at files that exist', t => {
  const pack = learnedPacks.horrified;
  assert.equal(pack.title, 'Horrified');
  assert.equal(pack.workshopId, '3455832020');
  assert.deepEqual(pack.parts.map(part => [part.id, part.source, part.trust]), [
    ['profile', 'learned', 'drafted'], ['data', 'learned', 'drafted'], ['rules', 'learned', 'drafted'], ['rules-tests', 'learned', 'drafted'],
  ]);
  for (const part of pack.parts) for (const path of part.paths) assert.ok(existsSync(join(root, path)), path);
  assert.equal(packFor('horrified').title, 'Horrified');
  assert.equal(builtInPack('horrified'), null, 'it is not a built-in pack');
  assert.ok(packFor('horrified').fingerprint.guids > 10);
  assert.deepEqual(Object.keys(knownPacks), ['signal-run', 'flamme-rouge', 'horrified']);

  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-packs-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const memory = GameMemory.open({ home, pack: packFor('horrified') });
  assert.deepEqual(memory.parts.map(part => [part.title, part.source, part.trust]), [
    ['Table profile', 'learned', 'drafted'], ['Cards and board', 'learned', 'drafted'], ['Rules', 'learned', 'drafted'], ['Rules tests', 'learned', 'drafted'],
  ]);
  assert.deepEqual(memory.learnedParts(), [], 'the pack parts are not things a reset removes');
  memory.appendHistory({ game: 'horrified', type: 'finish' });
  assert.deepEqual(memory.reset(), []);
  assert.equal(GameMemory.open({ home, pack: packFor('horrified') }).parts.length, 5);
  assert.match(describeMemory(memory)[1], /^Table profile: learned, in the game pack, drafted\. /);
});
