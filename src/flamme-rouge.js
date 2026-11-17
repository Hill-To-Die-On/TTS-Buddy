import { defaultResources } from './resources.js';
import { FlammeRougePlanner } from './fr-strategy.js';

// What Flamme Rouge needs from the PC once its Workshop table is loaded (docs/resource-awareness.md, decision 8).
export const flammeRougeResources = Object.freeze({ ...defaultResources });

// Flamme Rouge on its Workshop table: the view Buddy reads, and the two Buddies that act on it.
// Field names and meanings follow protocol version 1 in docs/workshop-attach.md.

const phases = new Set(['setup', 'placement', 'energy', 'moving', 'finished']);
const statuses = new Set(['running', 'paused', 'attention']);
const waits = new Set(['start', 'human-placement', 'human-cards', 'buddy', 'table', 'nothing']);
const actionTypes = new Set(['place', 'draw', 'commit']);
const kinds = ['R', 'S'];
const riderPattern = /^(human|buddy)-(R|S)$/;
const seatColours = new Set(['White', 'Brown', 'Red', 'Orange', 'Yellow', 'Green', 'Teal', 'Blue', 'Purple', 'Pink', 'Grey', 'Black']);
export const kindNames = { R: 'Rouleur', S: 'Sprinteur' };

function invalid() {
  throw Error('Invalid table view');
}
const int = (value, min = 0, max = 100000) => Number.isSafeInteger(value) && value >= min && value <= max;
const isRider = value => typeof value === 'string' && riderPattern.test(value);

// Lua's JSON encoder writes an empty list as {} and leaves out a missing one.
function list(value, max) {
  if (value === undefined || value === null) return [];
  if (Array.isArray(value)) return value.length <= max ? value : invalid();
  if (typeof value === 'object' && Object.keys(value).length === 0) return [];
  return invalid();
}

// Text from the table is shown to the player as one bounded plain line.
function line(value, max) {
  if (value === undefined || value === null) return '';
  if (typeof value !== 'string') invalid();
  return value.replace(/[\x00-\x1f\x7f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max).trim();
}

const card = value => int(value, 1, 20);

// A whitelisted copy of the agent's view. Anything not listed here is dropped, and anything listed
// that has the wrong shape refuses the whole view. The model prompt is built from this copy only.
export function validateView(view) {
  if (!view || typeof view !== 'object' || view.ok !== true || view.protocol !== 1 || view.game !== 'flamme-rouge' ||
      typeof view.matchId !== 'string' || !/^[A-Za-z0-9_.:-]{0,100}$/.test(view.matchId) || !int(view.revision) ||
      !phases.has(view.phase) || !statuses.has(view.status) || typeof view.busy !== 'boolean' ||
      !int(view.round, 0, 1000) || !waits.has(view.waitingFor)) {
    invalid();
  }
  const track = view.track;
  if (!track || !int(track.length, 1, 500) || !int(track.startArea, 1, track.length) || !int(track.finishLine, 1, track.length)) invalid();
  const maxPos = track.length + 20;

  const seat = value => value === undefined || value === null ? null : seatColours.has(value) ? value : invalid();
  if (view.seats !== undefined && view.seats !== null && typeof view.seats !== 'object') invalid();
  const seats = { human: seat(view.seats?.human), buddy: seat(view.seats?.buddy) };

  const riderIds = new Set();
  const riders = list(view.riders, 8).map(rider => {
    const match = riderPattern.exec(typeof rider?.id === 'string' ? rider.id : '');
    if (!match || riderIds.has(rider.id) || rider.team !== match[1] || rider.kind !== match[2] ||
        !int(rider.pos, 0, maxPos) || !int(rider.lane, 0, 2)) invalid();
    riderIds.add(rider.id);
    return { id: rider.id, team: rider.team, kind: rider.kind, pos: rider.pos, lane: rider.lane };
  });

  const humanCommitted = {};
  for (const kind of kinds) {
    const value = view.humanCommitted?.[kind] ?? false;
    humanCommitted[kind] = typeof value === 'boolean' ? value : invalid();
  }

  const you = view.you ?? {};
  if (typeof you !== 'object') invalid();
  let hand = null;
  if (you.hand !== undefined && you.hand !== null) {
    const cards = list(you.hand.cards, 4);
    if (!kinds.includes(you.hand.rider) || !cards.every(card)) invalid();
    hand = { rider: you.hand.rider, cards: [...cards] };
  }
  const committed = {};
  const decks = {};
  for (const kind of kinds) {
    const down = you.committed?.[kind];
    committed[kind] = down === undefined || down === null ? null : card(down) ? down : invalid();
    const deck = you.decks?.[kind];
    if (deck === undefined || deck === null) {
      decks[kind] = null;
    } else {
      const recycled = list(deck.recycled, 100);
      if (!int(deck.draw, 0, 100) || !recycled.every(card)) invalid();
      decks[kind] = { draw: deck.draw, recycled: [...recycled] };
    }
  }

  const actionIds = new Set();
  const legalActions = list(view.legalActions, 40).map(action => {
    if (!action || typeof action.id !== 'string' || !/^[\x21-\x7e]{1,60}$/.test(action.id) || actionIds.has(action.id) ||
        !actionTypes.has(action.type) || !kinds.includes(action.rider)) invalid();
    actionIds.add(action.id);
    const { id, type, rider } = action;
    if (type === 'place') return int(action.square, 1, track.length) ? { id, type, rider, square: action.square } : invalid();
    if (type === 'draw') return { id, type, rider };
    return int(action.slot, 1, 4) && card(action.card) ? { id, type, rider, slot: action.slot, card: action.card } : invalid();
  });

  let lastRound = null;
  if (view.lastRound !== undefined && view.lastRound !== null) {
    const round = view.lastRound;
    if (typeof round !== 'object' || !int(round.round, 0, 1000)) invalid();
    lastRound = {
      round: round.round,
      moves: list(round.moves, 8).map(move => isRider(move?.rider) && card(move.card) && int(move.from, 0, maxPos) && int(move.to, 0, maxPos)
        ? { rider: move.rider, card: move.card, from: move.from, to: move.to }
        : invalid()),
      exhausted: list(round.exhausted, 8).map(id => isRider(id) ? id : invalid()),
    };
  }

  const announcements = list(view.announcements, 50).map(item => int(item?.seq)
    ? { seq: item.seq, text: line(item.text, 300) }
    : invalid());
  const winner = view.winner === undefined || view.winner === null ? null : ['human', 'buddy'].includes(view.winner) ? view.winner : invalid();
  const finishOrder = view.finishOrder === undefined || view.finishOrder === null
    ? null
    : list(view.finishOrder, 8).map(id => isRider(id) ? id : invalid());

  return {
    protocol: 1, game: 'flamme-rouge', matchId: view.matchId, revision: view.revision,
    phase: view.phase, status: view.status, busy: view.busy, round: view.round, waitingFor: view.waitingFor,
    note: line(view.note, 300), seats,
    track: { length: track.length, startArea: track.startArea, finishLine: track.finishLine },
    riders, humanCommitted, you: { hand, committed, decks }, legalActions, lastRound, announcements, winner, finishOrder,
  };
}

// The rules-based Buddy's settings (docs/game-memory.md, measured settings). The defaults are the numbers it has
// always used; a tuned set from the game's memory may replace them.
// - runIn: how many squares from crossing the line each rider starts spending its biggest card.
// - holdFrom: before the run-in, cards of this value or more are held back (the "highest below 7" rule).
// - placeFirst, drawFirst: which rider takes the frontmost start square, and which is drawn for first.
// - plan (optional, off unless true): the planned player (docs/strategy.md, section 1.4) steers the card choices. Its
//   run-in and hold-back come from the plan, worked out from the cards left, instead of runIn and holdFrom.
export const defaultFlammeRougeSettings = Object.freeze({
  runIn: Object.freeze({ R: 14, S: 18 }),
  holdFrom: Object.freeze({ R: 7, S: 7 }),
  placeFirst: 'R',
  drawFirst: 'R',
});
const settingLimits = { runIn: [0, 200], holdFrom: [1, 21] };
const biggestCard = { R: 7, S: 9 };

// A whitelisted, frozen copy of settings read from memory, or null if anything is missing or out of range.
export function checkFlammeRougeSettings(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  const pair = name => {
    const [min, max] = settingLimits[name];
    const entry = value[name];
    if (!entry || typeof entry !== 'object' || !kinds.every(kind => Number.isInteger(entry[kind]) && entry[kind] >= min && entry[kind] <= max)) return null;
    return Object.freeze({ R: entry.R, S: entry.S });
  };
  const runIn = pair('runIn');
  const holdFrom = pair('holdFrom');
  if (!runIn || !holdFrom || !kinds.includes(value.placeFirst) || !kinds.includes(value.drawFirst)) return null;
  if (value.plan !== undefined && typeof value.plan !== 'boolean') return null;
  return Object.freeze({ runIn, holdFrom, placeFirst: value.placeFirst, drawFirst: value.drawFirst, ...(value.plan !== undefined && { plan: value.plan }) });
}

// One plain phrase for the start-up line and the tuner.
export function describeFlammeRougeSettings(settings) {
  const held = kind => settings.holdFrom[kind] > biggestCard[kind] ? 'nothing' : `cards of ${settings.holdFrom[kind]} or more`;
  const holding = held('R') === held('S') ? `holding back ${held('R')}` : `holding back ${held('R')} for the Rouleur and ${held('S')} for the Sprinteur`;
  const first = settings.placeFirst === settings.drawFirst
    ? `the ${kindNames[settings.placeFirst]} placed and drawn for first`
    : `the ${kindNames[settings.placeFirst]} placed first and the ${kindNames[settings.drawFirst]} drawn for first`;
  const described = `run-in from ${settings.runIn.R} squares out for the Rouleur and ${settings.runIn.S} for the Sprinteur, ${holding} until then, ${first}`;
  return settings.plan === true ? `the planned player, with its run-in worked out from the cards left; otherwise ${described}` : described;
}

const position = (view, id) => view.riders.find(rider => rider.id === id)?.pos ?? 0;
const squaresToCross = (view, kind) => view.track.finishLine + 1 - position(view, 'buddy-' + kind);

// runIn and holdFrom are this rider's: the settings' fixed numbers, or the plan's from the cards left.
function chooseCard(view, options, { runIn, holdFrom }) {
  const kind = options[0].rider;
  const lowest = list => list.reduce((best, option) => option.card < best.card ? option : best);
  const highest = list => list.reduce((best, option) => option.card > best.card ? option : best);
  const top = highest(options);
  const toCross = squaresToCross(view, kind);
  if (top.card >= toCross || toCross <= runIn) return top;
  const small = options.filter(option => option.card < holdFrom);
  return small.length ? highest(small) : lowest(options);
}
const fixedNumbers = (settings, kind) => ({ runIn: settings.runIn[kind], holdFrom: settings.holdFrom[kind] });

// Deterministic and sensible: the frontmost free start squares, one rider first; draws for one rider first;
// big cards kept for the run-in; the biggest card once it crosses the line. The numbers come from its settings.
// It only ever returns the ID of one of the offered actions.
export function chooseRulesBased(view, settings = defaultFlammeRougeSettings) {
  if (settings.plan === true) return choosePlanned(view, settings);
  const actions = view.legalActions;
  if (!actions.length) throw Error('No legal action');
  const order = first => rider => rider === first ? 0 : 1;
  const places = actions.filter(action => action.type === 'place');
  if (places.length) {
    const rank = order(settings.placeFirst);
    return [...places].sort((a, b) => b.square - a.square || rank(a.rider) - rank(b.rider))[0].id;
  }
  const draws = actions.filter(action => action.type === 'draw');
  if (draws.length) {
    const rank = order(settings.drawFirst);
    return [...draws].sort((a, b) => rank(a.rider) - rank(b.rider))[0].id;
  }
  const commits = actions.filter(action => action.type === 'commit');
  return commits.length ? chooseCard(view, commits, fixedNumbers(settings, commits[0].rider)).id : actions[0].id;
}

// The planned player (docs/strategy.md, section 1.4; phase S9). Plans steer; the floor chooses: placement and draws
// are the rules-based Buddy's, and for a card the floor scores each offered card as the rules-based Buddy would (a
// point for its pick), with the run-in and hold-back from the plan's energy schedule instead of fixed numbers, and adds
// the plan's steer term for that card (its chance of winning from the planner's rollouts, and a bonus if the schedule
// picks it). The planner sees only this validated view. If it fails, the rules-based choice stands.
let sharedPlanner = null;
export function choosePlanned(view, settings = defaultFlammeRougeSettings, planner = null) {
  const plain = { ...settings, plan: false };
  const commits = view.legalActions.filter(action => action.type === 'commit');
  if (!commits.length) return chooseRulesBased(view, plain);
  let advice = null;
  try {
    planner ??= sharedPlanner ??= new FlammeRougePlanner();
    advice = planner.advise(view);
  } catch {
    return chooseRulesBased(view, plain);
  }
  const kind = commits[0].rider;
  const schedule = advice?.plan?.schedule?.[kind];
  if (!schedule) return chooseRulesBased(view, plain);
  // A run-in the plan leaves open (null) means the biggest card every round: a breakaway.
  const numbers = { runIn: schedule.runIn ?? Infinity, holdFrom: schedule.hold };
  const floorPick = chooseCard(view, commits, numbers);
  const term = card => advice.cards.find(option => option.card === card)?.term ?? 0;
  let best = null;
  let bestScore = -Infinity;
  for (const option of commits) {
    const score = (option.id === floorPick.id ? 1 : 0) + term(option.card);
    if (score > bestScore) { best = option; bestScore = score; }
  }
  return best.id;
}

const optionLetter = index => String.fromCharCode(65 + index);

function riderPhrase(view, rider) {
  const owner = rider.team === 'buddy' ? 'your' : "the human's";
  return `${owner} ${kindNames[rider.kind]} ${rider.pos > 0 ? 'on square ' + rider.pos : 'not yet placed'}`;
}

// The lettered question for a local model, built only from the validated view. Table text (the note
// and announcements) is left out, so nothing but listed numbers and names reaches the prompt.
export function flammeRougeQuestion(view) {
  const seen = new Set();
  const options = view.legalActions
    .filter(action => action.type === 'commit')
    .sort((a, b) => a.card - b.card || a.slot - b.slot)
    .filter(action => !seen.has(action.card) && seen.add(action.card));
  if (options.length < 1 || options.length > 26) throw Error('Invalid table view');
  const kind = options[0].rider;
  const other = kind === 'R' ? 'S' : 'R';
  const toCross = squaresToCross(view, kind);
  const deck = view.you.decks[kind];
  const facts = [
    'You are Buddy, racing a team of two cyclists against a human in Flamme Rouge.',
    'Each card moves a rider that many squares. The first rider across the finish line wins; if several cross in the same round, the one furthest past the line wins.',
    'A rider who ends a round with an empty square in front takes an exhaustion card worth 2. A rider who ends with exactly one empty square before the rider ahead is pulled up behind it.',
    'Good play keeps big cards for the final sprint and crosses the line as soon as a card allows it.',
    `The finish line is after square ${view.track.finishLine}.`,
    `Riders: ${view.riders.map(rider => riderPhrase(view, rider)).join(', ')}.`,
    `You are choosing a card for your ${kindNames[kind]} on square ${position(view, 'buddy-' + kind)}. It needs ${toCross} squares to cross the line.`,
    deck ? `Its deck has ${deck.draw} cards to draw. Recycled cards: ${deck.recycled.length ? deck.recycled.join(', ') : 'none'}.` : '',
    view.you.committed[other] ? `Your ${kindNames[other]} already has a ${view.you.committed[other]} face down.` : '',
    'Options:',
    ...options.map((option, index) => `${optionLetter(index)}: play the ${option.card}${option.card >= toCross ? ' (crosses the line)' : ''}`),
    'Return JSON with choice equal to one letter.',
  ];
  return {
    prompt: facts.filter(Boolean).join('\n'),
    letters: options.map((_, index) => optionLetter(index)),
    name: 'flamme_rouge_turn',
    actions: options.map(option => option.id),
  };
}

// The local-model Buddy chooses its cards. Placement and draws follow the rules-based Buddy, and a
// card choice with only one distinct value is played without asking.
export async function chooseFlammeRougeModel(view, pick, settings = defaultFlammeRougeSettings) {
  if (!view.legalActions.length) throw Error('No legal action');
  if (!view.legalActions.every(action => action.type === 'commit')) return chooseRulesBased(view, settings);
  const question = flammeRougeQuestion(view);
  if (question.actions.length === 1) return question.actions[0];
  const index = question.letters.indexOf(await pick(question));
  if (index < 0) throw Error('Invalid model response');
  return question.actions[index];
}

const phaseNames = {
  setup: 'setting up', placement: 'placing riders', energy: 'choosing cards', moving: 'riders moving', finished: 'race finished',
};
const waitingNames = {
  start: 'Type start to begin the race.',
  'human-placement': 'Waiting for you to place your riders. Type ready when they are on the start squares.',
  'human-cards': 'Waiting for your cards. Type reveal when both are face down.',
  buddy: 'Buddy is choosing.',
  table: 'Pieces are moving.',
  nothing: '',
};

// A public summary for the status command. Buddy's own hand stays private.
export function describeView(view) {
  const riders = view.riders.map(rider =>
    `${rider.team === 'buddy' ? "Buddy's" : 'your'} ${kindNames[rider.kind]} ${rider.pos > 0 ? rider.pos : 'not placed'}`).join(', ');
  const status = view.status === 'paused' ? ' The table is paused.' : view.status === 'attention' ? ' The table needs attention.' : '';
  const winner = view.winner ? ` Winner: ${view.winner === 'buddy' ? 'Buddy' : 'you'}.` : '';
  return [
    `${view.round > 0 ? `Round ${view.round}: ` : ''}${phaseNames[view.phase]}.${riders ? ' ' + riders.charAt(0).toUpperCase() + riders.slice(1) + '.' : ''}${winner}${status}`,
    waitingNames[view.waitingFor],
    view.note,
  ].filter(Boolean).join(' ');
}
