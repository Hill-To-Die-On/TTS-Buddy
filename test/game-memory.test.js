import assert from 'node:assert/strict';
import { existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { GameMemory, countOldHistory, describeMemory, gameFolder, memoryHome, memorySchema } from '../src/game-memory.js';

// Each game's memory folder and index (docs/game-memory.md, first steps 1 and 3).
function tempHome(t) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-memory-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}

const pack = {
  game: 'test-game', title: 'Test Game', workshopId: '42', fingerprint: { method: 'profile GUIDs', guids: 2, sha256: 'abc' },
  parts: [
    { id: 'profile', kind: 'profile', title: 'Table profile', paths: ['tts/table.lua'], createdAt: '2026-11-09', basis: 'Written by hand.' },
    { id: 'rules', kind: 'rules', title: 'Rules', paths: ['tts/rules.lua'], createdAt: '2026-11-09', basis: 'Written by hand and tested.' },
  ],
};
const at = iso => () => new Date(iso);
const readIndex = home => JSON.parse(readFileSync(join(home, 'games', 'test-game', 'index.json'), 'utf8'));

test('the memory lives in local app data, with TTS_BUDDY_HOME to move it and the same fallback as the brain file', () => {
  assert.equal(memoryHome({ platform: 'win32', env: { LOCALAPPDATA: 'C:\\Users\\p\\AppData\\Local' } }), 'C:\\Users\\p\\AppData\\Local\\TTS Buddy');
  assert.equal(memoryHome({ platform: 'win32', env: { USERPROFILE: 'C:\\Users\\p' } }), 'C:\\Users\\p\\AppData\\Local\\TTS Buddy');
  assert.equal(memoryHome({ platform: 'linux', env: { XDG_STATE_HOME: '/s' } }), '/s/tts-buddy');
  assert.equal(memoryHome({ platform: 'linux', env: { HOME: '/home/p' } }), '/home/p/.local/state/tts-buddy');
  assert.equal(memoryHome({ platform: 'win32', env: { TTS_BUDDY_HOME: 'D:\\Buddy', LOCALAPPDATA: 'C:\\x' } }), 'D:\\Buddy');
  assert.equal(gameFolder('/h', 'flamme-rouge'), join('/h', 'games', 'flamme-rouge'));
  for (const bad of ['..', '../x', 'a/b', 'A', '', 'x'.repeat(70), 'a\\b']) assert.throws(() => gameFolder('/h', bad), /game/i);
});

test('a fresh start creates the folder and index, and a second start reads them back unchanged', t => {
  const home = tempHome(t);
  const lines = [];
  const first = GameMemory.open({ home, pack, report: line => lines.push(line), now: at('2026-11-11T10:00:00.000Z') });
  assert.ok(first);
  assert.deepEqual(lines, []);
  const index = readIndex(home);
  assert.equal(index.schema, memorySchema);
  assert.equal(index.game, 'test-game');
  assert.equal(index.title, 'Test Game');
  assert.equal(index.workshopId, '42');
  assert.deepEqual(index.fingerprint, pack.fingerprint);
  assert.equal(index.createdAt, '2026-11-11T10:00:00.000Z');
  assert.deepEqual(index.parts.map(part => [part.id, part.source, part.trust, part.createdAt]),
    [['profile', 'built-in', 'reviewed', '2026-11-09'], ['rules', 'built-in', 'reviewed', '2026-11-09']]);
  assert.equal(index.parts[0].basis, 'Written by hand.');

  const before = readFileSync(join(home, 'games', 'test-game', 'index.json'), 'utf8');
  const second = GameMemory.open({ home, pack, report: line => lines.push(line), now: at('2026-11-12T10:00:00.000Z') });
  assert.equal(second.index.createdAt, '2026-11-11T10:00:00.000Z', 'read back, not made again');
  assert.equal(readFileSync(join(home, 'games', 'test-game', 'index.json'), 'utf8'), before, 'nothing to change, so nothing written');
  assert.deepEqual(lines, []);
});

test('a learned part is written atomically with its trust and basis, and read back on the next start', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack, now: at('2026-11-11T10:00:00.000Z') });
  memory.save({ id: 'settings', kind: 'settings', title: 'Tuned settings', trust: 'tested', basis: 'Won 260 of 400 simulated races.', data: { x: 1 } });
  const folder = join(home, 'games', 'test-game');
  assert.deepEqual(readdirSync(folder).sort(), ['index.json', 'settings.json'], 'no temporary files left behind');
  const again = GameMemory.open({ home, pack });
  const part = again.part('settings');
  assert.deepEqual({ ...part }, {
    id: 'settings', kind: 'settings', title: 'Tuned settings', source: 'learned', trust: 'tested',
    createdAt: '2026-11-11T10:00:00.000Z', basis: 'Won 260 of 400 simulated races.', file: 'settings.json',
  });
  assert.deepEqual(again.read('settings'), { x: 1 });
  assert.throws(() => again.save({ id: 'x', kind: 'settings', title: 'X', trust: 'certain', basis: '', data: {} }), /trust/);
  assert.throws(() => again.save({ id: '../x', kind: 'settings', title: 'X', trust: 'tested', basis: '', data: {} }), /part/);
});

test('a built-in pack always wins over what an old index says about its parts', t => {
  const home = tempHome(t);
  GameMemory.open({ home, pack });
  const changed = { ...pack, title: 'Test Game II', parts: [{ ...pack.parts[0], basis: 'Measured again.' }] };
  const memory = GameMemory.open({ home, pack: changed });
  assert.equal(memory.index.title, 'Test Game II');
  assert.deepEqual(memory.parts.map(part => part.id), ['profile']);
  assert.equal(readIndex(home).parts[0].basis, 'Measured again.');
});

test('a corrupt index is moved aside and reported, never overwritten or allowed to stop Buddy', t => {
  for (const broken of ['{not json', JSON.stringify({ schema: 1, game: 'other-game', parts: [] }), JSON.stringify({ schema: 1, game: 'test-game', title: 'T', parts: [{ id: 'x', source: 'stolen' }] }), '[]']) {
    const home = tempHome(t);
    const folder = join(home, 'games', 'test-game');
    GameMemory.open({ home, pack });
    writeFileSync(join(folder, 'index.json'), broken);
    const lines = [];
    const memory = GameMemory.open({ home, pack, report: line => lines.push(line), now: at('2026-11-11T10:00:00.000Z') });
    assert.ok(memory, 'Buddy carries on with a new index');
    const aside = readdirSync(folder).filter(name => name !== 'index.json');
    assert.deepEqual(aside, ['index.corrupt-2026-11-11T10-00-00-000Z.json']);
    assert.equal(readFileSync(join(folder, aside[0]), 'utf8'), broken, 'the old index is kept exactly as it was');
    assert.equal(readIndex(home).game, 'test-game');
    assert.deepEqual(lines, [`Buddy could not read its memory index for Test Game, so it moved it to index.corrupt-2026-11-11T10-00-00-000Z.json in ${folder} and started a new one. Nothing was deleted.`]);
  }
});

test('an index from a newer version of Buddy is moved aside and reported, not overwritten', t => {
  const home = tempHome(t);
  const folder = join(home, 'games', 'test-game');
  GameMemory.open({ home, pack });
  const newer = JSON.stringify({ schema: memorySchema + 1, game: 'test-game', parts: [{ anything: 'new' }] });
  writeFileSync(join(folder, 'index.json'), newer);
  const lines = [];
  GameMemory.open({ home, pack, report: line => lines.push(line), now: at('2026-11-11T10:00:00.000Z') });
  assert.equal(readFileSync(join(folder, 'index.newer-2026-11-11T10-00-00-000Z.json'), 'utf8'), newer);
  assert.deepEqual(lines, [`Buddy's memory index for Test Game was written by a newer version of Buddy, so it moved it to index.newer-2026-11-11T10-00-00-000Z.json in ${folder} and started a new one. Nothing was deleted.`]);
});

test('a memory folder that cannot be made is reported and Buddy carries on without it', t => {
  const home = tempHome(t);
  writeFileSync(join(home, 'games'), 'a file where the folder should be');
  const lines = [];
  assert.equal(GameMemory.open({ home, pack, report: line => lines.push(line) }), null);
  assert.equal(lines.length, 1);
  assert.match(lines[0], /^Buddy could not open its memory folder for Test Game \(.+\), so it will not remember this game this time\.$/);
});

test('history goes to the game folder and is listed once as a part', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack, now: at('2026-11-11T10:00:00.000Z') });
  memory.appendHistory({ type: 'round', round: 1 });
  memory.appendHistory({ type: 'finish' });
  const folder = join(home, 'games', 'test-game');
  assert.deepEqual(readFileSync(join(folder, 'history.jsonl'), 'utf8').trim().split('\n').map(line => JSON.parse(line).type), ['round', 'finish']);
  const history = GameMemory.open({ home, pack }).part('history');
  assert.deepEqual([history.source, history.trust, history.kind, history.file], ['learned', 'played', 'records', 'history.jsonl']);
  assert.equal(GameMemory.open({ home, pack }).historyCount(), 2);
});

test('the old shared history file is still read for each game but never written', t => {
  const home = tempHome(t);
  const old = join(home, 'tts-buddy-history.jsonl');
  writeFileSync(old, [
    { matchId: 'm', revision: 1, scores: { human: 0, buddy: 1 } },
    { game: 'flamme-rouge', type: 'round' }, { game: 'flamme-rouge', type: 'finish' }, 'not json',
  ].map(entry => typeof entry === 'string' ? entry : JSON.stringify(entry)).join('\n') + '\n');
  assert.equal(countOldHistory(old, 'signal-run'), 1);
  assert.equal(countOldHistory(old, 'flamme-rouge'), 2);
  assert.equal(countOldHistory(join(home, 'missing.jsonl'), 'flamme-rouge'), 0);
});

test('resetting learnings removes only learned parts and keeps the history and the built-in pack', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack });
  memory.save({ id: 'settings', kind: 'settings', title: 'Tuned settings', trust: 'tested', basis: 'b', data: {} });
  memory.save({ id: 'players', kind: 'players', title: 'Tested players', trust: 'tested', basis: 'b', data: {} });
  memory.appendHistory({ type: 'finish' });
  assert.deepEqual(memory.learnedParts().map(part => part.id), ['settings', 'players']);
  assert.deepEqual(memory.reset().map(part => part.title), ['Tuned settings', 'Tested players']);
  const folder = join(home, 'games', 'test-game');
  assert.deepEqual(readdirSync(folder).sort(), ['history.jsonl', 'index.json']);
  assert.deepEqual(GameMemory.open({ home, pack }).parts.map(part => part.id), ['profile', 'rules', 'history']);
  assert.ok(existsSync(new URL('../tts/table.lua', import.meta.url)), 'built-in pack files are never touched');
});

test('forgetting a game deletes its folder only, and the next start begins again from the built-in pack', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack });
  memory.appendHistory({ type: 'finish' });
  GameMemory.open({ home, pack: { ...pack, game: 'other-game' } });
  assert.equal(GameMemory.forget({ home, game: 'test-game' }), true);
  assert.equal(existsSync(join(home, 'games', 'test-game')), false);
  assert.equal(existsSync(join(home, 'games', 'other-game', 'index.json')), true, 'other games are left alone');
  assert.equal(GameMemory.forget({ home, game: 'test-game' }), false);
  assert.deepEqual(GameMemory.open({ home, pack }).parts.map(part => part.id), ['profile', 'rules']);
  assert.throws(() => GameMemory.forget({ home, game: '..' }), /game/i);
});

test('the memory command says what Buddy knows and how far each part is trusted', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack, now: at('2026-11-11T10:00:00.000Z') });
  memory.save({ id: 'settings', kind: 'settings', title: 'Tuned settings', trust: 'tested', basis: 'Won 260 of 400 simulated races.', data: {} });
  memory.appendHistory({ type: 'finish' });
  const lines = describeMemory(memory, { oldHistory: 3 });
  assert.deepEqual(lines, [
    `What Buddy knows about Test Game, kept in ${join(home, 'games', 'test-game')}:`,
    'Table profile: built in, reviewed. Written by hand.',
    'Rules: built in, reviewed. Written by hand and tested.',
    'Tuned settings: learned on this PC on 11 November 2026, tested. Won 260 of 400 simulated races.',
    'History: learned on this PC on 11 November 2026, played. 1 record in this folder, plus 3 in the old tts-buddy-history.jsonl.',
    'Trust goes from drafted to tested, played and reviewed.',
    'To clear what Buddy learned, start it with --reset-learnings test-game.',
    'To delete this folder, start it with --forget-game test-game.',
  ]);
  assert.ok(lines.every(line => !/\u2014/.test(line)));
  assert.deepEqual(describeMemory(null, { title: 'Test Game' }), ['Buddy has no memory of Test Game open this time.']);
});
