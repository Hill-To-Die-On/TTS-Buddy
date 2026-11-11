import assert from 'node:assert/strict';
import test from 'node:test';
import {
  agreeHorrifiedRules, chooseHorrifiedModel, chooseHorrifiedRules, consentQuestion, defaultHorrifiedSettings, describeHorrifiedAction,
  describeHorrifiedPublic, horrifiedQuestion, scoreHorrifiedActions, seatLabel, validateHorrifiedPublic, validateHorrifiedSeatView,
} from '../src/horrified.js';
import { HorrifiedEngine } from './bench/horrified-engine.mjs';

// Horrified on protocol version 2 (docs/multi-seat.md): the whitelisted views, the rules-based cooperative Buddy
// and the lettered question. Positions come from the real rules logic through the bench engine.
const engine = new HorrifiedEngine();
const seats = [{ colour: 'Red' }, { colour: 'Blue' }, { colour: 'Yellow' }];
function game(position = {}) {
  engine.newGame({ seed: 5, seats, monsters: ['dracula', 'wolfman'], startItems: 0, ...position });
  return engine;
}
const seatView = colour => validateHorrifiedSeatView(engine.view(colour), colour);
const item = (colour, strength, place = 'Barn') => ({ name: `${colour} ${strength}`, colour, strength, place });

test('the public and seat views keep only the whitelisted fields', () => {
  game();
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
  assert.ok(view.legalActions.some(action => action.type === 'end'));
  assert.equal(validateHorrifiedPublic(engine.public()).state.map.paths.length, 23);
});

test('a malformed view, or the view of another seat, is refused', () => {
  game();
  const good = () => engine.view('Red');
  const broken = [
    view => { view.protocol = 1; }, view => { view.game = 'flamme-rouge'; }, view => { view.revision = -1; },
    view => { view.seats[0].colour = 'Plaid'; }, view => { view.seats[0].controller = 'robot'; },
    view => { view.legalActions[0].type = 'cheat'; }, view => { view.legalActions[1].id = view.legalActions[0].id; },
    view => { view.state.items = { 1: { colour: 'green', place: 'Barn', strength: 2 } }; }, view => { view.state.terror = 'high'; },
    view => { view.legalActions = Array.from({ length: 121 }, (_, i) => ({ id: 'x' + i, type: 'end' })); },
    view => { view.consent = { id: 'c', from: 'Red', to: 'Blue', actionId: 'a', answer: 'maybe' }; },
    view => { view.state.map.paths.push(['Barn', 'Atlantis']); },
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
  for (const name of ['defeat', 'advance', 'villagerHome', 'villagerStep', 'pickupPerItem', 'shareUseful', 'distanceDecay', 'dangerPenalty', 'endTurn', 'perkCost', 'dawnFromTerror']) {
    assert.equal(typeof defaultHorrifiedSettings[name], 'number', name);
  }
  assert.equal(agreeHorrifiedRules(), true, 'a teammate says yes by default');
  assert.equal(agreeHorrifiedRules({ ...defaultHorrifiedSettings, agree: false }), false);
});

test('it brings a Villager home when it can', () => {
  // The Mayor at the West Bridge with Maria, whose home is the Camp next door.
  game({ at: { heroes: ['West Bridge', 'Institute', 'Docks'], villagers: { Maria: 'West Bridge' } } });
  const view = seatView('Red');
  const chosen = view.legalActions.find(action => action.id === chooseHorrifiedRules(view));
  assert.ok((chosen.type === 'guide' && chosen.villager === 'Maria' && chosen.to === 'Camp') || (chosen.type === 'move' && chosen.to === 'Camp' && chosen.with.includes('Maria')), JSON.stringify(chosen));
  assert.equal(describeHorrifiedAction(view, { type: 'guide', villager: 'Maria', to: 'Camp' }), 'guides Maria to the Camp');
});

test('it walks a Villager nearer home, picks up Items, and works on a task it can do', () => {
  game({ at: { heroes: ['Theatre', 'Institute', 'Docks'], villagers: { Maria: 'Theatre' } } });
  let chosen = seatView('Red').legalActions.find(action => action.id === chooseHorrifiedRules(seatView('Red')));
  assert.equal(chosen.to, 'North Junction', 'one step nearer the Camp: ' + JSON.stringify(chosen));

  game({ at: { heroes: ['Barn', 'Institute', 'Docks'] }, boardItems: { Barn: [item('red', 3), item('blue', 1)] } });
  chosen = seatView('Red').legalActions.find(action => action.id === chooseHorrifiedRules(seatView('Red')));
  assert.equal(chosen.type, 'pickup');

  // Red 4 and red 3 in hand at a coffin: smash it.
  game({ at: { heroes: ['Cave', 'Institute', 'Docks'] }, heroItems: [[item('red', 4), item('red', 3)], [], []] });
  chosen = seatView('Red').legalActions.find(action => action.id === chooseHorrifiedRules(seatView('Red')));
  assert.deepEqual([chosen.type, chosen.monster], ['advance', 'dracula']);
});

test('defeating a Monster comes first, and with nothing worth doing it ends the turn', () => {
  game({ at: { heroes: ['Barn', 'Institute', 'Docks'] } });
  const view = seatView('Red');
  const withDefeat = { ...view, legalActions: [...view.legalActions, { id: 'x:defeat', type: 'defeat', monster: 'dracula', items: [] }] };
  assert.equal(chooseHorrifiedRules(withDefeat), 'x:defeat');

  // Nobody to escort, nothing on the board, nothing in hand: ending the turn beats wandering.
  game({ at: { heroes: ['Barn', 'Institute', 'Docks'], villagers: {} }, monsters: ['dracula'] });
  const quiet = seatView('Red');
  assert.equal(quiet.legalActions.find(action => action.id === chooseHorrifiedRules(quiet)).type, 'end');
});

test('it keeps away from a Monster unless it has business there', () => {
  // From the Theatre, the Barn and the Tower are both one step from nowhere useful; Dracula waits in the Tower.
  game({ at: { heroes: ['Theatre', 'Institute', 'Docks'], villagers: { Fritz: 'Theatre' }, monsters: { dracula: 'Tower' } }, monsters: ['dracula'] });
  const view = seatView('Red');
  const scores = scoreHorrifiedActions(view);
  const tower = scores.find(entry => entry.action.type === 'move' && entry.action.to === 'Tower' && !entry.action.with.length);
  const barn = scores.find(entry => entry.action.type === 'move' && entry.action.to === 'Barn' && !entry.action.with.length);
  assert.ok(tower.score < barn.score, `${tower.score} < ${barn.score}`);
});

test('another settings value changes the choice', () => {
  game({ at: { heroes: ['Barn', 'Institute', 'Docks'], villagers: {} }, monsters: ['dracula'] });
  const quiet = seatView('Red');
  const eager = { ...defaultHorrifiedSettings, endTurn: -100 };
  assert.notEqual(quiet.legalActions.find(action => action.id === chooseHorrifiedRules(quiet, eager)).type, 'end');
});

test('outside its turn it plays a Perk only when one is worth it, and otherwise passes', () => {
  game({ perkDeck: [10900, 10901, 10903, 10908] });
  const view = seatView('Blue');
  assert.equal(view.turn.seat, 'Red');
  assert.ok(view.legalActions.length > 0 && view.legalActions.every(action => action.type === 'perk'));
  assert.equal(chooseHorrifiedRules(view, defaultHorrifiedSettings, { optional: true }), null, 'low Terror: no Break of Dawn yet');
});

test('it only ever returns an offered action, over whole games of three Buddies', () => {
  for (const seed of [1, 2, 3]) {
    engine.newGame({ seed, seats, monsters: ['dracula', 'mummy', 'creature'] });
    for (let step = 0; step < 400 && engine.public().phase !== 'finished'; step++) {
      const seat = engine.public().turn.seat;
      const view = seatView(seat);
      const id = chooseHorrifiedRules(view);
      assert.ok(view.legalActions.some(action => action.id === id));
      const chosen = view.legalActions.find(action => action.id === id);
      assert.equal(engine.act(seat, id, chosen.needsConsentFrom ? 'yes' : null), 'applied', JSON.stringify(chosen));
    }
    assert.equal(engine.public().phase, 'finished', `seed ${seed} finished`);
  }
});

test('the model question offers the best few options in plain words and maps the letter back', async () => {
  game({ at: { heroes: ['Theatre', 'Institute', 'Docks'], villagers: { Maria: 'Theatre' } }, boardItems: { Theatre: [item('yellow', 2)] } });
  const view = seatView('Red');
  const question = horrifiedQuestion(view);
  assert.equal(question.name, 'horrified_turn');
  assert.ok(question.letters.length >= 2 && question.letters.length <= 9);
  assert.match(question.prompt, /^You are Buddy, playing the Mayor at the Red seat in Horrified, a cooperative game\./);
  assert.match(question.prompt, /Maria at the Theatre \(home: the Camp\)/);
  assert.match(question.prompt, /\nA: /);
  assert.ok(question.prompt.includes('ends the turn'), 'ending the turn is always an option');
  assert.doesNotMatch(question.prompt, /—/);
  assert.equal(await chooseHorrifiedModel(view, async () => 'A'), question.actions[0]);
  await assert.rejects(chooseHorrifiedModel(view, async () => 'Z'), /Invalid model response/);
  game({ perkDeck: [10900, 10901, 10903, 10908] });
  const optional = horrifiedQuestion(seatView('Blue'), defaultHorrifiedSettings, { optional: true });
  assert.equal(optional.actions.at(-1), null, 'outside its turn a seat may also do nothing');
  assert.match(optional.prompt, /do nothing for now/);
});

test('labels and the status line name each seat, its controller and its Hero', () => {
  engine.newGame({ seed: 5, seats: [{ colour: 'Red', controller: 'person' }, { colour: 'Blue' }], monsters: ['dracula', 'wolfman'] });
  const view = validateHorrifiedPublic(engine.public());
  assert.equal(seatLabel(view, 'Blue'), 'Blue (Buddy, the Scientist)');
  assert.equal(seatLabel(view, 'Red'), 'Red (a person, the Mayor)');
  assert.equal(describeHorrifiedPublic(view), "Round 1. Terror 0 of 7. Monsters left: Dracula and the Wolf Man. It's Red (a person, the Mayor)'s turn, with 5 actions left.");
  const asked = consentQuestion({ ...view, seat: 'Red' }, { from: 'Blue', text: 'take their red 4' });
  assert.match(asked.prompt, /Blue \(Buddy, the Scientist\) wants to take your red 4\. It needs your yes\./);
  assert.deepEqual(asked.letters, ['A', 'B']);
});

test('it guides a Villager in the next space home when it stands in their home', () => {
  // The Explorer is at the Camp; Maria, whose home is the Camp, waits at the West Bridge next door.
  engine.newGame({ seed: 5, seats: [{ colour: 'Green' }, { colour: 'Blue' }], monsters: ['dracula'], startItems: 0, at: { heroes: ['Camp', 'Institute'], villagers: { Maria: 'West Bridge' } } });
  const view = validateHorrifiedSeatView(engine.view('Green'), 'Green');
  const chosen = view.legalActions.find(action => action.id === chooseHorrifiedRules(view));
  assert.deepEqual([chosen.type, chosen.villager, chosen.to], ['guide', 'Maria', 'Camp']);
});
