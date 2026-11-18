// Tests for the Imperial Assault benchmark's objective report (strategy phase S0, docs/strategy.md sections 0 and 8):
// every game reports each step of the Rebel objective chain and the round it was first reached, the summary counts
// them per mission, and --rebels / --empire accept floor now and refuse anything else with a clear message.
import assert from 'node:assert/strict';
import test from 'node:test';
import { checkPlayers, runBench, summary } from './ia-bench.mjs';

const skip = process.env.IA_BENCH === '1' ? false : 'set IA_BENCH=1 to play a whole mission (about a minute: every mission loads in each worker)';
const wilson = (k, n) => [n ? k / n : 0, n ? k / n : 0];

test('a game of Target of Opportunity reports the Rebel objective chain with the round of each step', { skip }, async () => {
  const [cell] = await runBench({ games: 1, firstSeed: 1, workers: 1, missions: ['target-of-opportunity'] });
  const result = cell.results[0];
  assert.ok(!result.error, result.error);
  const ids = result.objectives.map(step => step.id);
  assert.deepEqual(ids, ['terminal-test', 'cell-unlocked', 'cell-opened', 'saboteurs-joined', 'archive-opened', 'core-destroyed']);
  for (const step of result.objectives) assert.ok(step.round === null || Number.isInteger(step.round), `${step.id} has a round or null`);
  assert.equal(typeof result.kills, 'number');
  assert.equal(typeof result.wounds, 'number');
});

test('the summary counts how often each step was reached and its mean first round', () => {
  const steps = rounds => ['terminal-test', 'core-destroyed'].map((id, i) => ({ id, label: id, round: rounds[i] }));
  const game = (seed, rounds) => ({ seed, mission: 'x', winner: 'imperial', ending: 'held', rounds: 6, choices: { imperial: 1, rebel: 1 },
    time: { imperial: 0, rebel: 0 }, slowest: { imperial: 0, rebel: 0 }, objectives: steps(rounds), kills: 2, wounds: 1 });
  const s = summary([game(1, [2, null]), game(2, [4, 5]), game(3, [null, null])], wilson);
  assert.deepEqual(s.objectives.map(o => [o.id, o.reached, o.games]), [['terminal-test', 2, 3], ['core-destroyed', 1, 3]]);
  assert.equal(s.objectives[0].meanRound, 3);
  assert.equal(s.meanKills, 2);
  assert.equal(s.meanWounds, 1);
});

test('--rebels and --empire take floor, and refuse plan until it is built and anything else outright', () => {
  assert.deepEqual(checkPlayers({}), { rebels: 'floor', empire: 'floor' });
  assert.deepEqual(checkPlayers({ rebels: 'floor', empire: 'floor' }), { rebels: 'floor', empire: 'floor' });
  assert.throws(() => checkPlayers({ rebels: 'plan' }), /--rebels plan is not built yet/);
  assert.throws(() => checkPlayers({ empire: 'clever' }), /--empire must be floor/);
});

// The Target of Opportunity bars follow the recorded ruling (docs/strategy.md, end of section 1.3, and the Resolved
// entry in project_memory/operations/contradictions.md): the Cell part stands at 15 of 20; the core part was reset by
// strategy S4 to the measured 0 of 20 and is only ever raised.
test('the Target of Opportunity scenario keeps the Cell bar and the core bar S4 measured', async () => {
  const { SCENARIOS } = await import('./ia-scenarios.mjs');
  const toO = SCENARIOS.find(s => s.id === 'toO-cell-and-core');
  assert.deepEqual(toO.bars.map(b => [b.step, b.atLeast]), [['cell-opened', 15], ['core-destroyed', 0]]);
});
