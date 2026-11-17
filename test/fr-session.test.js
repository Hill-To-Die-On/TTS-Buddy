import assert from 'node:assert/strict';
import test from 'node:test';
import { chooseRulesBased } from '../src/flamme-rouge.js';
import { FlammeRougeSession, flammeRougeCommandGroups, flammeRougeCommands } from '../src/fr-session.js';
import { GB, Strain } from '../src/resources.js';

const rider = (id, pos) => ({ id, team: id.split('-')[0], kind: id.split('-')[1], pos, lane: 1 });
const view = (overrides = {}) => ({
  ok: true, protocol: 1, game: 'flamme-rouge', matchId: 'm1', revision: 5,
  phase: 'energy', status: 'running', busy: false, round: 1, waitingFor: 'buddy', note: 'Buddy is drawing.',
  track: { length: 30, startArea: 5, finishLine: 25 },
  riders: [rider('human-R', 4), rider('human-S', 3), rider('buddy-R', 5), rider('buddy-S', 5)],
  you: { committed: {}, decks: {} },
  legalActions: [{ id: '5:draw:R', type: 'draw', rider: 'R' }, { id: '5:draw:S', type: 'draw', rider: 'S' }],
  announcements: [],
  ...overrides,
});

// A client whose answers come from a script: one function per op, given the request.
function scriptedClient(handlers) {
  const calls = [];
  return {
    calls,
    async call(request) {
      calls.push(request);
      const handler = handlers[request.op];
      if (!handler) throw Error('Table response timed out');
      return handler(request);
    },
  };
}

const applied = request => ({ ok: true, result: 'applied', revision: request.revision + 1 });

function session(client, choose = async current => chooseRulesBased(current), options = {}) {
  const lines = [];
  const records = [];
  const buddy = new FlammeRougeSession(client, choose, { log: line => lines.push(line), record: entry => records.push(entry), ...options });
  return { buddy, lines, records };
}

const acts = client => client.calls.filter(request => request.op === 'act');

test('Buddy acts on its turn with a new request ID and the view\'s match and revision', async () => {
  const client = scriptedClient({ view: () => view(), act: applied });
  const { buddy } = session(client);
  await buddy.tick();
  const [act] = acts(client);
  assert.equal(act.actionId, '5:draw:R');
  assert.equal(act.matchId, 'm1');
  assert.equal(act.revision, 5);
  assert.match(act.requestId, /^[0-9a-f-]{36}$/);
  await buddy.tick();
  const second = acts(client)[1];
  assert.notEqual(second.requestId, act.requestId);
});

test('Buddy never acts while the table is paused or busy, or with nothing to do', async () => {
  for (const change of [{ status: 'paused' }, { status: 'attention' }, { busy: true }, { legalActions: [] }]) {
    const client = scriptedClient({ view: () => view(change), act: applied });
    const { buddy } = session(client, async () => assert.fail('chose while it should wait'));
    await buddy.tick();
    assert.equal(acts(client).length, 0, JSON.stringify(change));
  }
});

test('Buddy never acts while paused, but keeps watching the table', async () => {
  const client = scriptedClient({ view: () => view(), act: applied });
  const { buddy } = session(client);
  buddy.command('pause');
  await buddy.tick();
  assert.equal(acts(client).length, 0);
  assert.ok(client.calls.some(request => request.op === 'view'));
});

test('a decision that went stale while the model was thinking is dropped', async () => {
  let release;
  const client = scriptedClient({ view: () => view(), act: applied });
  const { buddy } = session(client, () => new Promise(resolve => { release = resolve; }));
  const turn = buddy.tick();
  await new Promise(resolve => setImmediate(resolve));
  buddy.command('pause');
  release('5:draw:R');
  await turn;
  assert.equal(acts(client).length, 0, 'paused while thinking');

  let revision = 5;
  const moving = scriptedClient({ view: () => view({ revision, legalActions: [{ id: `${revision}:draw:R`, type: 'draw', rider: 'R' }] }), act: applied });
  const { buddy: other } = session(moving, async current => { revision = 6; return current.legalActions[0].id; });
  await other.tick();
  assert.equal(acts(moving).length, 0, 'the table moved on while Buddy was thinking');
});

test('a lost reply re-sends the same request and never a different action', async () => {
  let lose = 2;
  let applies = 0;
  const seen = new Set();
  const client = scriptedClient({
    view: () => view(),
    act: request => {
      if (!seen.has(request.requestId)) { seen.add(request.requestId); applies++; }
      if (lose-- > 0) throw Error('Table response timed out');
      return applied(request);
    },
  });
  let decisions = 0;
  const { buddy } = session(client, async current => { decisions++; return current.legalActions[decisions % 2].id; });
  await buddy.tick();
  await buddy.tick();
  await buddy.tick();
  const sent = acts(client);
  assert.equal(sent.length, 3);
  assert.equal(new Set(sent.map(request => request.requestId)).size, 1);
  assert.equal(new Set(sent.map(request => request.actionId)).size, 1);
  assert.equal(decisions, 1);
  assert.equal(applies, 1);
  assert.equal(buddy.mode, 'running');
});

test('after repeated unclear replies Buddy pauses, and on resume asks about the same move first', async () => {
  let answer = false;
  const client = scriptedClient({ view: () => view(), act: request => { if (!answer) throw Error('timed out'); return applied(request); } });
  const { buddy, lines } = session(client, async () => '5:draw:S', { maxResends: 2 });
  await buddy.tick();
  await buddy.tick();
  assert.equal(buddy.mode, 'paused');
  assert.match(lines.join('\n'), /did not confirm/);
  await buddy.tick();
  assert.equal(acts(client).length, 2, 'nothing is sent while paused');
  answer = true;
  buddy.command('resume');
  await buddy.tick();
  const sent = acts(client);
  assert.equal(sent.length, 3);
  assert.equal(sent[2].requestId, sent[0].requestId);
  assert.equal(sent[2].actionId, '5:draw:S');
});

test('a rejected move is not an error: Buddy looks again, and pauses only if it keeps happening', async () => {
  const client = scriptedClient({ view: () => view(), act: () => ({ ok: true, result: 'rejected', reason: 'stale revision', revision: 6 }) });
  const { buddy, lines } = session(client, undefined, { maxRejections: 3 });
  await buddy.tick();
  assert.equal(buddy.mode, 'running');
  await buddy.tick();
  await buddy.tick();
  assert.equal(buddy.mode, 'paused');
  assert.equal(new Set(acts(client).map(request => request.requestId)).size, 3, 'each look gets a new request');
  assert.match(lines.join('\n'), /stale revision/);
});

test('a model failure or an action that was not offered pauses Buddy without acting', async () => {
  for (const choose of [async () => { throw Error('Invalid model response'); }, async () => '5:fly']) {
    const client = scriptedClient({ view: () => view(), act: applied });
    const { buddy, lines } = session(client, choose);
    await buddy.tick();
    assert.equal(buddy.mode, 'paused');
    assert.equal(acts(client).length, 0);
    assert.match(lines.join('\n'), /resume/);
  }
});

test('new announcements and note changes are printed once', async () => {
  let current = view({ legalActions: [], announcements: [{ seq: 1, text: 'Round 1 begins.' }] });
  const client = scriptedClient({ view: () => current });
  const { buddy, lines } = session(client);
  await buddy.tick();
  await buddy.tick();
  current = view({ legalActions: [], note: 'Buddy is drawing.', announcements: [{ seq: 1, text: 'Round 1 begins.' }, { seq: 2, text: 'Buddy drew for its Rouleur.' }] });
  await buddy.tick();
  assert.deepEqual(lines, ['Round 1 begins.', 'Buddy is drawing.', 'Buddy drew for its Rouleur.']);
});

test('window commands map to control requests, and an unclear reply re-sends the same request', async () => {
  let lose = 1;
  const client = scriptedClient({
    view: () => view({ legalActions: [] }),
    control: request => {
      if (request.command === 'ready' && lose-- > 0) throw Error('timed out');
      return { ok: true, result: 'applied', revision: 6 };
    },
  });
  const { buddy, lines } = session(client);
  for (const command of ['start', 'ready', 'reveal']) buddy.command(command);
  await buddy.tick();
  await buddy.tick();
  const controls = client.calls.filter(request => request.op === 'control');
  assert.deepEqual(controls.map(request => request.command), ['start', 'ready', 'ready', 'reveal']);
  assert.equal(controls[1].requestId, controls[2].requestId);
  assert.equal(new Set(controls.map(request => request.requestId)).size, 3);
  assert.match(lines.join('\n'), /accepted start/);
});

test('pause and resume are local first and also sent to the table; status and stop stay local', async () => {
  const client = scriptedClient({ view: () => view({ legalActions: [] }), control: () => ({ ok: true, result: 'applied', revision: 6 }) });
  const { buddy, lines } = session(client);
  buddy.command('status');
  assert.match(lines.at(-1), /no view of the table yet/i);
  await buddy.tick();
  buddy.command('pause');
  assert.equal(buddy.mode, 'paused');
  buddy.command('resume');
  assert.equal(buddy.mode, 'running');
  buddy.command('status');
  assert.match(lines.at(-1), /Round 1: choosing cards/);
  buddy.command('dance');
  assert.deepEqual(lines.slice(-2 - flammeRougeCommandGroups.length), ['', 'Commands', ...flammeRougeCommandGroups.map(([name, commands]) => `  ${name}: ${commands.join(', ')}`)]);
  buddy.command('stop');
  assert.equal(buddy.stopped, true);
  await buddy.tick();
  assert.deepEqual(client.calls.filter(request => request.op === 'control').map(request => request.command), ['pause', 'resume']);
});

test('history gets each public round once and the finish once, with nothing from Buddy\'s hand', async () => {
  const you = { hand: { rider: 'S', cards: [9, 9, 9, 9] }, committed: { R: 7 }, decks: { R: { draw: 3, recycled: [6, 6] } } };
  const lastRound = { round: 1, moves: [{ rider: 'buddy-R', card: 5, from: 5, to: 10 }], exhausted: ['human-S'] };
  let current = view({ legalActions: [], you, lastRound });
  const client = scriptedClient({ view: () => current });
  const { buddy, records } = session(client);
  await buddy.tick();
  await buddy.tick();
  current = view({ legalActions: [], you, lastRound, phase: 'finished', winner: 'buddy', finishOrder: ['buddy-R', 'human-R'] });
  await buddy.tick();
  await buddy.tick();
  assert.deepEqual(records.map(entry => entry.type), ['round', 'finish']);
  assert.deepEqual(records[0].moves, lastRound.moves);
  assert.deepEqual(records[0].exhausted, ['human-S']);
  assert.equal(records[1].winner, 'buddy');
  assert.doesNotMatch(JSON.stringify(records.map(({ time, ...entry }) => entry)), /"hand"|"committed"|"decks"|recycled|\b9\b|\b7\b/);
});

test('losing the agent ends the session so Buddy can recognise the table again', async () => {
  const client = scriptedClient({ view: () => { throw Object.assign(Error("Buddy's table agent is not loaded"), { agentMissing: true }); } });
  const { buddy } = session(client);
  await buddy.tick();
  assert.equal(buddy.lost, true);

  const silent = scriptedClient({});
  const { buddy: quiet, lines } = session(silent, undefined, { maxPollFailures: 3 });
  await quiet.tick();
  await quiet.tick();
  assert.equal(quiet.lost, false);
  await quiet.tick();
  assert.equal(quiet.lost, true);
  assert.equal(lines.filter(line => /lost contact/i.test(line)).length, 1);
});

test('a view Buddy cannot read is reported once and nothing is done with it', async () => {
  const client = scriptedClient({ view: () => ({ ...view(), phase: 'sprinting' }), act: applied });
  const { buddy, lines } = session(client);
  await buddy.tick();
  await buddy.tick();
  assert.equal(acts(client).length, 0);
  assert.equal(lines.filter(line => /could not read/.test(line)).length, 1);
  assert.equal(buddy.lost, false);
});

test('a session that loses the table while paused hands its pause and unconfirmed move to the next one', async () => {
  const client = scriptedClient({ view: () => view(), act: () => { throw Error('Table response timed out'); } });
  const { buddy: first } = session(client, async () => '5:draw:S', { maxResends: 1 });
  await first.tick();
  assert.equal(first.mode, 'paused');
  const sent = acts(client)[0];

  const later = scriptedClient({ view: () => view(), act: applied });
  const { buddy: next, lines } = session(later, async () => assert.fail('chose a new move before the old one was settled'));
  next.carryOver(first);
  assert.equal(next.mode, 'paused');
  assert.match(lines.join('\n'), /still paused/);
  await next.tick();
  assert.equal(acts(later).length, 0, 'still paused after re-attaching');
  next.command('resume');
  await next.tick();
  assert.equal(acts(later)[0].requestId, sent.requestId);
  assert.equal(acts(later)[0].actionId, '5:draw:S');
});

test('an error from inside the agent is not mistaken for a lost agent', async () => {
  const client = scriptedClient({ view: () => { throw Error("Table script error: attempt to call field 'tick' of TTSBuddy (a nil value)"); } });
  const { buddy } = session(client, undefined, { maxPollFailures: 5 });
  await buddy.tick();
  assert.equal(buddy.lost, false);
});

test('a table that needs the player says so clearly, once each time it happens', async () => {
  const seat = 'Sit at Red, Blue, Brown or Green. White has no seat at this table.';
  let current = view({ legalActions: [], status: 'attention', note: seat });
  const client = scriptedClient({ view: () => current, act: applied });
  const { buddy, lines } = session(client, async () => assert.fail('acted while the table needed the player'));
  await buddy.tick();
  await buddy.tick();
  current = view({ legalActions: [], note: 'Type start to begin.' });
  await buddy.tick();
  current = view({ legalActions: [], status: 'attention', note: 'Type start to begin.' });
  await buddy.tick();
  assert.deepEqual(lines, [
    `Buddy needs you at the table: ${seat}`,
    'Type start to begin.',
    'Buddy needs you at the table: Type start to begin.',
  ]);
});

// Backing off while playing (docs/resource-awareness.md, decision 6): Buddy pauses once, says why and waits for resume.
test('two slow table calls in a row pause Buddy once, and resume carries on', async () => {
  const clock = { now: 0, cost: 4000 };
  const slow = result => { clock.now += clock.cost; return result; };
  const client = scriptedClient({ view: () => slow(view()), act: request => slow(applied(request)), control: applied });
  const strain = new Strain({ now: () => clock.now });
  const { buddy, lines } = session(client, async current => chooseRulesBased(current), { strain });
  await buddy.tick();
  assert.equal(buddy.mode, 'paused');
  assert.equal(acts(client).length, 0, 'no move goes to a table that is struggling');
  await buddy.tick();
  await buddy.tick();
  assert.deepEqual(lines.filter(line => /took more than 3 seconds/.test(line)), [
    'Buddy paused because the table took more than 3 seconds to answer twice in a row, which suggests the game is struggling. Type resume when it runs smoothly again.',
  ]);
  clock.cost = 100;
  buddy.command('resume');
  await buddy.tick();
  assert.equal(buddy.mode, 'running');
  assert.equal(acts(client).length, 1);
});

test('low graphics memory pauses Buddy once before it asks the model, and resume carries on', async () => {
  let free = 0.3 * GB;
  let asked = 0;
  const strain = new Strain({ readGraphics: async () => ({ totalBytes: 24 * GB, freeBytes: free }) });
  const client = scriptedClient({ view: () => view(), act: applied, control: applied });
  const { buddy, lines } = session(client, async current => { asked++; return chooseRulesBased(current); }, { strain });
  await buddy.tick();
  await buddy.tick();
  assert.equal(asked, 0, 'the model is not asked while the card is short of memory');
  assert.equal(acts(client).length, 0);
  assert.deepEqual(lines.filter(line => /graphics card/.test(line)), [
    "Buddy paused because the graphics card has less than 1 GB free, and the game can freeze when it runs out. Close programs or unload models you don't need, then type resume.",
  ]);
  free = 6 * GB;
  buddy.command('resume');
  await buddy.tick();
  assert.equal(asked, 1);
  assert.equal(acts(client).length, 1);
});

// Decision 9: graphics memory is read every few seconds while Buddy plays, not only when it is about to choose.
test('Buddy reads graphics memory every few seconds while it plays, not only on its own turn', async () => {
  let free = 8 * GB;
  let now = 0;
  let reads = 0;
  const strain = new Strain({ now: () => now, readGraphics: async () => { reads++; return { totalBytes: 24 * GB, freeBytes: free }; } });
  const client = scriptedClient({ view: () => view({ legalActions: [], waitingFor: 'human-cards' }), control: applied });
  const { buddy, lines } = session(client, async () => assert.fail('it is not Buddy\'s turn'), { strain });
  await buddy.tick();
  now = 1000;
  await buddy.tick();
  assert.equal(reads, 1, 'one reading every few seconds, not one per tick');
  now = 6000;
  free = 0.3 * GB;
  await buddy.tick();
  await buddy.tick();
  assert.equal(reads, 2);
  assert.equal(buddy.mode, 'paused');
  assert.equal(lines.filter(line => /graphics card has less than 1 GB free/.test(line)).length, 1);
});

// Seen in the live race: typing stop right after the finish lost the last round and the finish from the history.
test('typing stop right after the finish still records the last round and the finish', async () => {
  const lastRound = { round: 13, moves: [{ rider: 'human-R', card: 5, from: 40, to: 45 }], exhausted: [] };
  let current = view({ legalActions: [] });
  const client = scriptedClient({ view: () => current });
  const { buddy, records } = session(client);
  const outcome = await buddy.run({
    pollMs: 0,
    sleep: async () => {
      current = view({ legalActions: [], lastRound, phase: 'finished', winner: 'human', finishOrder: ['human-R', 'buddy-R'] });
      buddy.command('stop');
    },
  });
  assert.equal(outcome, 'stopped');
  assert.deepEqual(records.map(entry => entry.type), ['round', 'finish']);
  assert.equal(records[1].winner, 'human');
});

test('stop with nothing new to record takes one last look and writes nothing twice', async () => {
  const lastRound = { round: 2, moves: [{ rider: 'buddy-R', card: 5, from: 5, to: 10 }], exhausted: [] };
  const client = scriptedClient({ view: () => view({ legalActions: [], lastRound }) });
  const { buddy, records } = session(client);
  await buddy.run({ pollMs: 0, sleep: async () => buddy.command('stop') });
  assert.deepEqual(records.map(entry => entry.type), ['round']);
  assert.equal(client.calls.filter(request => request.op === 'view').length, 2);
});

test('help lists every Flamme Rouge command in short grouped lines, with the table chat commands when chat is on', () => {
  const lines = [];
  const quiet = new FlammeRougeSession({ call: async () => { throw Error('no table'); } }, async () => 'x', { log: line => lines.push(line) });
  quiet.command('help');
  assert.deepEqual(lines.slice(0, 2), ['', 'Commands']);
  for (const command of flammeRougeCommands) assert.ok(lines.some(line => line.includes(command)), command);
  assert.ok(lines.every(line => line.length <= 100));
  assert.ok(!lines.some(line => /^Commands: /.test(line)));
  assert.ok(!lines.some(line => /chat on/.test(line)), 'no chat commands without a table chat');
  lines.length = 0;
  const chatting = new FlammeRougeSession({ call: async () => { throw Error('no table'); } }, async () => 'x', { log: line => lines.push(line), chat: { command: () => false } });
  chatting.command('help');
  assert.ok(lines.includes('  Table chat: chat on|quiet|off, chat <colour> on|quiet|off, taunts on|off'), lines.join('\n'));
});
