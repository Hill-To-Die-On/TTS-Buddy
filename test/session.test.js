import assert from 'node:assert/strict';
import test from 'node:test';
import { GB, Strain } from '../src/resources.js';
import { Session } from '../src/session.js';

// Signal Run backs off the same way as Flamme Rouge (docs/resource-awareness.md, decision 6).
const snapshot = {
  protocol: 1, matchId: 'match-1', revision: 4, phase: 'playing', activeSeat: 'buddy', scores: { human: 2, buddy: 3 },
  hand: [{ slot: 1, card: 'Boost' }, { slot: 2, card: 'Jam' }], legalActions: ['4:1', '4:2'],
  previews: [{ actionId: '4:1', human: 2, buddy: 5 }, { actionId: '4:2', human: 1, buddy: 4 }],
  status: 'running', lastAction: null, winner: null,
};

function table(clock = { now: 0, cost: 0 }) {
  const sent = [];
  return {
    sent,
    plays: () => sent.filter(message => message.type === 'play').length,
    bridge: {
      async request(message) {
        sent.push(message);
        clock.now += clock.cost;
        return message.type === 'inspect' ? { requestId: message.requestId, snapshot } : { requestId: message.requestId, result: 'applied' };
      },
    },
  };
}

test('two slow table calls in a row pause Signal Run Buddy once with the reason, and resume carries on', async () => {
  const clock = { now: 0, cost: 4000 };
  const { bridge, plays } = table(clock);
  const session = new Session(bridge, async () => '4:1', () => {}, { strain: new Strain({ now: () => clock.now }) });
  await session.turn();
  assert.equal(session.mode, 'paused');
  assert.match(session.reason, /^Buddy paused because the table took more than 3 seconds to answer twice in a row/);
  await session.turn();
  assert.equal(plays(), 1, 'nothing more is sent while paused');
  clock.cost = 100;
  session.resume();
  assert.equal(session.reason, undefined);
  await session.turn();
  await session.turn();
  assert.equal(session.mode, 'running');
  assert.equal(plays(), 3);
});

test('low graphics memory pauses Signal Run Buddy before it asks the model, and resume carries on', async () => {
  let free = 0.3 * GB;
  let asked = 0;
  const { bridge, plays } = table();
  const strain = new Strain({ readGraphics: async () => ({ totalBytes: 24 * GB, freeBytes: free }) });
  const session = new Session(bridge, async () => { asked++; return '4:1'; }, () => {}, { strain });
  await session.turn();
  assert.equal(session.mode, 'paused');
  assert.match(session.reason, /^Buddy paused because the graphics card has less than 1 GB free/);
  assert.equal(asked, 0);
  assert.equal(plays(), 0);
  free = 6 * GB;
  session.resume();
  await session.turn();
  assert.equal(asked, 1);
  assert.equal(plays(), 1);
});

test('an uncertain reply still pauses without a resource reason', async () => {
  const session = new Session({ request: async () => { throw Error('timed out'); } }, async () => '4:1', () => {}, { strain: new Strain() });
  await session.turn();
  assert.equal(session.mode, 'paused');
  assert.equal(session.reason, undefined);
});

test('Signal Run reads graphics memory at the start of each turn, even when it is not Buddy\'s move', async () => {
  let reads = 0;
  const humanTurn = { ...snapshot, activeSeat: 'human' };
  const bridge = { request: async message => ({ requestId: message.requestId, snapshot: humanTurn }) };
  const strain = new Strain({ readGraphics: async () => { reads++; return { totalBytes: 24 * GB, freeBytes: 0.3 * GB }; } });
  const session = new Session(bridge, async () => assert.fail('not Buddy\'s move'), () => {}, { strain });
  await session.turn();
  assert.equal(reads, 1);
  assert.equal(session.mode, 'paused');
  assert.match(session.reason, /less than 1 GB free/);
});
