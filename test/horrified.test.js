import assert from 'node:assert/strict';
import test from 'node:test';
import {
  agreeHorrifiedRules, chooseHorrifiedModel, chooseHorrifiedRules, consentQuestion, defaultHorrifiedSettings, describeHorrifiedAction,
  describeHorrifiedPublic, horrifiedQuestion, scoreHorrifiedActions, seatLabel, validateHorrifiedPublic, validateHorrifiedSeatView,
} from '../src/horrified.js';
import { HorrifiedEngine } from './bench/horrified-engine.mjs';

// Horrified on protocol version 2 (docs/multi-seat.md and docs/notes/horrified-agent.md): the whitelisted views, the
// rules-based cooperative Buddy and the lettered question. Positions come from the real rules logic and the table
// agent's real legal actions, through the bench engine, in the agent's view shape.
const engine = new HorrifiedEngine();
const seats = [{ colour: 'Red' }, { colour: 'Blue' }, { colour: 'Yellow' }];
function game(position = {}) {
  engine.newGame({ seed: 5, seats, monsters: ['dracula', 'wolfman'], startItems: 0, ...position });
  return engine;
}
const seatView = colour => validateHorrifiedSeatView(engine.view(colour), colour);
const item = (colour, strength, place = 'Barn') => ({ name: `${colour} ${strength}`, colour, strength, place });
const pick = view => view.legalActions.find(action => action.id === chooseHorrifiedRules(view));

test('the public and seat views keep only the whitelisted fields, in the shape Buddy reasons about', () => {
  game({ heroItems: [[item('red', 4)], [], []] });
  const raw = engine.view('Red');
  raw.secret = 'dropped';
  raw.you = { hand: [1, 2] };
  raw.legalActions[0].hidden = 'dropped';
  raw.state.bagOrder = [3, 4];
  const view = validateHorrifiedSeatView(raw, 'Red');
  assert.equal(view.seat, 'Red');
  assert.deepEqual(view.you, {});
  assert.doesNotMatch(JSON.stringify(view), /dropped|bagOrder|"hand"/);
  assert.deepEqual(view.seats.map(seat => [seat.colour, seat.controller, seat.hero]), [['Red', 'buddy', 'mayor'], ['Blue', 'buddy', 'scientist'], ['Yellow', 'buddy', 'archaeologist']]);
  assert.deepEqual(view.turn, { seat: 'Red', step: 'hero', actionsLeft: 5 });
  assert.equal(view.phase, 'playing');
  assert.ok(view.legalActions.some(action => action.type === 'end' && action.label === 'End my Hero Phase'));
  // Items are kept once, by ID; Heroes and Monsters are lists; homes and the board come from the game pack.
  const red = view.state.heroes[0];
  assert.equal(view.state.items[String(red.items[0])].colour, 'red');
  assert.ok(view.state.monsters.some(monster => monster.name === 'dracula' && monster.space === 'Crypt'));
  assert.equal(validateHorrifiedPublic(engine.public()).state.map.paths.length, 23);
});

test("another Hero's number in an action becomes their seat's colour", () => {
  game({ at: { heroes: ['Barn', 'Barn', 'Docks'] }, heroItems: [[item('red', 4)], [item('blue', 2)], []] });
  const view = seatView('Red');
  const give = view.legalActions.find(action => action.type === 'share' && action.from === 'Red');
  const take = view.legalActions.find(action => action.type === 'share' && action.from === 'Blue');
  assert.deepEqual([give.to, take.to, take.needsConsentFrom], ['Blue', 'Red', 'Blue']);
  assert.equal(describeHorrifiedAction(view, take), 'takes a blue 2 from Blue');
});

test('a malformed view, or the view of another seat, is refused', () => {
  game();
  const good = () => engine.view('Red');
  const broken = [
    view => { view.protocol = 1; }, view => { view.game = 'flamme-rouge'; }, view => { view.revision = -1; }, view => { view.phase = 'setup'; },
    view => { view.seats[0].colour = 'Plaid'; }, view => { view.seats[0].controller = 'robot'; },
    view => { view.legalActions[0].type = 'cheat'; }, view => { view.legalActions[1].id = view.legalActions[0].id; },
    view => { view.state.items = { Barn: [{ id: 1, colour: 'green', place: 'Barn', strength: 2 }] }; }, view => { view.state.terror = 'high'; },
    view => { view.legalActions = Array.from({ length: 2001 }, (_, i) => ({ id: 'x' + i, type: 'end' })); },
    view => { view.legalActions[0] = { id: 'x', type: 'share', from: 9, to: 1, items: [] }; },
    view => { view.waitingFor = [{ seat: 'Red', kind: 'nap' }]; },
  ];
  for (const breakIt of broken) {
    const view = good();
    breakIt(view);
    assert.throws(() => validateHorrifiedSeatView(view, 'Red'), /Invalid table view/, breakIt.toString());
  }
  assert.throws(() => validateHorrifiedSeatView(engine.view('Blue'), 'Red'), /Invalid table view/, "Blue's view is not Red's");
});

test("the rules-based Buddy's numbers are named settings", () => {
  assert.ok(Object.isFrozen(defaultHorrifiedSettings));
  for (const name of ['defeat', 'advance', 'villagerHome', 'villagerStep', 'pickupPerItem', 'shareUseful', 'distanceDecay', 'dangerPenalty', 'endTurn', 'perkCost', 'dawnFromTerror', 'blockFromTerror', 'focusBonus']) {
    assert.equal(typeof defaultHorrifiedSettings[name], 'number', name);
  }
  assert.equal(agreeHorrifiedRules(), true, 'a teammate says yes by default');
  assert.equal(agreeHorrifiedRules({ ...defaultHorrifiedSettings, agree: false }), false);
});

test('it brings a Villager home when it can', () => {
  // The Mayor at the West Bridge with Maria, whose home is the Camp next door.
  game({ at: { heroes: ['West Bridge', 'Institute', 'Docks'], villagers: { Maria: 'West Bridge' } } });
  const chosen = pick(seatView('Red'));
  assert.ok((chosen.type === 'guide' && chosen.villager === 'Maria' && chosen.to === 'Camp') || (chosen.type === 'move' && chosen.to === 'Camp' && chosen.with?.includes('Maria')), JSON.stringify(chosen));
});

test('it guides a Villager in the next space home when it stands in their home', () => {
  // The Explorer is at the Camp; Maria, whose home is the Camp, waits at the West Bridge next door.
  engine.newGame({ seed: 5, seats: [{ colour: 'Green' }, { colour: 'Blue' }], monsters: ['dracula'], startItems: 0, at: { heroes: ['Camp', 'Institute'], villagers: { Maria: 'West Bridge' } } });
  const chosen = pick(validateHorrifiedSeatView(engine.view('Green'), 'Green'));
  assert.deepEqual([chosen.type, chosen.villager, chosen.to], ['guide', 'Maria', 'Camp']);
});

test('it walks a Villager nearer home, picks up Items, and works on a task it can do', () => {
  game({ at: { heroes: ['Theatre', 'Institute', 'Docks'], villagers: { Maria: 'Theatre' } } });
  assert.equal(pick(seatView('Red')).to, 'North Junction', 'one step nearer the Camp');

  game({ at: { heroes: ['Barn', 'Institute', 'Docks'] }, boardItems: { Barn: [item('red', 3), item('blue', 1)] } });
  assert.equal(pick(seatView('Red')).type, 'pickup');

  // Red 4 and red 3 in hand at a coffin: smash it.
  game({ at: { heroes: ['Cave', 'Institute', 'Docks'] }, heroItems: [[item('red', 4), item('red', 3)], [], []] });
  const chosen = pick(seatView('Red'));
  assert.deepEqual([chosen.type, chosen.monster], ['advance', 'dracula']);
});

test('defeating a Monster comes first, and with nothing worth doing it ends the turn', () => {
  game({ at: { heroes: ['Barn', 'Institute', 'Docks'] } });
  const view = seatView('Red');
  const withDefeat = { ...view, legalActions: [...view.legalActions, { id: 'x:defeat', type: 'defeat', monster: 'dracula', items: [], label: 'Defeat Dracula' }] };
  assert.equal(chooseHorrifiedRules(withDefeat), 'x:defeat');

  // Nobody to escort, nothing on the board, nothing in hand: ending the turn beats wandering.
  game({ at: { heroes: ['Barn', 'Institute', 'Docks'], villagers: {} }, monsters: ['dracula'] });
  assert.equal(pick(seatView('Red')).type, 'end');
});

test('it keeps away from a Monster unless it has business there', () => {
  game({ at: { heroes: ['Theatre', 'Institute', 'Docks'], villagers: { Fritz: 'Theatre' }, monsters: { dracula: 'Tower' } }, monsters: ['dracula'] });
  const scores = scoreHorrifiedActions(seatView('Red'));
  const tower = scores.find(entry => entry.action.type === 'move' && entry.action.to === 'Tower' && !entry.action.with?.length);
  const barn = scores.find(entry => entry.action.type === 'move' && entry.action.to === 'Barn' && !entry.action.with?.length);
  assert.ok(tower.score < barn.score, `${tower.score} < ${barn.score}`);
});

test('another settings value changes the choice', () => {
  game({ at: { heroes: ['Barn', 'Institute', 'Docks'], villagers: {} }, monsters: ['dracula'] });
  const eager = { ...defaultHorrifiedSettings, endTurn: -100 };
  assert.notEqual(seatView('Red').legalActions.find(action => action.id === chooseHorrifiedRules(seatView('Red'), eager)).type, 'end');
});

test('outside its turn it passes on its Perk unless playing one is clearly good', () => {
  game({ perkDeck: [10900, 10901, 10903, 10908] });
  const view = seatView('Blue');
  assert.equal(view.turn.seat, 'Red');
  assert.ok(view.legalActions.some(action => action.type === 'pass'));
  const id = chooseHorrifiedRules(view, defaultHorrifiedSettings, { optional: true });
  assert.equal(view.legalActions.find(action => action.id === id).type, 'pass', 'low Terror: no Break of Dawn yet');
});

test('it answers the table: yes to a teammate, and the two Monster Phase questions sensibly', () => {
  game({ heroItems: [[item('red', 1), item('red', 2)], [], []] });
  const base = seatView('Red');
  const ask = (kind, prompt, labels) => ({ ...base, decision: { kind, prompt, options: labels.map((label, i) => ({ id: `d:${i + 1}`, type: kind === 'consent' ? 'consent' : 'answer', ...(kind === 'consent' ? { answer: i ? 'no' : 'yes' } : { option: i + 1 }), label })) } });
  assert.equal(chooseHorrifiedRules(ask('consent', 'Red, Blue asks: Take the Torch from the Mayor. Do you agree?', ['Yes', 'No'])), 'd:1');
  const hit = ask('decision', 'The Mayor is hit 1 time. Discard Items to stay on the board?', ['Discard 1 of my weakest Items', 'Be defeated and keep my Items']);
  assert.equal(chooseHorrifiedRules(hit), 'd:1', 'blocking keeps the Terror down');
  assert.equal(chooseHorrifiedRules(hit, { ...defaultHorrifiedSettings, blockFromTerror: 5 }), 'd:2');
  const whom = ask('decision', 'Who does Dracula attack?', ['The Scientist', 'The Mayor']);
  assert.equal(chooseHorrifiedRules(whom), 'd:2', 'the Mayor holds Items to block with');
});

test('it only ever returns an offered action, over whole games of three Buddies', () => {
  for (const seed of [1, 2, 3]) {
    engine.newGame({ seed, seats, monsters: ['dracula', 'mummy', 'creature'] });
    for (let step = 0; step < 600 && engine.public().phase !== 'finished'; step++) {
      const seat = engine.public().waitingFor[0].seat;
      const view = seatView(seat);
      const id = chooseHorrifiedRules(view);
      assert.ok([...view.legalActions, ...(view.decision?.options ?? [])].some(action => action.id === id));
      assert.match(engine.act(seat, id), /^(applied|waiting)$/);
    }
    assert.equal(engine.public().phase, 'finished', `seed ${seed} finished`);
  }
});

test("the model question offers the best few options in the table's own words and maps the letter back", async () => {
  game({ at: { heroes: ['Theatre', 'Institute', 'Docks'], villagers: { Maria: 'Theatre' } }, boardItems: { Theatre: [item('yellow', 2)] } });
  const view = seatView('Red');
  const question = horrifiedQuestion(view);
  assert.equal(question.name, 'horrified_turn');
  assert.ok(question.letters.length >= 2 && question.letters.length <= 9);
  assert.match(question.prompt, /^You are Buddy, playing the Mayor at the Red seat in Horrified, a cooperative game\./);
  assert.match(question.prompt, /Maria at the Theatre \(home: the Camp\)/);
  assert.match(question.prompt, /\nA: /);
  assert.ok(question.prompt.includes('End my Hero Phase'), 'ending the turn is always an option');
  assert.doesNotMatch(question.prompt, /—/);
  assert.equal(await chooseHorrifiedModel(view, async () => 'A'), question.actions[0]);
  await assert.rejects(chooseHorrifiedModel(view, async () => 'Z'), /Invalid model response/);
  game({ perkDeck: [10900, 10901, 10903, 10908] });
  const blue = seatView('Blue');
  const optional = horrifiedQuestion(blue, defaultHorrifiedSettings, { optional: true });
  assert.equal(blue.legalActions.find(action => action.id === optional.actions.at(-1)).type, 'pass', 'outside its turn a seat may keep its Perk');
  assert.match(optional.prompt, /keep my Perk for now/);
});

test('labels and the status line name each seat, its controller and its Hero', () => {
  engine.newGame({ seed: 5, seats: [{ colour: 'Red', controller: 'person' }, { colour: 'Blue' }], monsters: ['dracula', 'wolfman'] });
  const view = validateHorrifiedPublic(engine.public());
  assert.equal(seatLabel(view, 'Blue'), 'Blue (Buddy, the Scientist)');
  assert.equal(seatLabel(view, 'Red'), 'Red (a person, the Mayor)');
  assert.equal(describeHorrifiedPublic(view), "Round 1. Terror 0 of 7. Monsters left: Dracula and the Wolf Man. It's Red (a person, the Mayor)'s turn, with 5 actions left.");
  const asked = consentQuestion({ ...view, seat: 'Blue' }, { text: 'Blue, Red (a person, the Mayor) asks: Take the Torch from the Scientist. Do you agree?' });
  assert.match(asked.prompt, /The table asks: Blue, Red \(a person, the Mayor\) asks: Take the Torch from the Scientist\. Do you agree\?/);
  assert.deepEqual(asked.letters, ['A', 'B']);
});

// Fixes from the benchmark's diagnosis (docs and handover): Heroes were hit with nothing to block, Perks went unused,
// and Villagers waited beside Monsters.
test('a Perk that carries a Hero to useful work is played on its turn', () => {
  // The Mayor holds red worth 7 at the Barn; the coffins are far away. The ride takes him straight to one.
  game({ monsters: ['dracula'], perkDeck: [10903, 10901, 10908, 10900], at: { heroes: ['Barn', 'Institute', 'Docks'], villagers: {} }, heroItems: [[item('red', 4), item('red', 3)], [], []] });
  const view = seatView('Red');
  assert.ok(view.legalActions.some(action => action.type === 'perk' && action.perk === 'taxi' && action.hero === 'Red' && action.to === 'Cave'), 'the ride says where it goes');
  // The fields are enough: without its label the ride is still read right.
  const plain = { ...view, legalActions: view.legalActions.map(action => action.type === 'perk' ? { ...action, label: '' } : action) };
  const chosen = pick(plain);
  assert.deepEqual([chosen.type, chosen.perk, ['Crypt', 'Dungeon', 'Graveyard', 'Cave'].includes(chosen.to)], ['perk', 'taxi', true], JSON.stringify(chosen));
});

test('a Hero with nothing to block with picks up an Item before standing near a Monster', () => {
  // The Mayor has no Items, Dracula is next door, and a blue 1 (no use to Dracula's task) lies at his feet.
  game({ monsters: ['dracula'], at: { heroes: ['Barn', 'Institute', 'Docks'], villagers: {}, monsters: { dracula: 'Theatre' } }, boardItems: { Barn: [item('blue', 1)] } });
  assert.equal(pick(seatView('Red')).type, 'pickup');
  const bare = scoreHorrifiedActions(seatView('Red')).find(entry => entry.action.type === 'pickup').score;
  // With Items in hand already, the same blue 1 is worth less.
  game({ monsters: ['dracula'], at: { heroes: ['Barn', 'Institute', 'Docks'], villagers: {}, monsters: { dracula: 'Theatre' } }, boardItems: { Barn: [item('blue', 1)] }, heroItems: [[item('yellow', 1), item('yellow', 1), item('blue', 2)], [], []] });
  const stocked = scoreHorrifiedActions(seatView('Red')).find(entry => entry.action.type === 'pickup').score;
  assert.equal(bare, stocked + defaultHorrifiedSettings.reserveBonus, "one Item picked up towards the reserve");
});

test('an action may carry many Items, as a Delivery of all of a Hero\'s Items does', () => {
  game();
  const raw = engine.view('Red');
  const many = Array.from({ length: 20 }, (_, i) => ({ id: 100 + i, name: 'Item', colour: 'red', strength: 2, place: 'Barn' }));
  raw.legalActions.push({ id: 'x:delivery', type: 'perk', perk: 'delivery', card: 10909, label: 'Deliver all my Items to the Scientist', items: many });
  const view = validateHorrifiedSeatView(raw, 'Red');
  assert.equal(view.legalActions.at(-1).items.length, 20);
});

test('the defaults are the settings the benchmark tuned', () => {
  // test/bench/hr-tune.mjs, Dracula and the Creature with 2 and 3 Buddy seats on the rulebook bag: Items 24 and
  // danger 4 won 175 of 400 games on seeds 3001 to 3200 and again on 4001 to 4200; the first settings (8 and 12)
  // won 64 of 400 on seeds 2001 to 2200, where Items 16 and danger 4 won 156.
  assert.equal(defaultHorrifiedSettings.pickupPerItem, 24);
  assert.equal(defaultHorrifiedSettings.dangerPenalty, 4);
});

test('stored settings are checked, and described by how they differ from the built-in ones', async () => {
  const { checkHorrifiedSettings, describeHorrifiedSettings } = await import('../src/horrified.js');
  assert.deepEqual(checkHorrifiedSettings({ pickupPerItem: 30, later: 'ignored' }), { ...defaultHorrifiedSettings, pickupPerItem: 30 });
  assert.ok(Object.isFrozen(checkHorrifiedSettings({})));
  for (const bad of [null, [], 'x', { distanceDecay: 1.5 }, { distanceDecay: 0 }, { pickupPerItem: -1 }, { pickupPerItem: 'lots' }, { reserveItems: 1.5 }, { agree: 'yes' }, { endTurn: 1e9 }]) {
    assert.equal(checkHorrifiedSettings(bad), null, JSON.stringify(bad));
  }
  assert.equal(describeHorrifiedSettings(defaultHorrifiedSettings), 'the built-in settings');
  assert.equal(describeHorrifiedSettings({ ...defaultHorrifiedSettings, dangerPenalty: 2, reserveItems: 3 }), 'danger 2 (built in 4), Items kept 3 (built in 2)');
});

// Teaching (docs/notes/horrified-agent.md): a guided game's pauses and confirmations, and the tutorial before a game.
test('a guided game and the tutorial come through the views: the pause, the confirmation, Next and the lesson', async () => {
  const { horrifiedAdapter } = await import('../src/horrified.js');
  game();
  const guide = { id: 'guide-3', kind: 'monster', seat: 'Blue', text: 'Next: Dracula strikes: it moves towards the nearest person, then attacks anyone in its space.', note: 'Watch out.' };
  const raw = { ...engine.public(), guided: { confirm: true }, guide, waitingFor: [{ seat: 'Blue', kind: 'guide' }], busy: true };
  const pub = validateHorrifiedPublic(raw);
  assert.deepEqual(pub.guide, guide);
  assert.deepEqual(pub.guided, { confirm: true });
  assert.deepEqual(pub.waitingFor, [{ seat: 'Blue', kind: 'guide' }]);
  assert.equal(validateHorrifiedPublic(engine.public()).guide, null, 'no pause, no guide');
  assert.equal(validateHorrifiedPublic(engine.public()).guided, null);
  assert.deepEqual(validateHorrifiedPublic({ ...raw, guide: undefined, waitingFor: [{ seat: 'Red', kind: 'confirm' }] }).waitingFor, [{ seat: 'Red', kind: 'confirm' }]);
  const next = validateHorrifiedSeatView({ ...raw, seat: 'Blue', legalActions: [{ id: 'n1', type: 'next', label: 'Next' }] }, 'Blue');
  assert.deepEqual(next.legalActions, [{ id: 'n1', type: 'next', label: 'Next' }]);
  for (const bad of [{ ...guide, kind: 'lunch' }, { ...guide, seat: 'Mauve' }, { ...guide, id: 'guide 3<' }, { ...guide, text: 42 }]) {
    assert.throws(() => validateHorrifiedPublic({ ...raw, guide: bad }), /Invalid table view/, JSON.stringify(bad));
  }
  // What Buddy explains at a pause: its own text, a title saying which pause it is, and the game's names for the check.
  const lesson = horrifiedAdapter.lesson(pub);
  assert.equal(lesson.key, 'guide:guide-3');
  assert.equal(lesson.stepId, 'guide-3');
  assert.deepEqual([lesson.step.game, lesson.step.kind, lesson.step.text], ['horrified', 'guide', guide.text]);
  assert.equal(lesson.step.title, 'The Monster Phase after the Scientist\'s turn');
  for (const known of ['Dracula', 'Docks', 'Renfield', 'Wilbur & Chick', 'Scientist']) assert.ok(lesson.step.names.includes(known), known);
  const hero = horrifiedAdapter.lesson({ ...pub, guide: { ...guide, kind: 'hero', text: 'The Scientist is at the Laboratory with 4 actions.' } });
  assert.equal(hero.step.title, 'Before the Scientist plays');
  // The tutorial before a game: one lesson per step, none once it's complete.
  const tutorial = {
    game: 'horrified', id: 'tutorial-17-42', stepId: 'villagers', step: 4, total: 12, title: 'Moving and guiding Villagers',
    text: 'A Villager moves with a Hero who moves.', hint: 'Guide Renfield to the Hospital', needsPractice: true, practiceDone: false, status: 'teaching',
    choices: [{ option: 1, label: 'Guide Renfield' }],
  };
  const seating = validateHorrifiedPublic({ ...engine.public(), phase: 'seating', status: 'tutorial', tutorial, waitingFor: {} });
  assert.equal(seating.status, 'tutorial');
  const taught = horrifiedAdapter.lesson(seating);
  assert.equal(taught.key, 'tutorial-17-42:villagers');
  assert.equal(taught.stepId, 'villagers');
  assert.deepEqual([taught.step.step, taught.step.total, taught.step.title, taught.step.hint, taught.step.needsPractice], [4, 12, 'Moving and guiding Villagers', 'Guide Renfield to the Hospital', true]);
  assert.equal(horrifiedAdapter.lesson(validateHorrifiedPublic({ ...engine.public(), phase: 'seating', status: 'tutorial', tutorial: { game: 'horrified', id: 'tutorial-17-42', stepId: 'complete', step: 12, total: 12, status: 'complete', needsPractice: false, practiceDone: true } })), null);
  assert.throws(() => validateHorrifiedPublic({ ...engine.public(), status: 'tutorial', tutorial: { ...tutorial, stepId: 'Villagers<b>' } }), /Invalid table view/);
  assert.equal(horrifiedAdapter.lesson(validateHorrifiedPublic(engine.public())), null, 'an ordinary turn has nothing to explain');
});
