// The planned Flamme Rouge player (docs/strategy.md, section 1.4; phase S9): the floor in src/flamme-rouge.js steered
// by the plan from tts/flamme-rouge/strategy.lua, behind the optional plan setting (off unless set).
import assert from 'node:assert/strict';
import test from 'node:test';
import {
  checkFlammeRougeSettings, choosePlanned, chooseRulesBased, defaultFlammeRougeSettings, describeFlammeRougeSettings, validateView,
} from '../src/flamme-rouge.js';
import { FlammeRougePlanner } from '../src/fr-strategy.js';

const rider = (id, pos, lane = 1) => ({ id, team: id.split('-')[0], kind: id.split('-')[1], pos, lane });
const tuned = { runIn: { R: 30, S: 34 }, holdFrom: { R: 7, S: 7 }, placeFirst: 'R', drawFirst: 'R' };

function view({ round = 3, riders, hand, committed = {}, decks, lastRound = null, legal } = {}) {
  return validateView({
    ok: true, protocol: 1, game: 'flamme-rouge', matchId: 'plan-test', revision: 40 + round, phase: 'energy',
    status: 'running', busy: false, round, waitingFor: 'buddy', note: '', seats: { human: 'Red', buddy: 'Blue' },
    track: { length: 78, startArea: 5, finishLine: 73 },
    riders: riders ?? [rider('human-R', 44), rider('human-S', 43), rider('buddy-R', 42), rider('buddy-S', 44, 2)],
    humanCommitted: { R: false, S: false },
    you: { hand, committed, decks: decks ?? { R: { draw: 11, recycled: [3, 3, 4] }, S: { draw: 10, recycled: [2, 2, 3] } } },
    legalActions: legal ?? (hand ? hand.cards.map((card, i) => ({ id: `${40 + round}:commit:${i + 1}`, type: 'commit', rider: hand.rider, slot: i + 1, card })) : []),
    lastRound, announcements: [],
  });
}

test('the plan setting is optional, off unless set, and checked', () => {
  assert.equal(defaultFlammeRougeSettings.plan, undefined, 'the built-in settings leave the planned player off');
  assert.equal(checkFlammeRougeSettings(tuned).plan, undefined, 'saved settings without it stay as they were');
  assert.equal(checkFlammeRougeSettings({ ...tuned, plan: true }).plan, true);
  assert.equal(checkFlammeRougeSettings({ ...tuned, plan: false }).plan, false);
  assert.equal(checkFlammeRougeSettings({ ...tuned, plan: 'yes' }), null, 'anything but true or false refuses the set');
  assert.match(describeFlammeRougeSettings({ ...tuned, plan: true }), /planned player/);
  assert.doesNotMatch(describeFlammeRougeSettings(tuned), /planned/);
});

test('the run-in comes from the cards left, not a fixed number', () => {
  // The Sprinteur is 30 squares from crossing, with one 9 left: it has played two in the first two rounds.
  const planner = new FlammeRougePlanner({ settings: { weight: 0, schedule: 0, worlds: 4 } });
  planner.advise(view({ round: 2, lastRound: { round: 1, moves: [{ rider: 'buddy-S', card: 9, from: 26, to: 35 }], exhausted: [] } }));
  const now = view({
    round: 3, hand: { rider: 'S', cards: [2, 3, 4, 9] }, committed: { R: 5 },
    lastRound: { round: 2, moves: [{ rider: 'buddy-S', card: 9, from: 35, to: 44 }], exhausted: [] },
  });
  const nine = now.legalActions.find(a => a.card === 9).id;
  const four = now.legalActions.find(a => a.card === 4).id;
  assert.equal(chooseRulesBased(now, tuned), nine, "today's tuned player sprints from a fixed 34 squares out");
  const advice = planner.advise(now);
  assert.ok(advice.plan.schedule.S.runIn < 20, `the plan's run-in for one 9 left is short (${advice.plan.schedule.S.runIn})`);
  assert.equal(choosePlanned(now, tuned, planner), four, 'with no steer the floor follows the plan: hold the last 9');
});

test('the planned player only ever returns an offered action, and plays the rest as the rules-based Buddy', () => {
  const planner = new FlammeRougePlanner({ settings: { worlds: 4 } });
  const place = view({ legal: [{ id: '1:place:R:4', type: 'place', rider: 'R', square: 4 }, { id: '1:place:R:5', type: 'place', rider: 'R', square: 5 }] });
  assert.equal(choosePlanned(place, tuned, planner), chooseRulesBased(place, tuned));
  const draw = view({ legal: [{ id: '1:draw:R', type: 'draw', rider: 'R' }, { id: '1:draw:S', type: 'draw', rider: 'S' }] });
  assert.equal(choosePlanned(draw, tuned, planner), chooseRulesBased(draw, tuned));
  for (const cards of [[3, 5, 6, 7], [7, 7, 7, 7], [3], [4, 6]]) {
    const v = view({ hand: { rider: 'R', cards } });
    assert.ok(v.legalActions.some(a => a.id === choosePlanned(v, tuned, planner)));
  }
});

test('the plan setting turns the planned player on inside the rules-based Buddy', () => {
  const v = view({ hand: { rider: 'R', cards: [3, 5, 6, 7] } });
  const id = chooseRulesBased(v, { ...tuned, plan: true });
  assert.ok(v.legalActions.some(a => a.id === id));
});

test('a planner that fails falls back to the rules-based choice', () => {
  const v = view({ hand: { rider: 'R', cards: [3, 5, 6, 7] } });
  const broken = { advise() { throw Error('no Lua'); } };
  assert.equal(choosePlanned(v, tuned, broken), chooseRulesBased(v, tuned));
});
