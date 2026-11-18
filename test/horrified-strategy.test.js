import assert from 'node:assert/strict';
import test from 'node:test';
import { chooseHorrifiedRules, defaultHorrifiedSettings, horrifiedFocus, scoreHorrifiedActions, validateHorrifiedSeatView } from '../src/horrified.js';
import { HorrifiedTeamPlanner, expectedHorrifiedTerror, horrifiedDigest, horrifiedIntentFrom } from '../src/horrified-strategy.js';
import { HorrifiedEngine } from './bench/horrified-engine.mjs';

// Phase S10 of docs/strategy.md: Horrified's team plan (tts/horrified/strategy.lua on the shared strategy core) wired
// into the rules-based Buddy behind the teamPlan setting. Positions come from the real rules logic through the bench
// engine, in the table agent's view shape.
const engine = new HorrifiedEngine();
const item = (colour, strength, place = 'Barn') => ({ name: `${colour} ${strength}`, colour, strength, place });
const planned = { ...defaultHorrifiedSettings, teamPlan: true };

// Red (the Mayor) stands at the Theatre holding blue 1, 2 and 3, half the Wolf Man's cure, and red worth 6 for a coffin;
// Blue (the Scientist) already stands at the Dungeon's coffin with red worth 8. By seat order Red would take Dracula
// (the first Monster by name); the team plan gives the Wolf Man to Red, who holds his Items, and Dracula to Blue.
function theatre(controllers = {}) {
  engine.newGame({
    seed: 11, monsters: ['dracula', 'wolfman'], startItems: 0,
    seats: [{ colour: 'Red', controller: controllers.Red }, { colour: 'Blue', controller: controllers.Blue }],
    at: { heroes: ['Theatre', 'Dungeon'] },
    heroItems: [[item('blue', 1), item('blue', 2), item('blue', 3), item('red', 3), item('red', 3)], [item('red', 3), item('red', 3)]],
  });
  return validateHorrifiedSeatView(engine.view('Red'), 'Red');
}

test('the team plan replaces focusOf when the setting is on', () => {
  const view = theatre();
  const planner = new HorrifiedTeamPlanner();
  const team = planner.plan(view);
  assert.equal(team.intents.Red.monster, 'wolfman', 'Red is given the Wolf Man');
  assert.equal(team.intents.Blue.monster, 'dracula', 'Blue, at the coffin, is given Dracula');
  assert.equal(horrifiedFocus(view, defaultHorrifiedSettings), 'dracula', 'by seat order Red would have taken Dracula');
  assert.equal(horrifiedFocus(view, planned, team), 'wolfman', 'with the setting on the plan decides');
  const off = view.legalActions.find(action => action.id === chooseHorrifiedRules(view, defaultHorrifiedSettings));
  const on = view.legalActions.find(action => action.id === chooseHorrifiedRules(view, planned, { plan: team }));
  assert.equal(off.to, 'Tower', 'today Red heads for the Dungeon coffin');
  assert.equal(on.to, 'East Bridge', 'with the plan Red heads for the Laboratory');
  // The setting off keeps today's player even when a plan is passed.
  assert.equal(chooseHorrifiedRules(view, defaultHorrifiedSettings, { plan: team }), off.id);
});

test('the plan player plans by itself when the setting is on and no plan is passed', () => {
  const view = theatre();
  const on = view.legalActions.find(action => action.id === chooseHorrifiedRules(view, planned));
  assert.equal(on.to, 'East Bridge');
});

test("a person's stated intent fixes their Hero's task, and Buddy plans around it", () => {
  const view = theatre({ Blue: 'person' });
  const planner = new HorrifiedTeamPlanner();
  assert.equal(planner.plan(view).intents.Blue.monster, 'dracula');
  const intent = horrifiedIntentFrom("I'll take the Wolf Man");
  assert.deepEqual(intent, { monster: 'wolfman' });
  const team = planner.plan(view, { stated: { Blue: intent } });
  assert.equal(team.intents.Blue.monster, 'wolfman', "the person's word fixes Blue's task");
  assert.equal(team.intents.Blue.because, 'fixed');
  assert.equal(team.intents.Red.monster, 'dracula', 'and Buddy takes the other Monster');
  // Freed again, Blue's task is no longer fixed (the plan keeps it until another is clearly better).
  assert.notEqual(planner.plan(view, { stated: { Blue: { monster: null } } }).intents.Blue.because, 'fixed');
  assert.equal(horrifiedIntentFrom('I go for Dracula'), null, 'only a clear claim counts');
  assert.deepEqual(horrifiedIntentFrom("I'll take Dracula"), { monster: 'dracula' });
  assert.deepEqual(horrifiedIntentFrom('leave the Mummy to me'), { monster: 'mummy' });
});

test('the plan is said in one line from the speaking seat: "I take the Wolf Man; Blue, you take Dracula."', () => {
  const view = theatre({ Blue: 'person' });
  const team = new HorrifiedTeamPlanner().plan(view);
  assert.equal(team.line, 'I take the Wolf Man; Blue, you take Dracula.');
});

test("the Monster deck's threat: Node's expected Terror matches the Lua adapter's", () => {
  engine.newGame({
    seed: 3, monsters: ['dracula', 'wolfman', 'creature'], startItems: 0, seats: [{ colour: 'Red' }, { colour: 'Blue' }],
    at: { heroes: ['Mansion', 'Shop'], villagers: { Maria: 'Abbey', Fritz: 'Theatre' } }, heroItems: [[item('red', 2)], []],
  });
  const view = validateHorrifiedSeatView(engine.view('Red'), 'Red');
  const team = new HorrifiedTeamPlanner().plan(view);
  const node = expectedHorrifiedTerror(view.state, team.threat.strikes);
  assert.ok(Math.abs(node - team.threat.total) < 1e-9, `${node} against ${team.threat.total}`);
  assert.ok(team.threat.perMonster.wolfman > 0.05, 'the Wolf Man stands on Red, who holds one Item');
  // Walk Maria away from the Abbey (next to Dracula's Crypt) and the threat falls.
  const moved = { ...view.state, villagers: view.state.villagers.map(v => v.name === 'Maria' ? { ...v, space: 'Camp' } : v) };
  assert.ok(expectedHorrifiedTerror(moved, team.threat.strikes) < node);
  assert.equal(horrifiedDigest(view).cardsLeft, 30);
});

test('planning a turn takes well under 2 s, even with four Heroes and four Monsters', () => {
  engine.newGame({
    seed: 21, monsters: ['dracula', 'mummy', 'creature', 'wolfman'], seats: ['Red', 'Blue', 'Yellow', 'Green'].map(colour => ({ colour })),
  });
  const view = validateHorrifiedSeatView(engine.view('Red'), 'Red');
  const planner = new HorrifiedTeamPlanner();
  const started = performance.now();
  const team = planner.plan(view);
  const ms = performance.now() - started;
  assert.ok(team.plan, 'a plan');
  assert.equal(Object.keys(team.intents).length, 4, 'an intent for every Hero');
  assert.ok(ms < 2000, `planning took ${ms.toFixed(0)} ms`);
  process.stdout.write(`# Horrified team plan, 4 Heroes and 4 Monsters: ${ms.toFixed(0)} ms (Lua ${team.ms.toFixed(0)} ms)\n`);
});
