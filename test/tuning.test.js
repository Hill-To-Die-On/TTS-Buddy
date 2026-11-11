import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { checkFlammeRougeSettings, defaultFlammeRougeSettings } from '../src/flamme-rouge.js';
import { GameMemory } from '../src/game-memory.js';
import { builtInPack } from '../src/game-packs.js';
import { flammeRougeSettingsFrom } from '../src/learnings.js';
import { keepCandidate, neighbours, runTuning, tune } from './bench/tune.mjs';

// The Flamme Rouge settings tuner (test/bench/fr-tune.mjs), with a made-up race result in place of the engine.
test('a candidate is kept only if it wins more often and its lower 95% bound is above 50%', () => {
  assert.equal(keepCandidate({ wins: 230, races: 400 }), true, '57.5%: lower bound about 52.6%');
  assert.equal(keepCandidate({ wins: 220, races: 400 }), true, '55%: lower bound about 50.1%');
  assert.equal(keepCandidate({ wins: 219, races: 400 }), false, '54.75%: lower bound about 49.9%');
  assert.equal(keepCandidate({ wins: 200, races: 400 }), false, 'a tie is not better');
  assert.equal(keepCandidate({ wins: 15, races: 20 }), true);
  assert.equal(keepCandidate({ wins: 13, races: 20 }), false, '65% of 20 races is not enough evidence');
  assert.equal(keepCandidate({ wins: 0, races: 0 }), false);
});

test("the candidates are valid settings one step from the current ones, and never the current ones", () => {
  for (const start of [defaultFlammeRougeSettings, { runIn: { R: 80, S: 0 }, holdFrom: { R: 8, S: 10 }, placeFirst: 'S', drawFirst: 'S' }]) {
    const list = neighbours(start);
    assert.ok(list.length >= 10, `${list.length} candidates`);
    const seen = new Set();
    for (const { settings, change } of list) {
      assert.ok(checkFlammeRougeSettings(settings), change);
      assert.notDeepEqual(settings, start);
      const key = JSON.stringify(settings);
      assert.ok(!seen.has(key), 'no candidate twice: ' + change);
      seen.add(key);
      assert.match(change, /^(runIn|holdFrom)\.[RS] \d+ to \d+$|^(placeFirst|drawFirst) [RS] to [RS]$/);
      assert.ok(settings.runIn.R <= 80 && settings.runIn.S <= 80 && settings.runIn.R >= 0);
    }
  }
});

// A made-up game where a Rouleur run-in of 46 squares is best, by a clear margin per step.
const strength = settings => -Math.abs(settings.runIn.R - 46) - (settings.placeFirst === 'S' ? 3 : 0);
const fakeEvaluate = (log = []) => async (subject, opponent, { firstSeed, pairs }) => {
  log.push({ subject, opponent, firstSeed, pairs });
  const strengthOf = spec => spec.kind === 'biggest' ? -10 : strength(spec.settings);
  const races = pairs * 2;
  const rate = Math.max(0.1, Math.min(0.9, 0.5 + (strengthOf(subject) - strengthOf(opponent)) / 40));
  return { races, wins: Math.round(rate * races) };
};

test('tuning climbs while a candidate passes, and stops when none does', async () => {
  const calls = [];
  const result = await tune({ start: defaultFlammeRougeSettings, evaluate: fakeEvaluate(calls), pairs: 200, firstSeed: 1 });
  assert.equal(result.settings.runIn.R, 46);
  assert.equal(result.settings.placeFirst, 'R');
  assert.deepEqual(result.steps.map(step => step.change), ['runIn.R 14 to 30', 'runIn.R 30 to 46']);
  assert.ok(result.steps.every(step => keepCandidate(step)), 'every step passed the rule');
  assert.ok(calls.every(call => call.firstSeed === 1 && call.pairs === 200), 'the same fixed seeds every time');
  assert.ok(calls.every(call => call.opponent.kind === 'settings'));
});

function tempMemory(t) {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-tune-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  return { home, memory: GameMemory.open({ home, pack: builtInPack('flamme-rouge') }) };
}

test('kept settings are confirmed on other seeds, written to memory as tested, and loaded by Buddy next time', async t => {
  const { home, memory } = tempMemory(t);
  const lines = [];
  const outcome = await runTuning({ memory, evaluate: fakeEvaluate(), pairs: 200, firstSeed: 1, confirmFirstSeed: 5001, log: line => lines.push(line) });
  assert.equal(outcome.kept, true);
  assert.equal(outcome.confirmation.firstSeed, 5001);
  const loaded = flammeRougeSettingsFrom(GameMemory.open({ home, pack: builtInPack('flamme-rouge') }));
  assert.equal(loaded.source, 'tuned');
  assert.equal(loaded.settings.runIn.R, 46);
  assert.match(memory.part('settings').basis, /against the settings before, on seeds 5001 to 5200 with the sides swapped\.$/);
  assert.ok(lines.some(line => /^Kept: /.test(line)));

  // A second run starts from the kept settings and finds nothing better, so nothing is written.
  const before = memory.part('settings').createdAt;
  const again = await runTuning({ memory, evaluate: fakeEvaluate(), pairs: 200, firstSeed: 1, confirmFirstSeed: 5001, log: () => {} });
  assert.equal(again.kept, false);
  assert.deepEqual(again.start, loaded.settings);
  assert.equal(memory.part('settings').createdAt, before);
});

test('settings that win on the tuning seeds but not on the confirmation seeds are not kept', async t => {
  const { memory } = tempMemory(t);
  const evaluate = async (subject, opponent, { firstSeed, pairs }) => firstSeed === 5001
    ? { races: pairs * 2, wins: pairs }
    : fakeEvaluate()(subject, opponent, { firstSeed, pairs });
  const lines = [];
  const outcome = await runTuning({ memory, evaluate, pairs: 200, firstSeed: 1, confirmFirstSeed: 5001, log: line => lines.push(line) });
  assert.equal(outcome.kept, false);
  assert.equal(memory.part('settings'), null);
  assert.ok(lines.some(line => /did not beat the settings before on the confirmation seeds/.test(line)));
  assert.equal(flammeRougeSettingsFrom(memory).settings, defaultFlammeRougeSettings);
});

// The Horrified tuner (test/bench/hr-tune.mjs): a cooperative game has no winner between two players, so the same
// games are played with each and only the games one wins and the other loses tell them apart.
test('the Horrified tuner compares two players on the same games and steps each setting', async () => {
  const { paired, horrifiedNeighbours } = await import('./bench/hr-tune.mjs');
  const { defaultHorrifiedSettings } = await import('../src/horrified.js');
  assert.deepEqual(paired([true, true, false, false, true], [true, false, true, false, false]), { onlyA: 2, onlyB: 1, winsA: 3, winsB: 2, games: 5 });
  const list = horrifiedNeighbours(defaultHorrifiedSettings);
  assert.ok(list.every(entry => Object.keys(entry.settings).length === Object.keys(defaultHorrifiedSettings).length));
  assert.ok(list.some(entry => entry.change === 'reserveItems 2 to 3'));
  assert.ok(list.some(entry => entry.change === 'distanceDecay 0.7 to 0.8'));
  assert.ok(!list.some(entry => entry.change.startsWith('defeat ')), 'defeating a Monster stays the top score');
  assert.ok(list.every(entry => entry.settings.distanceDecay > 0 && entry.settings.distanceDecay < 1));
});
