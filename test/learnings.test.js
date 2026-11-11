import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { defaultFlammeRougeSettings } from '../src/flamme-rouge.js';
import { GameMemory } from '../src/game-memory.js';
import { builtInPack } from '../src/game-packs.js';
import { flammeRougeSettingsFrom, saveBenchmarkResult, saveTunedSettings, testedModels, testedRule } from '../src/learnings.js';

// What Buddy learns about Flamme Rouge: tuned settings (first step 4) and tested players (first step 5).
function openMemory(t, now = () => new Date('2026-11-11T10:00:00.000Z')) {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-learn-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  return { home, memory: GameMemory.open({ home, pack: builtInPack('flamme-rouge'), now }) };
}

const tuned = { runIn: { R: 40, S: 30 }, holdFrom: { R: 8, S: 10 }, placeFirst: 'R', drawFirst: 'S' };

test('with nothing learned, Buddy says it uses its built-in settings', t => {
  const { memory } = openMemory(t);
  for (const source of [memory, null]) {
    const loaded = flammeRougeSettingsFrom(source);
    assert.equal(loaded.settings, defaultFlammeRougeSettings);
    assert.equal(loaded.source, 'built-in');
    assert.equal(loaded.line, "Buddy's rules-based play for Flamme Rouge uses its built-in settings: run-in from 14 squares out for the Rouleur " +
      'and 18 for the Sprinteur, holding back cards of 7 or more until then, the Rouleur placed and drawn for first.');
  }
});

test('kept settings are a learned, tested part with the races in its basis, and Buddy loads them next time', t => {
  const { home, memory } = openMemory(t);
  const part = saveTunedSettings(memory, {
    settings: tuned, previous: defaultFlammeRougeSettings, races: 400, wins: 262, firstSeed: 5001, pairs: 200,
    steps: [{ change: 'runIn.R 14 to 40', races: 400, wins: 250 }],
  });
  assert.deepEqual([part.source, part.trust, part.title], ['learned', 'tested', 'Tuned settings']);
  assert.equal(part.basis, 'Won 262 of 400 simulated races (66%, 95% interval 61 to 70%) against the settings before, on seeds 5001 to 5200 with the sides swapped.');
  const again = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  const loaded = flammeRougeSettingsFrom(again);
  assert.deepEqual(loaded.settings, tuned);
  assert.equal(loaded.source, 'tuned');
  assert.equal(loaded.line, "Buddy's rules-based play for Flamme Rouge uses settings tuned on this PC on 11 November 2026, which won 66% of 400 " +
    'simulated races against the settings before: run-in from 40 squares out for the Rouleur and 30 for the Sprinteur, holding back nothing ' +
    'until then, the Rouleur placed first and the Sprinteur drawn for first.');
  assert.deepEqual(again.read('settings').tuning.previous, defaultFlammeRougeSettings);
});

test('a tuned settings file that is not valid is not used, and Buddy says so', t => {
  const { memory } = openMemory(t);
  saveTunedSettings(memory, { settings: tuned, previous: defaultFlammeRougeSettings, races: 400, wins: 262, firstSeed: 1, pairs: 200 });
  const saved = memory.read('settings');
  for (const broken of [
    { ...saved, settings: { ...tuned, runIn: { R: -3, S: 1 } } },
    { ...saved, settings: { ...tuned, placeFirst: 'both' } },
    { ...saved, game: 'signal-run' },
    { ...saved, tuning: { ...saved.tuning, wins: 401 } },
    { ...saved, tuning: undefined },
  ]) {
    writeFileSync(join(memory.folder, 'settings.json'), JSON.stringify(broken));
    const loaded = flammeRougeSettingsFrom(memory);
    assert.equal(loaded.settings, defaultFlammeRougeSettings, JSON.stringify(broken).slice(0, 120));
    assert.equal(loaded.source, 'unreadable');
    assert.match(loaded.line, /^Buddy could not use the tuned Flamme Rouge settings in its memory because they are not valid, so its rules-based play uses its built-in settings: run-in from 14/);
  }
  writeFileSync(join(memory.folder, 'settings.json'), JSON.stringify(saved));
  assert.equal(flammeRougeSettingsFrom(memory).source, 'tuned', 'the untouched file still loads');
  assert.throws(() => saveTunedSettings(memory, { settings: { ...tuned, placeFirst: 'X' }, previous: defaultFlammeRougeSettings, races: 2, wins: 1, firstSeed: 1, pairs: 1 }), /settings/);
});

const run = (over = {}) => ({
  provider: 'Ollama', model: 'qwen3:4b', opponent: 'rules-based Buddy', firstSeed: 1, races: 100, wins: 75, invalid: 0, timeouts: 0, asked: 1300, ...over,
});

test('benchmark results are stored as tested players, and only good, reliable models feed start-up, best first', t => {
  const { home, memory } = openMemory(t);
  assert.deepEqual(testedModels(memory), []);
  assert.deepEqual(testedRule, { minRaces: 20, maxInvalidShare: 0.02 });
  saveBenchmarkResult(memory, run());
  saveBenchmarkResult(memory, run({ firstSeed: 1001, wins: 63 }));
  saveBenchmarkResult(memory, run({ model: 'gemma3:4b', wins: 81, races: 100, invalid: 1, asked: 1000 }));
  saveBenchmarkResult(memory, run({ model: 'qwen3.5-27b', provider: 'LM Studio', races: 4, wins: 1, invalid: 227, asked: 236 }));
  saveBenchmarkResult(memory, run({ model: 'wobbly', wins: 90, invalid: 30, asked: 1000 }));
  saveBenchmarkResult(memory, run({ model: 'brief', races: 10, wins: 9 }));
  saveBenchmarkResult(memory, run({ model: 'loser', wins: 50 }));
  const again = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  assert.deepEqual(testedModels(again), ['gemma3:4b', 'qwen3:4b'], 'qwen3:4b counts both runs: 138 of 200');
  const part = again.part('players');
  assert.deepEqual([part.source, part.trust, part.title], ['learned', 'tested', 'Tested players']);
  assert.match(part.basis, /^Benchmarked against the rules-based Buddy\. Counted as tested: gemma3:4b \(won 81% of 100 races\), qwen3:4b \(won 69% of 200 races\)\. Not yet: /);
  assert.ok(part.basis.length <= 400);
  assert.equal(again.read('players').runs.length, 7);
});

test('running the same benchmark again replaces its earlier result instead of counting it twice', t => {
  const { memory } = openMemory(t);
  saveBenchmarkResult(memory, run({ wins: 40 }));
  saveBenchmarkResult(memory, run({ wins: 75 }));
  assert.equal(memory.read('players').runs.length, 1);
  assert.deepEqual(testedModels(memory), ['qwen3:4b']);
  assert.throws(() => saveBenchmarkResult(memory, run({ races: 0, wins: 0 })), /result/);
  assert.throws(() => saveBenchmarkResult(memory, run({ model: '' })), /result/);
});

// Item numbers the Horrified table can't read for itself (docs/notes/horrified-agent.md, Item numbers).
test('Item numbers the table was told are kept as a learned part, tested once a person gave them', async t => {
  const { packFor } = await import('../src/game-packs.js');
  const { saveLearnedItems, rememberedItems } = await import('../src/learnings.js');
  const home = (await import('node:fs')).mkdtempSync(join(tmpdir(), 'tts-buddy-items-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const memory = GameMemory.open({ home, pack: packFor('horrified'), now: () => new Date('2026-11-11T10:00:00.000Z') });
  assert.deepEqual(rememberedItems(memory), {});
  saveLearnedItems(memory, { 'Bear Trap': { strength: 4, colour: 'red', how: 'typed in the Buddy window by the person at the computer' } });
  let part = memory.part('items');
  assert.deepEqual([part.source, part.trust, part.title], ['learned', 'tested', 'Item numbers']);
  assert.equal(part.basis, 'The numbers on 1 Item token, as people at the table read them: Bear Trap red 4.');
  // A number from anywhere else (a guess from the token's picture, say) stays drafted until a person confirms it.
  saveLearnedItems(memory, { Charm: { strength: 3, colour: 'yellow', how: 'read from the picture by a desktop assistant' } });
  part = memory.part('items');
  assert.equal(part.trust, 'drafted', 'one number nobody has checked makes the whole part drafted');
  assert.deepEqual(rememberedItems(GameMemory.open({ home, pack: packFor('horrified') })), {
    'Bear Trap': { strength: 4, colour: 'red', how: 'typed in the Buddy window by the person at the computer' },
    Charm: { strength: 3, colour: 'yellow', how: 'read from the picture by a desktop assistant' },
  });
  // A table told a remembered number again says so; that doesn't make it less sure.
  saveLearnedItems(memory, { Charm: { strength: 3, colour: 'yellow', how: 'told by Red at the table' } });
  assert.equal(memory.part('items').trust, 'tested');
  saveLearnedItems(memory, { 'Bear Trap': { strength: 4, colour: 'red', how: 'remembered from an earlier game (told by Red at the table)' } });
  assert.equal(rememberedItems(memory)['Bear Trap'].how, 'typed in the Buddy window by the person at the computer', 'the first, firmer source is kept');
});

// Horrified's tuned settings (docs/game-memory.md, as Flamme Rouge's): a learned part, loaded at start-up.
test("Horrified's settings come from its memory when tuned there, and say so in one line", async t => {
  const { packFor } = await import('../src/game-packs.js');
  const { horrifiedSettingsFrom, saveHorrifiedSettings } = await import('../src/learnings.js');
  const { defaultHorrifiedSettings } = await import('../src/horrified.js');
  const home = (await import('node:fs')).mkdtempSync(join(tmpdir(), 'tts-buddy-hr-settings-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const memory = GameMemory.open({ home, pack: packFor('horrified'), now: () => new Date('2026-11-12T10:00:00.000Z') });
  for (const source of [memory, null]) {
    const loaded = horrifiedSettingsFrom(source);
    assert.equal(loaded.settings, defaultHorrifiedSettings);
    assert.equal(loaded.line, "Buddy's rules-based play for Horrified uses its built-in settings.");
  }
  const tuned = { ...defaultHorrifiedSettings, pickupPerItem: 32, villagerHome: 20 };
  const part = saveHorrifiedSettings(memory, {
    settings: tuned, previous: defaultHorrifiedSettings, onlyNew: 60, onlyOld: 30, games: 400, firstSeed: 5001, seeds: 200, seats: [2, 3], monsters: ['dracula', 'creature'], bag: 'rulebook',
  });
  assert.deepEqual([part.source, part.trust, part.title], ['learned', 'tested', 'Tuned settings']);
  assert.equal(part.basis, 'Won 60 of the 90 games where they and the settings before differed (67%, 95% interval 56 to 76%), over 400 games of Dracula and the Creature with 2 and 3 Buddy seats on seeds 5001 to 5200.');
  const again = horrifiedSettingsFrom(GameMemory.open({ home, pack: packFor('horrified') }));
  assert.deepEqual(again.settings, tuned);
  assert.equal(again.line, "Buddy's rules-based play for Horrified uses settings tuned on this PC on 12 November 2026, which won 67% of the 90 games where they and the settings before differed: Villager home 20 (built in 40), Items 32 (built in 24).");
  // Not settings Buddy can keep: nothing told them apart, or the settings are broken.
  assert.throws(() => saveHorrifiedSettings(memory, { settings: tuned, onlyNew: 0, onlyOld: 0, games: 400, firstSeed: 1, seeds: 200, seats: [2], monsters: ['dracula', 'creature'] }));
  assert.throws(() => saveHorrifiedSettings(memory, { settings: { distanceDecay: 2 }, onlyNew: 5, onlyOld: 1, games: 400, firstSeed: 1, seeds: 200, seats: [2], monsters: ['dracula', 'creature'] }));
  // A stored set missing a newer setting takes the built-in value for it; a broken one is not used.
  writeFileSync(join(memory.folder, 'settings.json'), JSON.stringify({ ...memory.read('settings'), settings: { pickupPerItem: 30 } }));
  assert.equal(horrifiedSettingsFrom(memory).settings.dangerPenalty, defaultHorrifiedSettings.dangerPenalty);
  assert.equal(horrifiedSettingsFrom(memory).settings.pickupPerItem, 30);
  writeFileSync(join(memory.folder, 'settings.json'), JSON.stringify({ ...memory.read('settings'), settings: { ...tuned, distanceDecay: 3 } }));
  const broken = horrifiedSettingsFrom(memory);
  assert.equal(broken.settings, defaultHorrifiedSettings);
  assert.equal(broken.line, "Buddy could not use the tuned Horrified settings in its memory because they are not valid, so its rules-based play uses its built-in settings.");
});
