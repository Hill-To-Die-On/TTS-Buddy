import assert from 'node:assert/strict';
import test from 'node:test';
import { chooseHorrifiedRules, defaultHorrifiedSettings, horrifiedAdapter, validateHorrifiedSeatView } from '../src/horrified.js';
import { MultiSeatSession, parseSeats } from '../src/multi-seat.js';
import { FakeHorrified } from './fake-horrified.js';

// Protocol version 2 end to end with a fake agent around the real Horrified rules (docs/multi-seat.md, "Done means").
const item = (colour, strength, place = 'Barn') => ({ name: `${colour} ${strength}`, colour, strength, place });

function setup(fake, { players = {}, assign, failFirstAct = false } = {}) {
  const lines = [];
  const records = [];
  const seen = [];
  const sent = [];
  let dropped = !failFirstAct;
  const client = {
    call: async request => {
      sent.push(request);
      const reply = fake.handle({ ...request, protocol: 2, callId: 'c' });
      // A reply lost on the way back: the table did it, but Buddy can't tell.
      if (request.op === 'act' && !dropped) {
        dropped = true;
        throw Error('timed out');
      }
      return reply;
    },
  };
  const rules = colour => ({
    label: 'the rules-based player',
    choose: async (view, options) => {
      seen.push({ colour, seat: view.seat, revision: view.revision });
      return chooseHorrifiedRules(view, defaultHorrifiedSettings, options);
    },
    agree: async () => true,
  });
  const session = new MultiSeatSession(client, horrifiedAdapter, {
    playerFor: colour => players[colour] ?? rules(colour), log: line => lines.push(line), record: entry => records.push(entry), assign,
  });
  return { session, lines, records, seen, sent };
}

// The person at the Red seat plays on the table: a move or two, then done in the Buddy window.
function personTurn(fake, session, state) {
  const pub = fake.public();
  if (pub.turn?.seat !== 'Red' || !pub.waitingFor.some(wait => wait.seat === 'Red' && wait.kind === 'turn')) return;
  if (state.moves < 2) {
    state.moves++;
    fake.personPlays('Red', raw => {
      const view = validateHorrifiedSeatView(raw, 'Red');
      const plain = view.legalActions.filter(action => !action.needsConsentFrom && action.type !== 'perk' && action.type !== 'end');
      const id = chooseHorrifiedRules({ ...view, legalActions: plain.length ? plain : view.legalActions });
      return view.legalActions.find(action => action.id === id);
    });
    return;
  }
  state.moves = 0;
  session.command('done');
}

test('three Buddy seats and one person play a whole game of Horrified on version 2', async () => {
  const fake = new FakeHorrified({ seats: { Red: 'person', Blue: 'buddy', Yellow: 'buddy', Orange: 'buddy' }, monsters: ['dracula', 'wolfman'], seed: 11 });
  const { session, lines, records, seen } = setup(fake);
  await session.tick();
  assert.ok(lines.includes('Horrified has not started yet. Choose the seats on the table or with seat <colour> <role>, then type start.'));
  session.command('start');
  const state = { moves: 0 };
  for (let i = 0; i < 6000 && fake.public().phase !== 'finished'; i++) {
    await session.tick();
    personTurn(fake, session, state);
  }
  await session.tick();
  const pub = fake.public();
  assert.equal(pub.phase, 'finished', 'the game reached its end');
  assert.ok(lines.includes(horrifiedAdapter.finishLine(horrifiedAdapter.validatePublic(pub))), lines.slice(-5).join('\n'));
  assert.ok(lines.includes('Blue (Buddy, the Scientist) will use the rules-based player.'));
  assert.ok(lines.some(line => /^It's Red \(a person, the Mayor\)'s turn\. Play it on the table, then type done\.$/.test(line)));
  for (const colour of ['Blue', 'Yellow', 'Orange']) {
    assert.ok(lines.some(line => line.startsWith(`${colour} (Buddy, the `) && / (moves|picks up|guides|ends the turn|works on|defeats|gives|takes)/.test(line)), `${colour} played`);
  }
  // Each Buddy player only ever saw its own seat's view, and Node never asked for the person's view.
  assert.ok(seen.length > 20);
  assert.ok(seen.every(entry => entry.colour === entry.seat), 'each player saw only its own seat');
  assert.ok(!fake.viewsServed.includes('Red'), "Node never asked for the person's view");
  assert.ok(fake.viewsServed.every(colour => ['Blue', 'Yellow', 'Orange'].includes(colour)));
  // One act at a time, each for a Buddy seat, never for the person.
  assert.ok(fake.acts.length > 10 && fake.acts.every(act => act.seat !== 'Red'));
  assert.equal(records.at(-1).type, 'finish');
  assert.ok(records.some(entry => entry.type === 'act' && entry.seat === 'Blue'));
  assert.ok(lines.every(line => !/—/.test(line)), 'no em dashes');
});

// Blue (the Scientist) and Yellow (the Archaeologist) share the Barn; Yellow holds a red 4.
function sharing(seats, extra = {}) {
  return new FakeHorrified({
    seats, order: Object.keys(seats), monsters: ['dracula'], seed: 3, started: true,
    position: { startItems: 0, at: { heroes: ['Barn', 'Barn'], villagers: {} }, heroItems: [[], [item('red', 4)]], perkDeck: [10901, 10914], ...extra },
  });
}
const takes = colour => ({
  label: 'a test player that takes',
  choose: async view => view.legalActions.find(action => action.type === 'share' && action.from === colour)?.id ??
    view.legalActions.find(action => action.type === 'end').id,
  agree: async () => true,
});

test("consent asked of a Buddy: its own player answers, a yes goes with the act and a no means choosing again", async () => {
  for (const answer of [true, false]) {
    const fake = sharing({ Blue: 'buddy', Yellow: 'buddy' });
    const asked = [];
    const offered = [];
    const blue = takes('Yellow');
    const chooser = { ...blue, choose: async view => { offered.push(view.legalActions.map(action => action.id)); return blue.choose(view); } };
    const yellow = { label: 'Yellow test player', choose: async () => null, agree: async (view, request) => { asked.push({ seat: view.seat, request }); return answer; } };
    const { session, lines } = setup(fake, { players: { Blue: chooser, Yellow: yellow } });
    await session.tick();
    assert.equal(asked.length, 1);
    assert.equal(asked[0].seat, 'Yellow', "Yellow's player answers with Yellow's own view");
    assert.equal(asked[0].request.from, 'Blue');
    assert.equal(asked[0].request.text, 'take their red 4');
    if (answer) {
      assert.ok(lines.includes('Yellow (Buddy, the Archaeologist) agreed to let Blue (Buddy, the Scientist) take their red 4.'), lines.join('\n'));
      assert.equal(fake.acts.at(-1).consent, 'yes');
      assert.ok(lines.includes('Blue (Buddy, the Scientist) takes a red 4 from Yellow.'));
    } else {
      assert.ok(lines.includes('Yellow (Buddy, the Archaeologist) said no, so Blue (Buddy, the Scientist) will choose again.'));
      assert.equal(fake.acts.length, 0, 'nothing happens after a no');
      await session.tick();
      const shareId = offered[0].find(id => !offered[1].includes(id));
      assert.ok(shareId, 'the refused action is not offered again');
      assert.equal(fake.acts.length, 1);
    }
  }
});

test('consent asked of a person: the table asks, and their yes or no decides', async () => {
  // In the Buddy window: yes Red.
  let fake = sharing({ Blue: 'buddy', Red: 'person' });
  let run = setup(fake, { players: { Blue: takes('Red') } });
  await run.session.tick();
  assert.ok(run.lines.includes('Blue (Buddy, the Scientist) asks Red (a person, the Mayor) to let it take their red 4. Answer with the buttons on the table, or type yes Red or no Red.'), run.lines.join('\n'));
  assert.equal(fake.controls.at(-1).command, 'ask');
  assert.equal(fake.acts.length, 0, 'nothing happens until the answer comes');
  await run.session.tick();
  assert.equal(fake.acts.length, 0);
  run.session.command('yes Red');
  await run.session.tick();
  await run.session.tick();
  assert.ok(run.lines.includes('Red said yes.'));
  assert.equal(fake.acts[0].consent, 'yes', 'the first act is the one Red agreed to');
  assert.equal(fake.acts.filter(act => act.consent).length, 1);
  assert.ok(run.lines.includes('Blue (Buddy, the Scientist) takes a red 4 from Red.'));

  // With the button on the table: no.
  fake = sharing({ Blue: 'buddy', Red: 'person' });
  run = setup(fake, { players: { Blue: takes('Red') } });
  await run.session.tick();
  fake.answerOnTable('Red', 'no');
  await run.session.tick();
  assert.ok(run.lines.includes('Red said no, so Blue (Buddy, the Scientist) will choose again.'));
  await run.session.tick();
  assert.equal(fake.controls.at(-1).command, 'withdraw');
  assert.equal(fake.acts.filter(act => act.consent).length, 0);
});

test('a decision that went stale while Buddy was thinking is dropped, and Buddy looks again', async () => {
  const fake = sharing({ Blue: 'buddy', Yellow: 'buddy' });
  let thinking = 0;
  const slow = {
    label: 'a slow player',
    choose: async view => {
      // Something changes on the table while Blue thinks, the first time only.
      if (thinking++ === 0) fake.engine.touch();
      return view.legalActions.find(action => action.type === 'end').id;
    },
    agree: async () => true,
  };
  const { session, lines } = setup(fake, { players: { Blue: slow } });
  const before = fake.public().revision;
  await session.tick();
  assert.equal(fake.acts.length, 0, 'the stale choice was never sent');
  assert.ok(lines.includes("Blue (Buddy, the Scientist)'s choice went out of date while Buddy was thinking, so it will look again."));
  await session.tick();
  assert.equal(fake.acts.length, 1);
  assert.equal(fake.acts[0].revision, before + 1, 'the act went with the fresh revision');
});

test('an unclear act is re-sent with the same request ID, and applied once', async () => {
  const fake = sharing({ Blue: 'buddy', Yellow: 'buddy' });
  const { session, lines, sent } = setup(fake, { players: { Blue: { label: 'x', choose: async view => view.legalActions.find(action => action.type === 'end').id, agree: async () => true } }, failFirstAct: true });
  await session.tick();
  await session.tick();
  const acts = sent.filter(request => request.op === 'act');
  assert.equal(acts.length, 2, 'sent twice');
  assert.equal(acts[0].requestId, acts[1].requestId, 'with the same request ID');
  assert.equal(fake.acts.length, 1, 'and done once');
  assert.equal(lines.filter(line => line === 'Blue (Buddy, the Scientist) ends the turn.').length, 1);
});

test('a pause stops every Buddy seat until resume', async () => {
  const fake = sharing({ Blue: 'buddy', Yellow: 'buddy' });
  const { session, lines, sent } = setup(fake);
  session.command('pause');
  assert.ok(lines.includes('Buddy paused every Buddy seat. Type resume to carry on.'));
  for (let i = 0; i < 3; i++) await session.tick();
  assert.equal(fake.acts.length, 0);
  assert.ok(!sent.some(request => request.op === 'view'), 'no seat is even asked');
  assert.equal(fake.controls[0].command, 'pause');
  session.command('resume');
  await session.tick();
  await session.tick();
  assert.ok(fake.acts.length >= 1);
});

test('seats are chosen before the start, and takeover, release and done go to the table', async () => {
  const fake = new FakeHorrified({ seats: { Red: 'person', Blue: 'buddy' }, monsters: ['dracula'], seed: 2 });
  const { session, lines } = setup(fake, { assign: { Green: 'buddy', Blue: 'buddy' } });
  await session.tick();
  assert.ok(lines.includes('Seats: Yellow empty, Blue Buddy (the Scientist), Orange empty, Pink empty, Green Buddy (the Explorer), Red person (the Mayor), Purple empty.'), lines.join('\n'));
  session.command('seat Orange buddy');
  await session.tick();
  assert.equal(fake.assign.Orange, 'buddy');
  session.command('seat Plaid buddy');
  assert.match(lines.at(-1), /^Plaid is not a seat at this table\. Seats: /);
  session.command('seat Orange robot');
  assert.equal(lines.at(-1), 'Say person, buddy or empty, for example seat Blue buddy.');
  session.command('start');
  await session.tick();
  session.command('seat Orange empty');
  assert.equal(lines.at(-1), 'Seats are fixed once the game has started. Use takeover or release to swap a Buddy seat with the person at the computer.');
  session.command('takeover Green');
  session.command('release Green');
  await session.tick();
  assert.deepEqual(fake.controls.filter(c => ['takeover', 'release'].includes(c.command)).map(c => [c.command, c.seat]), [['takeover', 'Green'], ['release', 'Green']]);
  assert.ok(lines.includes('The table accepted takeover for Green.'));
  session.command('seats');
  assert.match(lines.at(-1), /^Seats: .*Green Buddy \(the Explorer\)/);
  session.command('dance');
  assert.equal(lines.at(-1), 'Commands: start, seats, seat <colour> <person|buddy|empty>, takeover <colour>, release <colour>, yes <colour>, no <colour>, done, pause, resume, status, memory, stop.');
});

test('--seats is read as colour=role pairs, with a Buddy seat able to name its player', () => {
  assert.deepEqual(parseSeats('Red=person, blue=Buddy,Green=buddy:rules,Orange=empty', ['Red', 'Blue', 'Green', 'Orange']),
    { assign: { Red: 'person', Blue: 'buddy', Green: 'buddy', Orange: 'empty' }, players: { Green: 'rules' } });
  assert.throws(() => parseSeats('Red=robot'), /"Red=robot" is not a seat\. Write each as Colour=person, Colour=buddy or Colour=empty, for example Red=person,Blue=buddy\./);
  assert.throws(() => parseSeats('Plaid=person', ['Red']), /Plaid is not a seat colour\. The colours are Red\./);
});

test("Buddy's own pause stops every seat even when the table itself is still running", async () => {
  const fake = sharing({ Blue: 'buddy', Yellow: 'buddy' });
  const { session, sent } = setup(fake);
  session.pause();
  for (let i = 0; i < 3; i++) await session.tick();
  assert.equal(fake.public().status, 'running');
  assert.equal(fake.acts.length, 0);
  assert.ok(!sent.some(request => request.op === 'view'));
  session.resume();
  await session.tick();
  assert.equal(fake.acts.length, 1);
});
