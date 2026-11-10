import assert from 'node:assert/strict';
import test from 'node:test';
import { Recogniser } from '../src/attach.js';
import { chooseRulesBased } from '../src/flamme-rouge.js';
import { FlammeRougeSession } from '../src/fr-session.js';
import { FakeFlammeRouge, tableHandler } from './fake-flamme-rouge.js';
import { connectedBridge } from './mock-tts.js';

// The player at the table: answers what the table is waiting for with Buddy window commands.
function player(agent, session) {
  let answered = '';
  return () => {
    const waiting = agent.waitingFor();
    const key = `${agent.round}:${waiting}`;
    const command = { start: 'start', 'human-placement': 'ready', 'human-cards': 'reveal' }[waiting];
    if (command && key !== answered) {
      answered = key;
      session.command(command);
    }
  };
}

test('a whole simulated race reaches the finish with the rules-based Buddy over the real transport', async t => {
  const agent = new FakeFlammeRouge();
  let dropped;
  // The table applies one of Buddy's moves in round 2 but its reply is lost on the way back.
  const handler = tableHandler(agent, {
    drop: request => request.op === 'act' && agent.round === 2 && !dropped && (dropped = request.requestId) !== undefined,
  });
  const { bridge } = await connectedBridge(t, handler, { timeoutMs: 250 });
  const recogniser = new Recogniser({ bridge, loadSource: async () => 'TTSBuddy = TTSBuddy or {}' });
  const found = await recogniser.recognise();
  assert.equal(found.game, 'flamme-rouge');
  assert.equal(handler.state.installs, 1);

  const lines = [];
  const records = [];
  const session = new FlammeRougeSession(recogniser.client, async view => chooseRulesBased(view), {
    log: line => lines.push(line), record: entry => records.push(entry),
  });
  const human = player(agent, session);
  for (let tick = 0; tick < 200 && session.view?.phase !== 'finished'; tick++) {
    human();
    await session.tick();
  }

  assert.equal(session.view?.phase, 'finished', lines.join('\n'));
  assert.equal(session.mode, 'running', 'Buddy never had to pause');
  assert.ok(['buddy', 'human'].includes(agent.winner));
  assert.ok(dropped, 'a reply was lost during the race');
  const dropSends = agent.requests.filter(request => request.requestId === dropped);
  assert.ok(dropSends.length >= 2, 'the same request was sent again');
  assert.equal(agent.applied.filter(id => id === dropped).length, 1, 'and applied once');
  assert.ok(agent.requests.every(request => request.op !== 'act' || agent.receipts.get(request.requestId)?.result === 'applied'),
    'every move Buddy sent was legal and current');

  const rounds = records.filter(entry => entry.type === 'round');
  assert.deepEqual(rounds.map(entry => entry.round), Array.from({ length: agent.round }, (_, index) => index + 1));
  const finish = records.filter(entry => entry.type === 'finish');
  assert.equal(finish.length, 1);
  assert.equal(finish[0].winner, agent.winner);
  assert.ok(lines.includes('The race is on.'));
  assert.ok(lines.some(line => /won the race/.test(line)));
  assert.ok(lines.every(line => !/\u2014/.test(line)));
});

test('Buddy places on the frontmost squares and plays its big cards in the run-in', async t => {
  const agent = new FakeFlammeRouge();
  const { bridge } = await connectedBridge(t, tableHandler(agent));
  const recogniser = new Recogniser({ bridge, loadSource: async () => 'TTSBuddy = {}' });
  await recogniser.recognise();
  const session = new FlammeRougeSession(recogniser.client, async view => chooseRulesBased(view));
  const human = player(agent, session);
  for (let tick = 0; tick < 200 && session.view?.phase !== 'finished'; tick++) {
    human();
    await session.tick();
  }
  const placed = agent.requests.filter(request => request.op === 'act' && /:place:/.test(request.actionId)).map(request => request.actionId.split(':').slice(2).join(':'));
  assert.deepEqual(placed, ['R:5', 'S:5']);
  const buddyMoves = agent.lastRound.moves.filter(move => move.rider.startsWith('buddy'));
  assert.ok(buddyMoves.some(move => move.to > agent.track.finishLine), 'a Buddy rider crossed the line');
});
