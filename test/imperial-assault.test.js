import assert from 'node:assert/strict';
import test from 'node:test';
import {
  campaignHook, chooseImperialStub, chooseRebelScripted, describeImperialAssaultPublic, imperialAssaultAdapter, parseFact,
  validateImperialAssaultPublic, validateImperialAssaultSeatView,
} from '../src/imperial-assault.js';
import { MultiSeatSession } from '../src/multi-seat.js';
import { RealImperialAssault } from './real-imperial-assault.mjs';

// Imperial Assault on protocol version 2 against the real table agent (tts/imperial-assault/agent-files.json) on the
// fake table (test/fake-imperial-assault.lua): Black is Buddy, the Empire and games master; Rebel seats are people
// (or, for the wiring tests, Buddies with a plain scripted Rebel).
const secrets = ['E-Web', 'reserve', 'picks one response', 'reseal', 'Every terminal now has 7'];
const secretFree = (text, label) => { for (const secret of secrets) assert.ok(!text.includes(secret), `${label} gives away ${secret}: ${text}`); };

async function setup({ assign, campaign, seed = 4, failFirstAct = false } = {}) {
  const real = await RealImperialAssault.create();
  const lines = [];
  const records = [];
  const sent = [];
  const seen = [];
  let dropped = !failFirstAct;
  const client = {
    call: async request => {
      sent.push(request);
      const reply = real.handle({ ...request, protocol: 2 });
      if (request.op === 'act' && !dropped) {
        dropped = true;
        throw Error('timed out');
      }
      return reply;
    },
  };
  const imperial = { label: 'the first-choice Imperial player', choose: async view => { seen.push(view.seat); return chooseImperialStub(view); }, agree: async () => true };
  const rebel = { label: 'a scripted Rebel', choose: async view => { seen.push(view.seat); return chooseRebelScripted(view); }, agree: async () => true };
  const hook = campaignHook(campaign, { log: line => lines.push(line) });
  let session;
  const record = entry => {
    records.push(entry);
    if (entry.type === 'finish' && hook.once(entry.matchId)) {
      hook.afterMission(entry.result).then(stage => { if (stage) session.queue('campaign', stage); });
    }
  };
  session = new MultiSeatSession(client, imperialAssaultAdapter, {
    playerFor: colour => colour === 'Black' ? imperial : rebel, log: line => lines.push(line), record, assign, options: { seed },
    onView: view => hook.view(view),
  });
  return { real, session, lines, records, sent, seen };
}

test('the public and seat views are whitelisted, and Black alone gets the Empire\'s secrets', async () => {
  const real = await RealImperialAssault.create();
  real.handle({ op: 'seats', protocol: 2, assign: { Blue: 'person', Red: 'person' } });
  assert.equal(real.handle({ op: 'control', protocol: 2, requestId: 's1', command: 'start', seed: 2 }).result, 'applied');
  const pub = validateImperialAssaultPublic(real.public());
  assert.equal(pub.game, 'imperial-assault');
  assert.equal(pub.missionInfo.name, 'Aftermath');
  assert.equal(pub.state.figures.length, 7);
  assert.equal(pub.state.objects.filter(o => o.kind === 'terminal').length, 4);
  assert.deepEqual(pub.waitingFor.map(w => w.kind), ['turn', 'turn']);
  secretFree(JSON.stringify(pub), 'the public view');
  const blue = validateImperialAssaultSeatView(real.view('Blue'), 'Blue');
  assert.deepEqual(blue.you, {});
  assert.equal(blue.legalActions[0].figure, 'fenn');
  secretFree(JSON.stringify(blue), 'Blue\'s view');
  const black = validateImperialAssaultSeatView(real.view('Black'), 'Black');
  assert.equal(black.you.reserved.length, 3);
  assert.ok(black.you.reserved.some(r => r.name === 'E-Web Engineer'));
  // A Rebel view that carried secrets anyway would have them dropped.
  const leaky = validateImperialAssaultSeatView({ ...real.view('Blue'), you: { reserved: [{ unit: 'eweb', name: 'E-Web Engineer' }] } }, 'Blue');
  assert.deepEqual(leaky.you, {});
  assert.throws(() => validateImperialAssaultSeatView(real.view('Blue'), 'Red'), /Invalid table view/);
  assert.throws(() => validateImperialAssaultPublic({ ...real.public(), game: 'horrified' }), /Invalid table view/);
  assert.throws(() => validateImperialAssaultPublic({ ...real.public(), waitingFor: [{ seat: 'Teal', kind: 'turn' }] }), /Invalid table view/);
  assert.throws(() => validateImperialAssaultPublic({ ...real.public(), state: { ...real.public().state, threat: 99 } }), /Invalid table view/);
  assert.match(describeImperialAssaultPublic(pub), /^Aftermath, round 1\. Threat 0, threat level 2\. Terminals left: 4 of 4\./);
});

test('the Imperial stub plays the suggested choice when there is one, else the first; the scripted Rebel goes for objects', () => {
  const view = { legalActions: [{ id: '1:1', type: 'move' }, { id: '1:2', type: 'attack' }, { id: '1:3', type: 'attackObject' }], suggested: '1:2' };
  assert.equal(chooseImperialStub(view), '1:2');
  assert.equal(chooseImperialStub({ ...view, suggested: 'gone' }), '1:1');
  assert.equal(chooseImperialStub({ legalActions: [], decision: { options: [{ id: '2:1' }] } }), '2:1');
  assert.equal(chooseImperialStub({ legalActions: [] }), null);
  assert.equal(chooseRebelScripted(view), '1:3');
  assert.deepEqual(parseFact('destroyed terminal-2'), { on: 'destroyed', object: 'terminal-2' });
  assert.deepEqual(parseFact('doorOpened atrium-door'), { on: 'doorOpened', door: 'atrium-door' });
  assert.throws(() => parseFact('nonsense'), /fact destroyed/);
});

test('a person plays Rebels on the table while Buddy runs the Empire, and the Buddy window gives nothing away', async () => {
  const { real, session, lines, records, seen, sent } = await setup({ assign: { Blue: 'person', Red: 'person' }, failFirstAct: true });
  await session.tick();
  assert.ok(lines.some(l => l.startsWith('Aftermath has not started yet.')), lines.join('\n'));
  session.command('start');
  await session.tick();
  assert.ok(lines.some(l => l.includes('Aftermath begins')), lines.join('\n'));
  assert.ok(lines.some(l => l.includes('Black (Buddy, the Empire) will use the first-choice Imperial player')));
  // The people play their heroes with the board's buttons and Done, until the Empire has had turns of its own.
  for (let i = 0; i < 160 && real.public().round < 2; i++) {
    const pub = real.public();
    const person = pub.waitingFor.find(w => w.seat !== 'Black');
    if (person) {
      const buttons = real.buttons().filter(b => b.id?.startsWith(`${person.seat}|`));
      const activate = buttons.find(b => b.label.startsWith('Activate'));
      if (activate) real.press(person.seat, activate.label);
      else session.command(`done ${person.seat}`);
    }
    await session.tick();
  }
  assert.ok(real.public().round >= 2, 'round 2 reached');
  assert.ok(seen.every(seat => seat === 'Black'), 'only Black is asked by Buddy');
  assert.ok(!sent.some(r => r.op === 'view' && r.seat !== 'Black'), 'Buddy reads only Black\'s view');
  assert.ok(lines.some(l => l.startsWith('Black (Buddy, the Empire) ')), 'the Empire\'s moves are said');
  assert.ok(lines.some(l => l.includes('Round 1 is over.')));
  assert.ok(lines.some(l => l.startsWith("It's Blue")) || lines.some(l => l.includes('Blue')), 'people are told when it is their turn');
  for (const l of lines) secretFree(l, 'the Buddy window');
  for (const r of records) secretFree(JSON.stringify(r), 'the history');
  assert.ok(records.some(r => r.type === 'act' && r.seat === 'Black' && r.game === 'imperial-assault'));
  // The act lost on the way back was sent again with the same request ID, not as a new move.
  const acts = sent.filter(r => r.op === 'act');
  assert.equal(acts[0].requestId, acts[1].requestId);
});

test('Fortified: the Empire chooses where the E-Web deploys, and only Black is asked', async () => {
  const { real, session, lines } = await setup({ assign: { Blue: 'person', Red: 'person' } });
  await session.tick();
  session.command('start');
  await session.tick();
  real.place('fenn', 6, 6);
  real.press('Blue', 'Activate Fenn');
  real.press('Blue', 'opens the Atrium door');
  const pub = validateImperialAssaultPublic(real.public());
  assert.deepEqual(pub.waitingFor, [{ seat: 'Black', kind: 'decision' }]);
  assert.equal(pub.note, 'The Empire is choosing.');
  await session.tick();
  await session.tick();
  assert.ok(lines.some(l => l.includes('reserves arrive')));
  assert.ok(lines.some(l => /deploys E-Web Engineer at the yellow \d point, focused/.test(l)), lines.join('\n'));
  assert.equal(validateImperialAssaultPublic(real.public()).waitingFor[0].seat, 'Blue', 'back to Fenn');
});

test('Buddy Rebels and the Buddy Empire play Aftermath to its end; the campaign hook asks the Rebels on the table', async () => {
  const stages = [];
  const answers = [];
  const campaign = {
    afterMission: async result => { stages.push(result); return { id: 'after-aftermath', prompt: 'Spend the Rebels\' credits?', choices: [{ id: 'buy', label: 'Buy a weapon' }, { id: 'save', label: 'Save them' }] }; },
    answered: async answer => { answers.push(answer); },
  };
  const { real, session, lines, records } = await setup({ assign: { Blue: 'buddy', Red: 'buddy', Green: 'person' }, campaign, seed: 9 });
  await session.tick();
  session.command('start');
  await session.tick();
  assert.equal(real.public().phase, 'playing');
  for (let i = 0; i < 2500 && real.public().phase === 'playing'; i++) {
    const pub = real.public();
    // Green is a person: they end each activation with Done.
    const green = pub.waitingFor.find(w => w.seat === 'Green');
    if (green) {
      const activate = real.buttons().find(b => b.id?.startsWith('Green|') && b.label.startsWith('Activate'));
      if (activate) real.press('Green', activate.label);
      else session.command('done Green');
    }
    await session.tick();
  }
  await session.tick();
  const done = validateImperialAssaultPublic(real.public());
  assert.equal(done.phase, 'finished');
  assert.ok(['rebels', 'empire'].includes(done.winner));
  const finish = records.find(r => r.type === 'finish');
  assert.ok(finish, 'the finish is recorded');
  assert.equal(finish.result.mission, 'aftermath');
  assert.ok(lines.some(l => /^Aftermath is over: the (Rebels|Empire) won\.$/.test(l)), lines.join('\n'));
  // The campaign hook heard the result and put its question on the table for the person.
  await session.tick();
  await session.tick();
  assert.equal(stages.length, 1);
  assert.equal(stages[0].winner, done.winner);
  const asked = validateImperialAssaultPublic(real.public());
  assert.equal(asked.campaign.prompt, 'Spend the Rebels\' credits?');
  assert.deepEqual(asked.waitingFor, [{ seat: 'Green', kind: 'campaign' }]);
  await session.tick();
  assert.ok(lines.some(l => l.includes('type answer Green')), lines.join('\n'));
  session.command('answer Green 2');
  await session.tick();
  await session.tick();
  assert.deepEqual(answers, [{ stage: 'after-aftermath', choice: 'save', label: 'Save them' }]);
});

test('a broken campaign hook never stops the table loop', async () => {
  const hook = campaignHook({ afterMission: async () => { throw Error('no'); }, answered: async () => { throw Error('no'); } }, { log: () => {} });
  assert.equal(await hook.afterMission({}), null);
  await hook.view({ matchId: 'm', campaign: { id: 's', answer: 1, choices: [{ option: 1, id: 'a', label: 'A' }] } });
  assert.equal(await campaignHook(null).afterMission({}), null);
});
