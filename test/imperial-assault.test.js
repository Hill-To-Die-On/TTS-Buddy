import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { loadCampaign } from '../src/ia-campaign.js';
import {
  campaignKeeper, chooseImperial, chooseRebelScripted, chooseSuggested, describeImperialAssaultAction, describeImperialAssaultPublic, imperialAssaultAdapter, imperialQuestion,
  missionSource, parseFact, validateImperialAssaultPublic, validateImperialAssaultSeatView,
} from '../src/imperial-assault.js';
import { MultiSeatSession } from '../src/multi-seat.js';
import { RealImperialAssault } from './real-imperial-assault.mjs';

// Imperial Assault on protocol version 2 against the real table agent (tts/imperial-assault/agent-files.json) on the
// fake table (test/fake-imperial-assault.lua). Black is Buddy, the Empire and games master, playing Buddy's Imperial
// player's picks; a Rebel seat may be a person or Buddy's Rebel teammate.
const secrets = ['E-Web', 'reserve', 'picks one response', 'reseal', 'Every terminal now has 7', 'agendaHand', 'sideDeck'];
const secretFree = (text, label) => { for (const secret of secrets) assert.ok(!text.includes(secret), `${label} gives away ${secret}: ${text.slice(0, 300)}`); };

async function setup({ assign, seed = 4, failFirstAct = false, options = {}, pick = null, group = null, home = null, table = {} } = {}) {
  const real = await RealImperialAssault.create(table);
  const lines = [];
  const records = [];
  const sent = [];
  const seen = [];
  const installs = [];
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
    install: async source => { installs.push(source); real.run(source); },
  };
  const imperial = { label: "Buddy's Imperial player", choose: async view => { seen.push(view); return chooseImperial(view, pick); }, agree: async () => true };
  const rebel = { label: "Buddy's Rebel teammate", choose: async view => { seen.push(view); return chooseSuggested(view); }, agree: async () => true };
  const keeper = campaignKeeper({ client, group, home, log: line => lines.push(line) });
  const session = new MultiSeatSession(client, imperialAssaultAdapter, {
    playerFor: colour => colour === 'Black' ? imperial : rebel, log: line => lines.push(line), record: entry => records.push(entry), assign,
    options: { seed, ...options }, onView: view => keeper.view(view),
  });
  keeper.attach(session);
  return { real, session, lines, records, sent, seen, installs };
}
const started = async options => {
  const run = await setup(options);
  await run.session.tick();
  run.session.command('start');
  await run.session.tick();
  return run;
};

test('the public and seat views are whitelisted, and Black alone gets the Empire\'s secrets', async () => {
  const real = await RealImperialAssault.create();
  real.handle({ op: 'seats', protocol: 2, assign: { Blue: 'person', Red: 'person' } });
  assert.equal(real.handle({ op: 'control', protocol: 2, requestId: 's1', command: 'start', seed: 2 }).result, 'applied');
  const pub = validateImperialAssaultPublic(real.public());
  assert.equal(pub.missionInfo.name, 'Aftermath');
  assert.equal(pub.state.figures.length, 7, 'terminals are objects, not figures');
  assert.equal(pub.state.objects.filter(o => o.kind === 'terminal').length, 4);
  assert.deepEqual(pub.waitingFor.map(w => w.kind), ['turn', 'turn']);
  secretFree(JSON.stringify(pub), 'the public view');
  const blue = validateImperialAssaultSeatView(real.view('Blue'), 'Blue');
  assert.deepEqual(blue.you, {}); assert.equal(blue.question, null);
  const black = validateImperialAssaultSeatView(real.view('Black'), 'Black');
  assert.equal(black.you.reserved.length, 3);
  // A Rebel view that carried secrets anyway would have them dropped.
  const leaky = validateImperialAssaultSeatView({ ...real.view('Blue'), you: { reserved: [{ unit: 'eweb', name: 'E-Web Engineer' }], record: '{}' },
    question: { kind: 'stage', text: 'x', options: [], answer: 'A' } }, 'Blue');
  assert.deepEqual(leaky.you, {}); assert.equal(leaky.question, null);
  assert.throws(() => validateImperialAssaultSeatView(real.view('Blue'), 'Red'), /Invalid table view/);
  assert.throws(() => validateImperialAssaultPublic({ ...real.public(), waitingFor: [{ seat: 'Teal', kind: 'turn' }] }), /Invalid table view/);
  assert.match(describeImperialAssaultPublic(pub), /^Aftermath, round 1\. Threat 0, threat level 2\. Terminals left: 4 of 4\./);
});

test('a hero\'s class card choices read in its seat view (the overnight run\'s Tactical Movement)', async () => {
  const real = await RealImperialAssault.create();
  real.handle({ op: 'seats', protocol: 2, assign: { Blue: 'person', Red: 'person' } });
  assert.equal(real.handle({ op: 'control', protocol: 2, requestId: 's1', command: 'start', seed: 2, heroes: { Blue: 'fenn', Red: 'gaarkhan' } }).result, 'applied');
  // Fenn holds Tactical Movement and Gaarkhan Wookiee Fortitude, as heroes do after a campaign stage.
  real.run("local s = TTSBuddy.imperialAssault.play.s; s.figures.fenn.cards = {tacticalMovement=true}; s.figures.gaarkhan.cards = {wookieeFortitude=true}; s.figures.gaarkhan.damage = 2");
  const activate = validateImperialAssaultSeatView(real.view('Blue'), 'Blue').legalActions.findIndex(a => a.type === 'activate' && /Fenn/.test(a.label));
  assert.equal(real.handle({ op: 'control', protocol: 2, requestId: 'a1', command: 'answer', seat: 'Blue', option: activate + 1 }).result, 'applied');
  const blue = validateImperialAssaultSeatView(real.view('Blue'), 'Blue');
  const card = blue.legalActions.find(a => a.type === 'card');
  assert.ok(card, `Tactical Movement is offered: ${blue.legalActions.map(a => a.type).join(', ')}`);
  assert.equal(card.card, 'tacticalMovement');
  // Every kind of choice the tactics make is one Node reads, and a card's option may be a word (Wookiee Fortitude's heal).
  for (const type of ['card', 'choose', 'push', 'place']) {
    assert.equal(validateImperialAssaultSeatView({ ...real.view('Blue'), legalActions: [{ id: 'x:1', type, label: type, card: 'wookieeFortitude', option: 'heal' }] }, 'Blue').legalActions[0].type, type);
  }
  // A view that can't be read says why.
  assert.throws(() => validateImperialAssaultSeatView({ ...real.view('Blue'), legalActions: [{ id: 'x:1', type: 'teleport', label: 'x' }] }, 'Blue'), /an action of a kind Buddy doesn't know \(teleport\)/);
});

test('Black plays its player\'s pick, and puts a bigger choice to a stronger model, never off the list', async () => {
  const view = { legalActions: [{ id: '1:1', type: 'move' }, { id: '1:2', type: 'attack' }], suggested: '1:2' };
  assert.equal(chooseSuggested(view), '1:2');
  assert.equal(chooseSuggested({ ...view, suggested: 'gone' }), '1:1');
  assert.equal(chooseRebelScripted(view), '1:2');
  const asked = { mission: 'aftermath', round: 2, missionInfo: { name: 'Aftermath', goals: ['Round 6 ends: the Empire wins.'] }, state: { threat: 4 },
    legalActions: [{ id: '5:1', type: 'decide' }, { id: '5:2', type: 'decide' }], suggested: '5:2',
    question: { kind: 'deployPoint', text: 'Where should eweb deploy?', options: [{ letter: 'A', text: 'Deploy at yellow 1' }, { letter: 'B', text: 'Deploy at yellow 2' }], answer: 'B' } };
  const q = imperialQuestion(asked);
  assert.deepEqual(q.letters, ['A', 'B']);
  assert.match(q.prompt, /Buddy's rules-based player would choose B/);
  assert.match(q.prompt, /A: Deploy at yellow 1/);
  assert.match(q.prompt, /Keep the Empire's secrets/, 'the assistant is asked to keep them');
  assert.equal(await chooseImperial(asked, async () => 'A'), '5:1', 'the model\'s letter');
  assert.equal(await chooseImperial(asked, async () => 'Z'), '5:2', 'an answer off the list keeps the rules-based one');
  assert.equal(await chooseImperial(asked, async () => { throw Error('busy'); }), '5:2');
  assert.equal(await chooseImperial(asked, null), '5:2', 'with no model, the suggestion');
  assert.deepEqual(parseFact('destroyed terminal-2'), { on: 'destroyed', object: 'terminal-2' });
  // Between missions the class cards of the Empire are named (open information); an agenda card is not.
  const black = { seat: 'Black' };
  assert.equal(describeImperialAssaultAction(black, { type: 'campaign', kind: 'classCard', label: 'Take the class card Imperial Discipline (1 XP)' }),
    'chooses: take the class card Imperial Discipline (1 XP)');
  assert.equal(describeImperialAssaultAction(black, { type: 'campaign', kind: 'agenda', label: 'Buy the agenda card Old Wounds (2 influence)' }), 'makes its choice between missions');
});

test('a person plays Rebels on the table while Buddy runs the Empire, and the Buddy window gives nothing away', async () => {
  const { real, session, lines, records, seen, sent } = await started({ assign: { Blue: 'person', Red: 'person' }, failFirstAct: true });
  assert.ok(lines.some(l => l.includes('Aftermath begins')), lines.join('\n'));
  for (let i = 0; i < 120 && !lines.some(l => l.startsWith('Black (Buddy, the Empire) activates')); i++) {
    const person = real.public().waitingFor.find(w => w.seat !== 'Black');
    if (person) {
      const activate = real.buttons().find(b => b.id?.startsWith(`${person.seat}|`) && b.label.startsWith('Activate'));
      if (activate) real.press(person.seat, activate.label);
      else session.command(`done ${person.seat}`);
    }
    await session.tick();
  }
  assert.ok(lines.some(l => l.startsWith('Black (Buddy, the Empire) activates')), lines.join('\n'));
  assert.ok(seen.every(v => v.seat === 'Black'), 'only Black is asked');
  assert.ok(seen.some(v => v.suggested), 'Black\'s view carries its player\'s pick');
  assert.ok(!sent.some(r => r.op === 'view' && r.seat !== 'Black'), 'Buddy reads only Black\'s view');
  for (const l of lines) secretFree(l, 'the Buddy window');
  for (const r of records) secretFree(JSON.stringify(r), 'the history');
  const acts = sent.filter(r => r.op === 'act');
  assert.equal(acts[0].requestId, acts[1].requestId, 'a lost reply is sent again with the same request ID');
});

test('a Rebel Buddy plays its own hero from its own view, and asks the person before it touches their hero', async () => {
  const { real, session, lines, sent } = await started({ assign: { Blue: 'person', Red: 'buddy' }, options: { heroes: { Red: 'gideon' } } });
  real.place('gideon', 2, 2);
  real.place('fenn', 3, 2);
  // Fenn has had its turn, so it is Gideon's; and a Rebel teammate that commands a friend whenever it can.
  real.run(`local p = TTSBuddy.imperialAssault.play; p.s.groups.fenn.used = p.s.groups.fenn.activations
    IARebel = {choose=function(rv) for _,c in ipairs(rv.legal) do if c.type=='special' and c.target=='fenn' then return c end end return IARebelBot.choose(rv) end}`);
  const seenRed = [];
  for (let i = 0; i < 40 && !lines.some(l => l.includes('to agree')); i++) {
    seenRed.push(JSON.stringify(real.view('Red')));
    await session.tick();
  }
  real.run('IARebel = nil');
  assert.ok(lines.some(l => /^Red \(Buddy, Gideon Argus\) asks Blue \(a person, Fenn Signis\) to agree: .*command on fenn signis/i.test(l)), lines.join('\n'));
  assert.ok(lines.some(l => l.includes('type yes Blue or no Blue')));
  assert.deepEqual(validateImperialAssaultPublic(real.public()).waitingFor, [{ seat: 'Blue', kind: 'consent' }]);
  session.command('no Blue');
  await session.tick();
  assert.ok(lines.some(l => l.includes('Blue says no, so Red (Buddy, Gideon Argus) chooses again.')), lines.join('\n'));
  assert.ok(sent.filter(r => r.op === 'view').every(r => r.seat === 'Red' || r.seat === 'Black'));
  for (const v of seenRed) secretFree(v, 'Red\'s view');
});

// Whatever Black's own view says the Empire keeps back (still in reserve, events to come, rules switched off, endings
// not yet revealed) appears nowhere a Rebel can read: the Buddy window, the history, the public view or a Rebel view.
// A mission with one of each is put on the table, so the list doesn't hang on Aftermath's own words.
const blackSecrets = (black, pub) => {
  // A unit kept in reserve is a secret only when none of its kind is on the map already.
  const onMap = name => pub.state.figures.some(f => f.name.startsWith(name));
  return [
    ...black.you.reserved.map(r => r.name).filter(name => !onMap(name)),
    ...black.you.events.filter(e => !e.fired).map(e => e.text),
    ...black.you.keptRules.map(r => r.text),
    ...black.you.keptEndings.map(e => e.text),
  ].filter(Boolean);
};
test('nothing Black\'s view keeps back reaches the Buddy window, the history or a Rebel', async () => {
  const run = await setup({ assign: { Blue: 'buddy', Red: 'buddy' }, seed: 9, options: { heroes: { Blue: 'fenn', Red: 'gaarkhan' } } });
  run.real.run(`local function deep(v) if type(v)~='table' then return v end local out = {} for k,x in pairs(v) do out[k] = deep(x) end return out end
    local m = deep(IAMissions.aftermath)
    m.rules[#m.rules+1] = {id='held-rule', active=false, text='Held rule: Imperial figures recover 2 damage at the start of each round.'}
    m.events[#m.events+1] = {id='held-event', when={on='endOfRound', round=99}, text='Held event: the hangar doors grind open.', effects={{kind='revealEnding', ending='held-end'}}}
    m.endings[#m.endings+1] = {id='held-end', winner='imperial', hidden=true, when={on='endOfRound', round=98}, text='Held ending: the Empire wins while the hangar holds.', effects={}}
    IAMissions.aftermath = m`);
  await run.session.tick();
  run.session.command('start');
  const rebelViews = [];
  for (let i = 0; i < 60; i++) {
    await run.session.tick();
    rebelViews.push(JSON.stringify(run.real.view('Blue')), JSON.stringify(run.real.view('Red')), JSON.stringify(run.real.public()));
  }
  const pub = validateImperialAssaultPublic(run.real.public());
  const secretsNow = blackSecrets(validateImperialAssaultSeatView(run.real.view('Black'), 'Black'), pub);
  assert.ok(secretsNow.some(s => s.startsWith('Held rule')) && secretsNow.some(s => s.startsWith('Held ending')) && secretsNow.some(s => s.startsWith('Held event')), secretsNow.join(' | '));
  const where = [...run.lines.map(l => ['the Buddy window', l]), ...run.records.map(r => ['the history', JSON.stringify(r)]), ...rebelViews.map(v => ['a Rebel view', v])];
  for (const [label, text] of where) for (const secret of secretsNow) assert.ok(!text.includes(secret), `${label} gives away "${secret}": ${text.slice(0, 200)}`);
  assert.ok(run.lines.some(l => l.includes('Aftermath begins')), run.lines.join('\n'));
});

test('the campaign: Buddy saves the play group\'s record and loads the next mission onto the table', async t => {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-ia-campaign-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const { real, session, lines, installs } = await started({ assign: { Blue: 'person', Red: 'buddy' }, options: { heroes: { Red: 'gaarkhan' }, campaign: { group: 'friday' } }, group: 'friday', home });
  assert.equal(real.public().phase, 'playing');
  await session.tick();
  const first = loadCampaign({ home, group: 'friday' });
  assert.ok(first, 'saved as soon as it began'); assert.equal(first.step, 'playing');
  for (const id of ['terminal-1', 'terminal-2', 'terminal-3', 'terminal-4']) session.queue('fact', { fact: { on: 'destroyed', object: id } });
  await session.tick();
  // Between missions: Buddy's Rebel and the Empire choose through the loop; the person closes each stage with Done.
  for (let i = 0; i < 120 && !installs.length; i++) {
    const pub = validateImperialAssaultPublic(real.public());
    const person = pub.waitingFor.find(w => w.seat === 'Blue');
    if (person?.kind === 'consent') session.command('yes Blue');
    else if (person && !pub.waitingFor.some(w => w.seat !== 'Blue')) {
      const list = JSON.parse(real.eval(`local out = {} for i,a in ipairs(IAAgent.legalFor(TTSBuddy.imperialAssault, 'Blue')) do out[i] = a.label end return Workshop.json.encode(Workshop.json.array(out))`));
      const n = Math.max(1, list.findIndex(l => /^(Done|Play )/.test(l)) + 1);
      session.command(`answer Blue ${n}`);
    }
    await session.tick();
  }
  assert.ok(installs.length, 'the next mission was sent to the table');
  assert.match(installs[0], /IAMissions\['[a-z-]+'\]/);
  await session.tick();
  await session.tick();
  const pub = validateImperialAssaultPublic(real.public());
  assert.equal(pub.phase, 'playing', pub.note);
  assert.notEqual(pub.mission, 'aftermath');
  const saved = loadCampaign({ home, group: 'friday' });
  assert.equal(saved.played[0].mission, 'aftermath'); assert.equal(saved.played[0].winner, 'rebel');
  assert.ok(lines.some(l => l.startsWith('Red (Buddy, Gaarkhan): Gaarkhan takes') || l.startsWith('Red (Buddy, Gaarkhan) asks')), 'the Rebel Buddy said what and why for its hero, or asked first');
  for (const l of lines) secretFree(l, 'the Buddy window');
  assert.ok(!lines.some(l => /agenda/i.test(l)), 'the Empire\'s purchases stay secret');
});

// The mod's own campaign setup, through the session loop as it runs at the table: Buddy says each step, a Rebel Buddy
// takes its hero, Black takes its class and builds its agenda deck, the person agrees the greens, and only then does
// the seating (and start) come.
test('Buddy guides the mod\'s own campaign setup and takes its part, before any start', async () => {
  const run = await setup({ assign: { Blue: 'person', Red: 'buddy' }, table: { modSetup: 'choosing', unused: false } });
  run.session.queue('options', { heroes: { Red: 'gaarkhan' }, campaign: { group: 'friday' } }, null);
  for (let i = 0; i < 6; i++) await run.session.tick();
  assert.ok(run.lines.some(l => l.startsWith('Setup: ')), run.lines.join('\n'));
  assert.ok(!run.lines.some(l => /has not started yet/.test(l)), 'no seating or start before the setup is done');
  assert.equal(run.real.eval("return tostring((IASetup.matAt(W.heroSheet['Gaarkhan'].pos)))"), 'Red', 'the Rebel Buddy put its hero on its organiser: ' + run.lines.join('\n'));
  run.real.run("W.drag('Jyn Odan', 'Blue')");
  for (let i = 0; i < 3; i++) await run.session.tick();
  assert.ok(run.lines.some(l => l.includes('Blue: press the button with Jyn Odan')), 'a person is reminded to press the button on their sheet');
  run.real.run("W.press('Jyn Odan', 'Blue')");
  for (let i = 0; i < 20 && !run.lines.some(l => /^Waiting for Blue to say yes or no/.test(l)); i++) await run.session.tick();
  assert.ok(run.lines.some(l => /^Waiting for Blue to say yes or no/.test(l)), run.lines.join('\n'));
  run.session.command('yes Blue');
  for (let i = 0; i < 6; i++) await run.session.tick();
  const pub = validateImperialAssaultPublic(run.real.public());
  assert.equal(pub.phase, 'seating', pub.note);
  // The organisers decided the seats: the window says start, not "choose the seats".
  assert.equal(pub.modSetup, true);
  assert.ok(run.lines.some(l => /^Aftermath is ready to start\.$/.test(l)), 'now the start line: ' + run.lines.join('\n'));
  assert.ok(!run.lines.some(l => /has not started yet|Type start when the seats are set/.test(l)), 'not the seating lines');
  for (const set of ['Imperial Industry', 'Agents of the Empire', 'Retaliation']) {
    for (const l of run.lines) assert.ok(!l.includes(set), `the Buddy window names an agenda set: ${l}`);
  }
});

// While the mod's setup waits on people (nothing changed, no Buddy seat to serve), Buddy polls less often: every request
// runs on TTS's main thread.
test('during the mod\'s setup, an idle table is polled every two seconds rather than every one', async () => {
  const run = await setup({ assign: { Blue: 'person', Red: 'person' }, table: { modSetup: 'choosing', unused: false } });
  const waits = [];
  await run.session.run({ pollMs: 1000, sleep: async ms => { waits.push(ms); if (waits.length >= 6) run.session.stopped = true; } });
  assert.equal(waits[0], 1000, 'the first poll after a change comes at the usual pace');
  assert.ok(waits.slice(-3).every(ms => ms === 2000), `then, once the seats have settled, every two seconds: ${waits.join(', ')}`);
  // People drag their heroes: the table changes, and the pace comes back.
  run.real.run("W.drag('Fenn Signis', 'Blue')");
  run.session.stopped = false;
  waits.length = 0;
  await run.session.run({ pollMs: 1000, sleep: async ms => { waits.push(ms); if (waits.length >= 1) run.session.stopped = true; } });
  assert.equal(waits[0], 1000, 'a change brings back the usual pace');
});

test('a mission\'s files are read for the table, and only Lua missions Buddy has', async () => {
  const source = await missionSource('a-new-threat');
  assert.match(source, /^do\n/);
  assert.match(source, /IAMap\.define/); assert.match(source, /IAMissions\['a-new-threat'\]/);
  await assert.rejects(() => missionSource('../secret'), /not a mission/);
});

test('the campaign keeper asks for Black\'s record only when it saves, so Black\'s other views stay small', async () => {
  const calls = [];
  const view = { campaign: { stage: 1, step: 'rebelUpgrade', played: [], credits: 0, influence: 0, current: null, heroes: [] }, matchId: 'm' };
  const client = { call: async request => { calls.push(request); return { ok: true }; } };
  const keeper = campaignKeeper({ client, group: 'g', home: 'nowhere', save: () => {}, log: () => {} });
  await keeper.view(view);
  assert.equal(calls.length, 1);
  assert.deepEqual({ op: calls[0].op, seat: calls[0].seat, record: calls[0].record }, { op: 'view', seat: 'Black', record: true });
});
