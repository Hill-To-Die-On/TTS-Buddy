import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { GameMemory } from '../src/game-memory.js';
import { builtInPack } from '../src/game-packs.js';
import { testedModels } from '../src/learnings.js';
import { benchmarkRun, rememberBenchmark } from './bench/remember.mjs';

// The benchmark (test/bench/fr-bench.mjs) writes a model's results into the game's memory as tested players.
const record = (over = {}) => ({
  tool: 'test/bench/fr-bench.mjs', subject: 'ollama qwen3:4b', opponent: 'rules', provider: 'ollama', model: 'qwen3:4b',
  firstSeed: 1, startedAt: '2026-11-11T09:00:00.000Z', stoppedReason: null,
  summary: { races: 100, wins: 75, invalid: 0, timeouts: 0, asked: 1300 }, ...over,
});

test('a model run becomes one stored result, with the provider named as Buddy names it', () => {
  assert.deepEqual(benchmarkRun(record()), {
    provider: 'Ollama', model: 'qwen3:4b', opponent: 'rules-based Buddy', firstSeed: 1, races: 100, wins: 75, invalid: 0, timeouts: 0, asked: 1300,
    measuredAt: '2026-11-11T09:00:00.000Z',
  });
  assert.equal(benchmarkRun(record({ provider: 'lmstudio', model: 'qwen3.5-27b' })).provider, 'LM Studio');
  assert.equal(benchmarkRun(record({ stoppedReason: 'time cap of 30 minutes reached' })).races, 100, 'a run cut short by its time cap still counts');
});

test('runs that say nothing about a model against the rules-based Buddy are not stored', () => {
  for (const [over, reason] of [
    [{ subject: 'biggest', provider: null, model: null }, /model/],
    [{ opponent: 'random' }, /rules-based Buddy/],
    [{ stoppedReason: 'seed 4: the engine stale 1:commit:2' }, /stopped/],
    [{ summary: { races: 0, wins: 0, invalid: 0, timeouts: 0, asked: 0 } }, /races/],
    [{ provider: 'cloud' }, /provider/],
  ]) {
    assert.throws(() => benchmarkRun(record(over)), reason);
  }
});

test('remembering a run writes it to the memory and says whether the model counts as tested', t => {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-bench-mem-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  assert.equal(rememberBenchmark(memory, record()),
    'qwen3:4b counts as tested on Flamme Rouge: it has won 75% of 100 benchmark races, so Buddy will try it early at start-up.');
  assert.match(rememberBenchmark(memory, record({ model: 'qwen3.5-27b', provider: 'lmstudio', summary: { races: 4, wins: 1, invalid: 227, timeouts: 0, asked: 236 } })),
    /^qwen3\.5-27b does not count as tested on Flamme Rouge yet: it needs to win more than half of at least 20 races with no more than 2% invalid replies \(so far 25% of 4 races, 227 invalid of 236\)\.$/);
  assert.deepEqual(testedModels(GameMemory.open({ home, pack: builtInPack('flamme-rouge') })), ['qwen3:4b']);
});
