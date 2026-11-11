import assert from 'node:assert/strict';
import test from 'node:test';
import {
  checkFlammeRougeSettings, chooseFlammeRougeModel, chooseRulesBased, defaultFlammeRougeSettings, describeFlammeRougeSettings,
  describeView, flammeRougeQuestion, validateView,
} from '../src/flamme-rouge.js';
import { pickOllama } from '../src/player.js';

const rider = (id, pos, lane = 1) => ({ id, team: id.split('-')[0], kind: id.split('-')[1], pos, lane });

function baseView(overrides = {}) {
  return {
    ok: true, protocol: 1, game: 'flamme-rouge', callId: 'c1',
    matchId: 'fr-1794310000-123456', revision: 17,
    phase: 'energy', status: 'running', busy: false, round: 3,
    waitingFor: 'buddy',
    note: 'Buddy is choosing a card for its Rouleur.',
    seats: { human: 'Red', buddy: 'Blue' },
    track: { length: 78, startArea: 5, finishLine: 73 },
    riders: [rider('human-R', 12), rider('human-S', 14), rider('buddy-R', 13), rider('buddy-S', 11, 2)],
    humanCommitted: { R: true, S: false },
    you: {
      hand: { rider: 'R', cards: [3, 5, 6, 7] },
      committed: { S: 4 },
      decks: { R: { draw: 8, recycled: [3, 3, 4] }, S: { draw: 11, recycled: {} } },
    },
    legalActions: [
      { id: '17:commit:1', type: 'commit', rider: 'R', slot: 1, card: 3 },
      { id: '17:commit:2', type: 'commit', rider: 'R', slot: 2, card: 5 },
      { id: '17:commit:3', type: 'commit', rider: 'R', slot: 3, card: 6 },
      { id: '17:commit:4', type: 'commit', rider: 'R', slot: 4, card: 7 },
    ],
    lastRound: { round: 2, moves: [{ rider: 'buddy-S', card: 9, from: 2, to: 11 }], exhausted: ['human-R'] },
    announcements: [{ seq: 5, text: "Round 2: Buddy's Sprinteur played a 9." }],
    ...overrides,
  };
}

const commits = (revision, cards, kind = 'R') =>
  cards.map((card, index) => ({ id: `${revision}:commit:${index + 1}`, type: 'commit', rider: kind, slot: index + 1, card }));
const hand = (cards, kind = 'R', extra = {}) => baseView({
  you: { hand: { rider: kind, cards }, committed: {}, decks: {} },
  legalActions: commits(17, cards, kind),
  ...extra,
});

test('a view keeps only the whitelisted fields', () => {
  const raw = baseView({ humanHand: [9, 9, 9], debug: { deckOrder: [1, 2] } });
  raw.riders[0].hand = [9];
  raw.you.secret = 'x';
  raw.legalActions[0].hint = 'cheat';
  raw.lastRound.moves[0].secret = true;
  const view = validateView(raw);
  assert.deepEqual(Object.keys(view).sort(), [
    'announcements', 'busy', 'finishOrder', 'game', 'humanCommitted', 'lastRound', 'legalActions', 'matchId', 'note',
    'phase', 'protocol', 'revision', 'riders', 'round', 'seats', 'status', 'track', 'waitingFor', 'winner', 'you',
  ]);
  assert.deepEqual(view.riders[0], rider('human-R', 12));
  assert.deepEqual(view.you, {
    hand: { rider: 'R', cards: [3, 5, 6, 7] },
    committed: { R: null, S: 4 },
    decks: { R: { draw: 8, recycled: [3, 3, 4] }, S: { draw: 11, recycled: [] } },
  });
  assert.deepEqual(view.legalActions[0], { id: '17:commit:1', type: 'commit', rider: 'R', slot: 1, card: 3 });
  assert.deepEqual(view.lastRound, { round: 2, moves: [{ rider: 'buddy-S', card: 9, from: 2, to: 11 }], exhausted: ['human-R'] });
  assert.equal(view.winner, null);
  assert.equal(view.finishOrder, null);
  assert.doesNotMatch(JSON.stringify(view), /cheat|deckOrder|secret|humanHand/);
});

test('a view from Lua may use {} for empty lists and leave out empty fields', () => {
  const view = validateView(baseView({
    legalActions: {}, announcements: {}, riders: {}, lastRound: undefined, you: { committed: {}, decks: {} },
    seats: undefined, note: undefined, winner: 'buddy', finishOrder: ['buddy-S', 'human-R'],
  }));
  assert.deepEqual(view.legalActions, []);
  assert.deepEqual(view.announcements, []);
  assert.deepEqual(view.riders, []);
  assert.equal(view.lastRound, null);
  assert.equal(view.you.hand, null);
  assert.deepEqual(view.seats, { human: null, buddy: null });
  assert.equal(view.note, '');
  assert.equal(view.winner, 'buddy');
  assert.deepEqual(view.finishOrder, ['buddy-S', 'human-R']);
});

test('a malformed view is refused', () => {
  const bad = [
    { ok: false }, { protocol: 2 }, { game: 'signal-run' }, { phase: 'sprinting' }, { status: 'tutorial' },
    { revision: 1.5 }, { busy: 'no' }, { waitingFor: 'someone' }, { matchId: 'x'.repeat(101) },
    { track: { length: 78, startArea: 5 } },
    { riders: [rider('human-X', 3)] }, { riders: [rider('human-R', 3), rider('human-R', 4)] },
    { legalActions: [{ id: '1:fly', type: 'fly' }] },
    { legalActions: [{ id: '1:commit:1', type: 'commit', rider: 'R', slot: 1, card: 'nine' }] },
    { legalActions: [{ id: 'a', type: 'draw', rider: 'R' }, { id: 'a', type: 'draw', rider: 'S' }] },
    { legalActions: [{ id: 'bad id\n', type: 'draw', rider: 'R' }] },
    { you: { hand: { rider: 'R', cards: [3, 3, 3, 3, 3] } } },
    { announcements: [{ seq: 'one', text: 'x' }] },
    { winner: 'nobody' },
  ];
  for (const change of bad) assert.throws(() => validateView(baseView(change)), /Invalid table view/, JSON.stringify(change));
  assert.throws(() => validateView(null), /Invalid table view/);
});

test('text from the table is one bounded plain line', () => {
  const view = validateView(baseView({ note: 'Line one\nline two\u0007 ' + 'x'.repeat(400), announcements: [{ seq: 1, text: ' a\r\nb ' }] }));
  assert.ok(view.note.length <= 300);
  assert.match(view.note, /^Line one line two x+$/);
  assert.equal(view.announcements[0].text, 'a b');
});

const placeView = (squares, kinds = ['R', 'S']) => validateView(baseView({
  phase: 'placement', you: { committed: {}, decks: {} },
  legalActions: kinds.flatMap(kind => squares.map(square => ({ id: `4:place:${kind}:${square}`, type: 'place', rider: kind, square }))),
}));

test('the rules-based Buddy takes the frontmost free start square, Rouleur first', () => {
  assert.equal(chooseRulesBased(placeView([1, 2, 3, 4, 5])), '4:place:R:5');
  assert.equal(chooseRulesBased(placeView([1, 2, 4], ['S'])), '4:place:S:4');
});

test('the rules-based Buddy draws for its Rouleur first', () => {
  const draws = kinds => validateView(baseView({
    you: { committed: {}, decks: {} },
    legalActions: kinds.map(kind => ({ id: `9:draw:${kind}`, type: 'draw', rider: kind })),
  }));
  assert.equal(chooseRulesBased(draws(['S', 'R'])), '9:draw:R');
  assert.equal(chooseRulesBased(draws(['S'])), '9:draw:S');
});

test('the rules-based Buddy keeps its big cards while the finish is far away', () => {
  assert.equal(chooseRulesBased(validateView(hand([3, 5, 6, 7]))), '17:commit:3', 'plays the 6 and keeps the 7');
  assert.equal(chooseRulesBased(validateView(hand([2, 4, 9, 5], 'S'))), '17:commit:4', 'plays the 5 and keeps the 9');
  assert.equal(chooseRulesBased(validateView(hand([9, 7, 9], 'S'))), '17:commit:2', 'all big: plays the smallest');
});

test('the rules-based Buddy sprints in the run-in and crosses the line when a card allows it', () => {
  const near = pos => ({ riders: [rider('human-R', 60), rider('human-S', 61), rider('buddy-R', pos), rider('buddy-S', 50)] });
  assert.equal(chooseRulesBased(validateView(hand([3, 5, 6, 7], 'R', near(62)))), '17:commit:4', 'run-in: plays the 7');
  assert.equal(chooseRulesBased(validateView(hand([2, 9, 5], 'R', near(70)))), '17:commit:2', 'the 9 crosses the line');
  assert.equal(chooseRulesBased(validateView(hand([3, 6, 4], 'R', near(40)))), '17:commit:2');
});

test('the rules-based Buddy only ever returns an offered action', () => {
  let seed = 7;
  const random = limit => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % limit; };
  for (let i = 0; i < 300; i++) {
    const kind = random(2) ? 'R' : 'S';
    const cards = Array.from({ length: 1 + random(4) }, () => [2, 3, 4, 5, 6, 7, 9][random(7)]);
    const pos = 1 + random(80);
    const view = validateView(hand(cards, kind, { riders: [rider('buddy-R', pos), rider('buddy-S', 1 + random(80))] }));
    assert.ok(view.legalActions.some(action => action.id === chooseRulesBased(view)));
  }
  assert.throws(() => chooseRulesBased(validateView(baseView({ legalActions: [] }))), /No legal action/);
});

test('the model prompt is built from whitelisted fields only', () => {
  const plainView = baseView();
  const hiddenView = baseView({ humanHand: [8, 8, 8], deckOrder: 'SECRET-ORDER', note: 'SECRET-NOTE', announcements: [{ seq: 9, text: 'SECRET-LINE' }] });
  hiddenView.riders = hiddenView.riders.map(item => ({ ...item, nextCard: 'SECRET-CARD' }));
  hiddenView.you = { ...hiddenView.you, humanDeck: 'SECRET-DECK' };
  hiddenView.legalActions = hiddenView.legalActions.map(action => ({ ...action, hint: 'SECRET-HINT' }));
  const plainQuestion = flammeRougeQuestion(validateView(plainView));
  const hiddenQuestion = flammeRougeQuestion(validateView(hiddenView));
  assert.equal(hiddenQuestion.prompt, plainQuestion.prompt, 'hidden or unlisted fields change nothing');
  assert.doesNotMatch(hiddenQuestion.prompt, /SECRET|Buddy is choosing/);
  assert.deepEqual(plainQuestion.letters, ['A', 'B', 'C', 'D']);
  assert.match(plainQuestion.prompt, /A: play the 3/);
  assert.match(plainQuestion.prompt, /D: play the 7/);
  assert.match(plainQuestion.prompt, /Rouleur on square 13/);
});

test('repeated card values are offered once', () => {
  const question = flammeRougeQuestion(validateView(hand([3, 3, 5, 3])));
  assert.deepEqual(question.letters, ['A', 'B']);
  assert.deepEqual(question.actions, ['17:commit:1', '17:commit:3']);
});

test('the model Buddy maps its letter to the offered action and refuses anything else', async () => {
  const view = validateView(baseView());
  const asked = [];
  const pick = async question => { asked.push(question); return 'C'; };
  assert.equal(await chooseFlammeRougeModel(view, pick), '17:commit:3');
  await assert.rejects(() => chooseFlammeRougeModel(view, async () => 'Q'), /Invalid model response/);
  assert.equal(asked.length, 1);
});

test('the model Buddy leaves placement, draws and forced cards to the rules', async () => {
  const pick = async () => assert.fail('the model was asked');
  assert.equal(await chooseFlammeRougeModel(placeView([3, 4]), pick), '4:place:R:4');
  assert.equal(await chooseFlammeRougeModel(validateView(hand([5, 5])), pick), '17:commit:1');
});

test('the model Buddy asks a local model through the shared letter picker', async t => {
  let body;
  t.mock.method(globalThis, 'fetch', async (_url, options) => {
    body = JSON.parse(options.body);
    return { ok: true, json: async () => ({ response: '{"choice":"D"}' }) };
  });
  const pick = question => pickOllama(question, { model: 'local' });
  assert.equal(await chooseFlammeRougeModel(validateView(baseView()), pick), '17:commit:4');
  assert.deepEqual(body.format.properties.choice.enum, ['A', 'B', 'C', 'D']);
  assert.match(body.prompt, /Flamme Rouge/);
  t.mock.method(globalThis, 'fetch', async () => ({ ok: true, json: async () => ({ response: 'Play the seven.' }) }));
  await assert.rejects(() => chooseFlammeRougeModel(validateView(baseView()), pick), /Invalid model response/);
});

test('the status line describes the public race in plain words', () => {
  const text = describeView(validateView(baseView()));
  assert.match(text, /Round 3/);
  assert.match(text, /Buddy's Rouleur 13/);
  assert.match(text, /your Sprinteur 14/);
  assert.doesNotMatch(text, /\u2014/);
  assert.doesNotMatch(text, /\b[3567], [3567]\b/, 'Buddy keeps its hand to itself');
});

// Tuned settings (docs/game-memory.md, first step 4): every fixed number in the rules-based Buddy is a named setting.
test("the rules-based Buddy's fixed numbers are named settings, with today's values as the defaults", () => {
  assert.deepEqual(defaultFlammeRougeSettings, { runIn: { R: 14, S: 18 }, holdFrom: { R: 7, S: 7 }, placeFirst: 'R', drawFirst: 'R' });
  assert.ok(Object.isFrozen(defaultFlammeRougeSettings) && Object.isFrozen(defaultFlammeRougeSettings.runIn) && Object.isFrozen(defaultFlammeRougeSettings.holdFrom));
  const view = validateView(hand([3, 5, 6, 7]));
  assert.equal(chooseRulesBased(view, defaultFlammeRougeSettings), chooseRulesBased(view));
});

test('other settings change what the rules-based Buddy plays, places and draws', async () => {
  const with_ = over => ({ ...defaultFlammeRougeSettings, ...over });
  const far = validateView(hand([3, 5, 6, 7]));
  assert.equal(chooseRulesBased(far, with_({ runIn: { R: 61, S: 18 } })), '17:commit:4', 'a run-in of 61 squares starts now');
  assert.equal(chooseRulesBased(far, with_({ runIn: { R: 60, S: 18 } })), '17:commit:3');
  assert.equal(chooseRulesBased(far, with_({ holdFrom: { R: 8, S: 7 } })), '17:commit:4', 'holds nothing back');
  assert.equal(chooseRulesBased(far, with_({ holdFrom: { R: 6, S: 7 } })), '17:commit:2', 'holds back 6s too');
  assert.equal(chooseRulesBased(validateView(hand([2, 4, 9, 5], 'S')), with_({ holdFrom: { R: 7, S: 10 } })), '17:commit:3');
  assert.equal(chooseRulesBased(placeView([1, 2, 3, 4, 5]), with_({ placeFirst: 'S' })), '4:place:S:5');
  const draws = validateView(baseView({ you: { committed: {}, decks: {} }, legalActions: [{ id: '9:draw:R', type: 'draw', rider: 'R' }, { id: '9:draw:S', type: 'draw', rider: 'S' }] }));
  assert.equal(chooseRulesBased(draws, with_({ drawFirst: 'S' })), '9:draw:S');
  const pick = async () => assert.fail('the model was asked');
  assert.equal(await chooseFlammeRougeModel(placeView([3, 4]), pick, with_({ placeFirst: 'S' })), '4:place:S:4');
});

test('settings read from memory are checked, and anything out of range is refused', () => {
  const tuned = { runIn: { R: 30, S: 40 }, holdFrom: { R: 8, S: 10 }, placeFirst: 'S', drawFirst: 'R' };
  assert.deepEqual(checkFlammeRougeSettings({ ...tuned, later: 'ignored' }), tuned);
  assert.ok(Object.isFrozen(checkFlammeRougeSettings(tuned)));
  const d = defaultFlammeRougeSettings;
  for (const bad of [null, [], 'x', {}, { ...d, runIn: { R: -1, S: 3 } }, { ...d, runIn: { R: 1.5, S: 3 } }, { ...d, runIn: { R: 201, S: 3 } },
    { ...d, holdFrom: { R: 0, S: 7 } }, { ...d, holdFrom: { R: 7 } }, { ...d, placeFirst: 'X' }, { ...d, drawFirst: undefined }]) {
    assert.equal(checkFlammeRougeSettings(bad), null, JSON.stringify(bad));
  }
});

test('the settings are described in one plain line', () => {
  assert.equal(describeFlammeRougeSettings(defaultFlammeRougeSettings),
    'run-in from 14 squares out for the Rouleur and 18 for the Sprinteur, holding back cards of 7 or more until then, the Rouleur placed and drawn for first');
  assert.equal(describeFlammeRougeSettings({ runIn: { R: 30, S: 40 }, holdFrom: { R: 8, S: 6 }, placeFirst: 'S', drawFirst: 'R' }),
    'run-in from 30 squares out for the Rouleur and 40 for the Sprinteur, holding back nothing for the Rouleur and cards of 6 or more for the Sprinteur until then, ' +
    'the Sprinteur placed first and the Rouleur drawn for first');
});
