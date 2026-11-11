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
