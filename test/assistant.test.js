import assert from 'node:assert/strict';
import test from 'node:test';
import { assistantPlayer, assistantPrivacyLine } from '../src/assistant.js';
import { FlammeRougeSession, flammeRougeCommandGroups } from '../src/fr-session.js';
import { Session } from '../src/session.js';

// The desktop assistant behind the same pick seam a local model uses (docs/desktop-assistants.md).
const snapshot = {
  protocol: 1, matchId: 'match-1', revision: 4, phase: 'playing', activeSeat: 'buddy', scores: { human: 2, buddy: 3 },
  hand: [{ slot: 1, card: 'Boost' }, { slot: 2, card: 'Jam' }], legalActions: ['4:1', '4:2'],
  previews: [{ actionId: '4:1', human: 2, buddy: 5 }, { actionId: '4:2', human: 1, buddy: 4 }],
  status: 'running', lastAction: null, winner: null,
};

test('the assistant answers Signal Run through the same lettered question, with its timeout', async () => {
  const asked = [];
  const brain = { ask: async (question, options) => { asked.push({ question, options }); return 'B'; } };
  const player = assistantPlayer({ brain, timeoutMs: 45_000 });
  assert.equal(player.label, 'desktop assistant');
  assert.equal(await player.choose(snapshot), '4:2');
  assert.deepEqual(asked[0].options, { timeoutMs: 45_000 });
  assert.equal(asked[0].question.name, 'signal_run_turn');
  assert.deepEqual(asked[0].question.letters, ['A', 'B']);
  assert.match(asked[0].question.prompt, /You are Buddy in Signal Run/);
  assert.doesNotMatch(assistantPrivacyLine, /\u2014/);
});

test('an assistant that does not answer pauses Signal Run with its reason and sends no move', async () => {
  const sent = [];
  const bridge = { request: async message => { sent.push(message); return { requestId: message.requestId, snapshot }; } };
  const pauseMessage = 'Buddy paused because the desktop assistant did not answer within 60 seconds.';
  const brain = { ask: async () => { throw Object.assign(Error(pauseMessage), { code: 'ASSISTANT_TIMEOUT', pauseMessage }); } };
  const session = new Session(bridge, assistantPlayer({ brain }).choose);
  await session.turn();
  assert.equal(session.mode, 'paused');
  assert.equal(session.reason, pauseMessage);
  assert.equal(sent.filter(message => message.type === 'play').length, 0);
});

test('baseline hands a Flamme Rouge game to the rules-based player only when an assistant is playing', async () => {
  const lines = [];
  let switched = 0;
  const client = { call: async () => { throw Error('no table'); } };
  const rules = async () => 'rules';
  const withAssistant = new FlammeRougeSession(client, async () => 'assistant', { log: line => lines.push(line), fallback: rules, onFallback: () => switched++ });
  withAssistant.pause();
  withAssistant.command('baseline');
  assert.equal(withAssistant.choose, rules);
  assert.equal(withAssistant.mode, 'running');
  assert.equal(switched, 1);
  assert.deepEqual(lines, ['Buddy will use the rules-based player for the rest of this game.']);

  const plain = new FlammeRougeSession(client, rules, { log: line => lines.push(line) });
  plain.command('baseline');
  assert.deepEqual(lines.slice(-2 - flammeRougeCommandGroups.length, -flammeRougeCommandGroups.length), ['', 'Commands'], 'an unknown command shows the commands');
});
