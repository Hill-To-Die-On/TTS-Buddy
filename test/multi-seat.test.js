import assert from 'node:assert/strict';
import test from 'node:test';
import { chooseHorrifiedRules, defaultHorrifiedSettings, horrifiedAdapter, validateHorrifiedSeatView } from '../src/horrified.js';
import { MultiSeatSession, multiSeatCommands, parseMonsters, parseSeats } from '../src/multi-seat.js';
import { blockAfter, hasBlankBefore, tooLong } from './console-lines.js';
import { RealHorrified } from './real-horrified.mjs';

// Protocol version 2 end to end against the real Horrified table agent (tts/horrified/agent-files.json) on the Lua
// session's fake table (docs/multi-seat.md, "Done means").
async function setup({ assign, players = {}, monsters = ['dracula', 'creature'], seed = 7, failFirstAct = false } = {}) {
  const real = await RealHorrified.create();
  const lines = [];
  const records = [];
  const seen = [];
  const sent = [];
  const learned = [];
  let dropped = !failFirstAct;
  const client = {
    call: async request => {
      sent.push(request);
      const reply = real.handle({ ...request, protocol: 2 });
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
      seen.push({ colour, seat: view.seat });
      return chooseHorrifiedRules(view, defaultHorrifiedSettings, options);
    },
    agree: async () => true,
  });
  const session = new MultiSeatSession(client, horrifiedAdapter, {
    playerFor: colour => players[colour] ?? rules(colour), log: line => lines.push(line), record: entry => records.push(entry),
    assign, options: { monsters, seed }, onLearned: items => learned.push(items),
  });
  return { real, session, lines, records, seen, sent, learned };
}

async function started(options) {
  const run = await setup(options);
  await run.session.tick();
  run.session.command('start');
  await run.session.tick();
  return run;
}

const nodeViews = sent => sent.filter(request => request.op === 'view').map(request => request.seat);

// The person at Red plays on the table with their seat's buttons: a move or two, then done in the Buddy window.
function personTurn(real, session, state) {
  const pub = real.public();
  // The table may ask Red to choose (block when hit) or agree: Red clicks the first button.
  const asked = pub.waitingFor.find(wait => wait.seat === 'Red' && (wait.kind === 'decision' || wait.kind === 'consent'));
  if (asked) {
    real.click('Red', asked.kind === 'decision' ? 'Red|opt:1' : 'Red|yes');
    return;
  }
  if (pub.turn?.seat !== 'Red' || !pub.waitingFor.some(wait => wait.seat === 'Red' && wait.kind === 'turn')) return;
  if (state.moves < 2) {
    state.moves++;
    const view = validateHorrifiedSeatView(real.view('Red'), 'Red');
    const plain = view.legalActions.filter(action => !action.needsConsentFrom && action.type !== 'perk' && action.type !== 'end' && action.type !== 'pass');
    const id = plain.length ? chooseHorrifiedRules({ ...view, legalActions: plain }) : null;
    const n = view.legalActions.findIndex(action => action.id === id) + 1;
    if (n > 0) real.click('Red', `Red|a:${n}`);
    return;
  }
  state.moves = 0;
  session.command('done');
}

test('three Buddy seats and one person play a whole game of Horrified against the real table agent', async () => {
  const { real, session, lines, records, seen, sent } = await setup({ assign: { Red: 'person', Yellow: 'buddy', Green: 'buddy', Blue: 'buddy' }, seed: 11 });
  await session.tick();
  // The seating moment is short lines under a heading, with a blank line before each.
  const seating = lines.indexOf('Horrified has not started yet.');
  assert.ok(seating > 0 && lines[seating - 1] === '', lines.join('\n'));
  assert.deepEqual(blockAfter(lines, 'Horrified has not started yet.'), ['Choose the seats on the table, or with seat <colour> <role>.', 'Type start when the seats are set.']);
  assert.ok(hasBlankBefore(lines, lines.lastIndexOf('Seats')), lines.join('\n'));
  assert.deepEqual(blockAfter(lines, 'Seats'), ['Red: person (the Mayor)', 'Yellow: Buddy (the Archaeologist)', 'Green: Buddy (the Explorer)', 'Blue: Buddy (the Scientist)',
    'Purple: empty', 'Pink: empty', 'Orange: empty'], lines.join('\n'));
  assert.deepEqual(tooLong(lines), []);
  session.command('start');
  const state = { moves: 0 };
  for (let i = 0; i < 4000 && real.public().phase !== 'finished'; i++) {
    await session.tick();
    personTurn(real, session, state);
  }
  await session.tick();
  const pub = real.public();
  assert.equal(pub.phase, 'finished', 'the game reached its end');
  assert.ok(lines.includes(horrifiedAdapter.finishLine(horrifiedAdapter.validatePublic(pub))), lines.slice(-5).join('\n'));
  assert.ok(lines.includes('The table accepted start.'));
  assert.ok(lines.includes('Blue (Buddy, the Scientist) will use the rules-based player.'));
  assert.ok(lines.some(line => /^It's Red \(a person, the Mayor\)'s turn\. Play it on the table, then type done\.$/.test(line)));
  for (const colour of ['Yellow', 'Green', 'Blue']) {
    assert.ok(lines.some(line => line.startsWith(`${colour} (Buddy, the `) && / (moves|picks up|guides|ends the turn|works on|defeats|gives|takes|goes straight)/.test(line)), `${colour} played`);
  }
  // Each Buddy player only ever saw its own seat's view, and Node never asked for the person's view.
  assert.ok(seen.length > 20);
  assert.ok(seen.every(entry => entry.colour === entry.seat), 'each player saw only its own seat');
  assert.ok(!nodeViews(sent).includes('Red'), "Node never asked for the person's view");
  const acts = sent.filter(request => request.op === 'act');
  assert.ok(acts.length > 10 && acts.every(act => act.seat !== 'Red' && act.protocol === undefined));
  assert.ok(sent.every(request => request.op !== 'act' || ['Yellow', 'Green', 'Blue'].includes(request.seat)));
  assert.equal(records.at(-1).type, 'finish');
  assert.ok(records.some(entry => entry.type === 'act' && entry.seat === 'Blue'));
  assert.ok(lines.every(line => !/—/.test(line)), 'no em dashes');
});

// Seed 7 deals Red a Taxi, which can move Yellow's Archaeologist: that needs Yellow's yes.
const chosenLabels = [];
const asksYellow = {
  label: 'a test player',
  choose: async view => {
    const action = view.legalActions.find(entry => entry.needsConsentFrom === 'Yellow') ?? view.legalActions.find(entry => entry.type === 'end');
    chosenLabels.push(action.label);
    return action.id;
  },
  agree: async () => true,
};

test('consent asked of a Buddy: the table waits, and its own player answers from its own view', async () => {
  for (const answer of [true, false]) {
    chosenLabels.length = 0;
    const asked = [];
    const yellow = { label: 'Yellow test player', choose: async view => chooseHorrifiedRules(view, defaultHorrifiedSettings, { optional: true }), agree: async (view, request) => { asked.push({ seat: view.seat, request }); return answer; } };
    const { real, session, lines, sent } = await started({ assign: { Red: 'buddy', Yellow: 'buddy', Green: 'buddy' }, players: { Red: asksYellow, Yellow: yellow } });
    for (let i = 0; i < 4 && !asked.length; i++) await session.tick();
    assert.ok(sent.some(request => request.op === 'act' && request.seat === 'Red'));
    assert.match(lines.find(line => /asks Yellow/.test(line)), /^Red \(Buddy, the Mayor\) asks Yellow \(Buddy, the Archaeologist\) to agree: taxi the Archaeologist to the .+\.$/);
    assert.equal(asked.length, 1);
    assert.equal(asked[0].seat, 'Yellow', "Yellow's player answers with Yellow's own view");
    assert.match(asked[0].request.text, /^Yellow, Red \(Buddy, the Mayor\) asks: Taxi the Archaeologist to the .+\. Do you agree\?$/);
    await session.tick();
    if (answer) {
      assert.ok(lines.includes('Yellow (Buddy, the Archaeologist) agreed.'), lines.join('\n'));
      assert.ok(lines.some(line => /^Yellow agrees\.$/.test(line)));
    } else {
      assert.ok(lines.includes('Yellow (Buddy, the Archaeologist) said no.'));
      assert.ok(lines.some(line => /^Yellow says no, so Red \(Buddy, the Mayor\) chooses again\.$/.test(line)));
      await session.tick();
      for (let i = 0; i < 3; i++) await session.tick();
      const later = sent.filter(request => request.op === 'act' && request.seat === 'Red');
      assert.ok(later.length >= 2, 'Red chose again');
      const refused = chosenLabels.at(-later.length);
      assert.ok(chosenLabels.slice(-later.length + 1).every(label => label !== refused), 'never the refused action again: ' + chosenLabels.join(' / '));
    }
  }
});

test('consent asked of a person: the table shows yes and no, and yes Red in the Buddy window answers', async () => {
  const { real, session, lines } = await started({ assign: { Red: 'buddy', Yellow: 'person', Green: 'buddy' }, players: { Red: asksYellow } });
  await session.tick();
  assert.match(lines.find(line => /asks Yellow/.test(line)), /^Red \(Buddy, the Mayor\) asks Yellow \(a person, the Archaeologist\) to agree: taxi the Archaeologist to the .+\. Answer with the buttons on the table, or type yes Yellow or no Yellow\.$/);
  await session.tick();
  assert.ok(lines.includes('Waiting for Yellow to say yes or no on the table, or type yes Yellow or no Yellow.'));
  const before = real.public().state.heroes.find(hero => hero.seat === 'Yellow').space;
  session.command('yes Yellow');
  await session.tick();
  assert.ok(lines.includes('The table accepted yes for Yellow.'));
  assert.notEqual(real.public().state.heroes.find(hero => hero.seat === 'Yellow').space, before, 'the Archaeologist took the ride');
});

test('a decision that went stale while Buddy was thinking is dropped, and Buddy looks again', async () => {
  let real;
  let thinking = 0;
  const slow = {
    label: 'a slow player',
    choose: async view => {
      // The table changes while Red thinks, the first time only.
      if (thinking++ === 0) {
        real.handle({ op: 'control', protocol: 2, requestId: 'p', command: 'pause' });
        real.handle({ op: 'control', protocol: 2, requestId: 'r', command: 'resume' });
      }
      return view.legalActions.find(action => action.type === 'end').id;
    },
    agree: async () => true,
  };
  const run = await started({ assign: { Red: 'buddy', Yellow: 'buddy' }, players: { Red: slow } });
  real = run.real;
  const acts = () => run.sent.filter(request => request.op === 'act' && request.seat === 'Red');
  for (let i = 0; i < 3 && !run.lines.some(line => /went out of date/.test(line)); i++) await run.session.tick();
  assert.ok(run.lines.includes("Red (Buddy, the Mayor)'s choice went out of date while Buddy was thinking, so it will look again."), run.lines.join('\n'));
  assert.equal(acts().length, 0, 'the stale choice was never sent');
  await run.session.tick();
  assert.equal(acts().length, 1);
  assert.ok(run.lines.includes('Red (Buddy, the Mayor) ends the turn.'));
});

test('an unclear act is re-sent with the same request ID, and done once', async () => {
  const ender = { label: 'x', choose: async view => view.legalActions.find(action => action.type === 'end')?.id ?? view.legalActions.find(action => action.type === 'pass')?.id, agree: async () => true };
  const { session, sent, lines } = await started({ assign: { Red: 'buddy', Yellow: 'buddy' }, players: { Red: ender, Yellow: ender }, failFirstAct: true });
  await session.tick();
  await session.tick();
  const acts = sent.filter(request => request.op === 'act');
  assert.ok(acts.length >= 2);
  assert.equal(acts[0].requestId, acts[1].requestId, 'the same request ID');
  assert.equal(lines.filter(line => line === 'Red (Buddy, the Mayor) ends the turn.').length, 1, 'and done once');
});

test("a pause stops every Buddy seat, even when only Buddy's own pause holds", async () => {
  const { real, session, lines, sent } = await started({ assign: { Red: 'buddy', Yellow: 'buddy' } });
  session.pause();
  const before = sent.length;
  for (let i = 0; i < 3; i++) await session.tick();
  assert.equal(real.public().status, 'running');
  assert.ok(!sent.slice(before).some(request => request.op === 'view' || request.op === 'act'), 'no seat is even asked');
  session.command('pause');
  assert.ok(lines.includes('Buddy paused every Buddy seat. Type resume to carry on.'));
  await session.tick();
  assert.equal(real.public().status, 'paused');
  session.command('resume');
  await session.tick();
  await session.tick();
  assert.ok(sent.slice(before).some(request => request.op === 'act'));
});

test('a Buddy that could play a Perk out of turn passes unless one is clearly good', async () => {
  const { real, session, sent } = await started({ assign: { Red: 'buddy', Yellow: 'buddy', Green: 'buddy' } });
  for (let i = 0; i < 4; i++) await session.tick();
  const passes = sent.filter(request => request.op === 'act' && request.seat !== 'Red');
  assert.ok(passes.length >= 1, 'the other seats answered their Perk turn');
  assert.ok(!real.public().waitingFor.some(wait => wait.kind === 'perk' && wait.seat === 'Yellow'), 'and the pass holds for this round');
});

test('seats are chosen before the start, and takeover, release, done, learn and answer go to the table', async () => {
  const { real, session, lines, learned } = await setup({ assign: { Red: 'person', Blue: 'buddy' }, monsters: ['mummy', 'wolfman'] });
  await session.tick();
  session.command('seat Green buddy');
  await session.tick();
  assert.deepEqual(blockAfter(lines, 'Seats'), ['Red: person (the Mayor)', 'Yellow: empty', 'Green: Buddy (the Explorer)', 'Blue: Buddy (the Scientist)',
    'Purple: empty', 'Pink: empty', 'Orange: empty'], lines.join('\n'));
  session.command('seat Plaid buddy');
  assert.ok(lines.includes('Plaid is not a seat at this table.'), lines.join('\n'));
  assert.equal(blockAfter(lines, 'Seats').length, 7, 'the seats follow it');
  session.command('seat Green robot');
  assert.equal(lines.at(-1), 'Say person, buddy or empty, for example seat Blue buddy.');
  session.command('start');
  await session.tick();
  assert.deepEqual(real.public().monsters, ['mummy', 'wolfman'], 'the Monsters from --monsters went with start, not the table preset');
  session.command('seat Green empty');
  assert.equal(lines.at(-1), 'Seats are fixed once the game has started. Use takeover or release to swap a Buddy seat with the person at the computer.');
  session.command('takeover Green');
  session.command('release Green');
  await session.tick();
  assert.ok(lines.includes('The table accepted takeover for Green.') && lines.includes('The table accepted release for Green.'), lines.join('\n'));
  // The table can't read most Item numbers; a person tells it, and Buddy keeps what it was told.
  const unknown = real.public().state.unknownItems[0];
  assert.ok(unknown, 'some Item numbers are unknown at the start');
  assert.ok(lines.some(line => line === `The table can't read the number on the ${unknown.name} (${unknown.colour}). Red can answer on the table, or type learn ${unknown.name} and the number.`), lines.join('\n'));
  session.command(`learn ${unknown.name} 4`);
  await session.tick();
  assert.ok(lines.includes(`The table accepted learn for the ${unknown.name}.`));
  assert.deepEqual(learned.at(-1)[unknown.name], { strength: 4, colour: unknown.colour, how: 'typed in the Buddy window by the person at the computer' });
  session.command('learn 4');
  assert.equal(lines.at(-1), 'Say the Item and the number on it, for example learn Bear Trap 4.');
  session.command('answer Red one');
  assert.equal(lines.at(-1), 'Say the number of the choice, for example answer Red 1.');
  session.command('done');
  await session.tick();
  assert.match(lines.find(line => /^The table (accepted|turned down) done for Red/.test(line)), /done for Red/);
  const before = lines.length;
  session.command('help');
  const helped = lines.slice(before);
  session.command('dance');
  assert.deepEqual(lines.slice(before + helped.length), helped, 'an unknown command shows the same help');
});

test('help lists every command in short grouped lines under a heading, after a blank line', async () => {
  const { session, lines } = await setup({ assign: { Red: 'person', Blue: 'buddy' } });
  await session.tick();
  const before = lines.length;
  session.command('help');
  const shown = lines.slice(before);
  assert.deepEqual(shown.slice(0, 2), ['', 'Commands']);
  assert.ok(shown.slice(2).every(line => line.startsWith('  ')), shown.join('\n'));
  assert.ok(shown.length >= 4, 'grouped, not one block of text');
  assert.deepEqual(tooLong(shown), []);
  for (const command of multiSeatCommands) assert.ok(shown.some(line => line.includes(command)), `help shows ${command}`);
  assert.ok(!shown.some(line => /^Commands: /.test(line)), 'not a single Commands: paragraph');
});

test('Item numbers Buddy remembers go to the table with the next start, and any it could not use are reported', async () => {
  const probe = await started({ assign: { Red: 'buddy', Yellow: 'buddy' } });
  const unknown = probe.real.public().state.unknownItems[0];
  const real = await RealHorrified.create();
  const sent = [];
  const lines = [];
  const remembered = {
    [unknown.name]: { strength: 5, colour: unknown.colour, how: 'told by Red at the table' },
    'Not An Item': { strength: 3, colour: 'red', how: 'told by Red at the table' },
  };
  const session = new MultiSeatSession({ call: async request => { sent.push(request); return real.handle({ ...request, protocol: 2 }); } }, horrifiedAdapter, {
    playerFor: () => ({ label: 'x', choose: async () => null, agree: async () => true }), assign: { Red: 'buddy', Yellow: 'buddy' },
    options: { monsters: ['dracula', 'creature'], seed: 7 }, remembered, log: line => lines.push(line),
  });
  session.pause();
  await session.tick();
  session.command('start');
  await session.tick();
  await session.tick();
  const start = sent.find(request => request.command === 'start');
  assert.deepEqual(start.learned, remembered, 'the remembered numbers went with start');
  assert.deepEqual(start.monsters, ['dracula', 'creature']);
  assert.equal(real.public().state.learnedItems[unknown.name].strength, 5, 'the table knew it from the start');
  assert.ok(!real.public().state.unknownItems.some(item => item.name === unknown.name), 'so it never asks about it');
  assert.ok(!sent.some(request => request.command === 'learn'), 'no separate learn was needed');
  assert.ok(lines.includes('The table accepted start, but could not use these remembered Item numbers: Not An Item (no such Item).'), lines.join('\n'));
});

test('--seats and --monsters are read plainly, with clear reasons for mistakes', () => {
  assert.deepEqual(parseSeats('Red=person, blue=Buddy,Green=buddy:rules,Orange=empty', ['Red', 'Blue', 'Green', 'Orange']),
    { assign: { Red: 'person', Blue: 'buddy', Green: 'buddy', Orange: 'empty' }, players: { Green: 'rules' } });
  assert.throws(() => parseSeats('Red=robot'), /"Red=robot" is not a seat\. Write each as Colour=person, Colour=buddy or Colour=empty, for example Red=person,Blue=buddy\./);
  assert.throws(() => parseSeats('Plaid=person', ['Red']), /Plaid is not a seat colour\. The colours are Red\./);
  const known = ['dracula', 'mummy', 'frankenstein', 'creature', 'wolfman', 'invisibleman'];
  assert.deepEqual(parseMonsters('Dracula, creature', known), ['dracula', 'creature']);
  assert.throws(() => parseMonsters('dracula,bigfoot', known), /bigfoot is not a Monster Buddy knows\. The Monsters are dracula, mummy, frankenstein, creature, wolfman, invisibleman\./);
  assert.throws(() => parseMonsters('dracula,dracula', known), /only be chosen once/);
  assert.throws(() => parseMonsters('', known), /Say which Monsters/);
});

test('a seat view Buddy can\'t read is said once, with the reason, until it reads again', async () => {
  const views = [{ bad: true }, { bad: true }, { bad: true }, { good: true }, { bad: true }];
  const lines = [];
  const client = { call: async request => request.op === 'view' ? views.shift() : { ok: true } };
  const adapter = {
    validateSeatView: raw => { if (raw.bad) throw Error("Invalid table view: an action of a kind Buddy doesn't know (teleport)"); return raw; },
  };
  const session = new MultiSeatSession(client, adapter, { playerFor: () => null, log: line => lines.push(line) });
  for (let i = 0; i < 3; i++) {
    assert.equal(await session.seatView('Blue'), null);
    session.unreadable = false; // a public view read fine in between, as each poll does
  }
  assert.deepEqual(lines, ["The table sent a view for Blue that Buddy could not read (an action of a kind Buddy doesn't know (teleport)), so Buddy is taking no actions."]);
  assert.deepEqual(await session.seatView('Blue'), { good: true });
  await session.seatView('Blue');
  assert.equal(lines.length, 2, 'said again once it had read in between');
});

test('a new match on the same table doesn\'t replay what the window has already said; a restarted table agent does', async () => {
  const lines = [];
  const session = new MultiSeatSession({ call: async () => ({ ok: true }) }, { label: () => '' }, { playerFor: () => null, log: line => lines.push(line) });
  const view = (matchId, seqs) => ({ matchId, phase: 'playing', status: 'running', waitingFor: [], seats: [], state: null,
    announcements: seqs.map(seq => ({ seq, text: `line ${seq}` })) });
  session.observe(view('setup', [1, 2, 3]));
  // start (and continue) begin a new match: the table still holds the earlier lines, numbered on from them.
  session.observe(view('aftermath', [1, 2, 3, 4, 5]));
  assert.deepEqual(lines, ['line 1', 'line 2', 'line 3', 'line 4', 'line 5']);
  // A table agent installed afresh numbers its lines from the start again: those are new.
  session.observe(view('fresh', [1, 2]));
  assert.deepEqual(lines.slice(5), ['line 1', 'line 2']);
});

test('a table reply too large to read is said once, with what it was for', async () => {
  const lines = [];
  const client = { call: async () => { throw Error('Table reply too large (over 65536 bytes)'); } };
  const session = new MultiSeatSession(client, { validateSeatView: raw => raw }, { playerFor: () => null, log: line => lines.push(line) });
  for (let i = 0; i < 3; i++) assert.equal(await session.seatView('Black'), null);
  assert.deepEqual(lines, ["The table's reply to Black's view was too large for Buddy to read (over 65536 bytes), so Buddy is taking no actions. Please tell the developers."]);
});
