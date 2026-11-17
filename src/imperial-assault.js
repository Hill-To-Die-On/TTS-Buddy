import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { agentBundle, repositoryRoot } from './agent.js';
import { saveCampaign } from './ia-campaign.js';
import { defaultResources } from './resources.js';

// Imperial Assault on protocol version 2 (docs/multi-seat.md): the views Buddy reads from the table agent
// (tts/imperial-assault/agent/), the words it says, its players and the campaign kept for a play group.
//
// Black is the Imperial seat, always Buddy, the Empire and games master. Its view alone carries the Empire's secrets
// (you.reserved, you.events, the campaign record, a decision's options); only its player and the campaign keeper read
// it, and nothing from it is said in the Buddy window, which the person at the computer, a Rebel, reads. A Rebel seat
// may be a Buddy too: it reads only its own seat's view, like any Rebel. Buddy's players run on the table beside the
// rules (tts/imperial-assault/player/), so each Buddy seat's view carries its player's pick as suggested; Black's
// bigger choices also come as a lettered question that a stronger model or a desktop assistant may answer.

export const imperialAssaultResources = Object.freeze({ ...defaultResources });

const colours = new Set(['Black', 'Blue', 'Red', 'Green', 'Purple']);
const controllers = new Set(['person', 'buddy', 'empty']);
// setup: the mod's own campaign setup is under way on the table (tts/imperial-assault/agent/setup.lua).
const phases = new Set(['setup', 'seating', 'playing', 'campaign', 'finished']);
const statuses = new Set(['running', 'paused']);
const waitKinds = new Set(['turn', 'decision', 'campaign', 'consent']);
const sides = new Set(['imperial', 'rebel']);
// Every kind of choice the tactics make (tactics/rules.lua, T.legal), the mission's decisions, the stage and the setup.
// card: a class card or ability card used (Tactical Movement, Wookiee Fortitude); choose, push and place: answers to an
// ability's prompt.
const actionTypes = new Set(['setup', 'activate', 'move', 'spend', 'strain', 'attack', 'interact', 'rest', 'recover', 'special',
  'surges', 'reroll', 'cleave', 'ordered', 'followAttack', 'endOfRound', 'end', 'decide', 'campaign', 'consent', 'card', 'choose',
  'push', 'place']);
export const heroNames = { fenn: 'Fenn Signis', gaarkhan: 'Gaarkhan', diala: 'Diala Passil', jyn: 'Jyn Odan', mak: "Mak Eshka'rey", gideon: 'Gideon Argus' };
export const imperialSeat = 'Black';

// why: what could not be read, said in the Buddy window once (src/multi-seat.js).
function invalid(why) {
  throw Error(why ? `Invalid table view: ${why}` : 'Invalid table view');
}
const int = (value, min = 0, max = 100000) => Number.isSafeInteger(value) && value >= min && value <= max;
const id = value => typeof value === 'string' && /^[A-Za-z~][A-Za-z0-9 ._:,|~'-]{0,79}$/.test(value);
const key = value => typeof value === 'string' && /^[a-z][A-Za-z0-9-]{0,39}$/.test(value);
const colour = value => typeof value === 'string' && colours.has(value);
const square = value => typeof value === 'string' && /^\d{1,2},\d{1,2}(:\d+x\d+)?$/.test(value);
const letter = value => typeof value === 'string' && /^[A-Z]$/.test(value);
const asId = value => id(value) ? value : invalid();
const asKey = value => key(value) ? value : invalid();
const asColour = value => colour(value) ? value : invalid();
const orNull = (value, check) => value === undefined || value === null ? null : check(value);

// Lua's JSON encoder writes an empty list as {} and leaves out a missing one.
function list(value, max) {
  if (value === undefined || value === null) return [];
  if (Array.isArray(value)) return value.length <= max ? value : invalid();
  if (typeof value === 'object' && Object.keys(value).length === 0) return [];
  return invalid();
}
function line(value, max) {
  if (value === undefined || value === null) return '';
  if (typeof value !== 'string') invalid();
  return value.replace(/[\x00-\x1f\x7f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max).trim();
}
const lines = (value, max, length) => list(value, max).map(item => line(item, length));
const count = (value, max = 100000) => int(value ?? 0, 0, max) ? value ?? 0 : invalid();

function validateState(state) {
  if (state === undefined || state === null) return null;
  if (typeof state !== 'object' || Array.isArray(state)) invalid();
  const figures = list(state.figures, 80).map(f => ({
    id: asId(f?.id), name: line(f.name, 60), unit: line(f.unit, 60), side: sides.has(f.side) ? f.side : invalid(),
    seat: orNull(f.seat, asColour), at: orNull(f.at, value => square(value) ? value : invalid()), square: orNull(f.square, value => square(value) ? value : invalid()),
    damage: int(f.damage, 0, 100) ? f.damage : invalid(), health: int(f.health, 1, 100) ? f.health : invalid(),
    strain: count(f.strain, 100), endurance: orNull(f.endurance, value => int(value, 0, 100) ? value : invalid()),
    conditions: list(f.conditions, 8).map(asKey), wounded: f.wounded === true, alive: f.alive === true,
  }));
  const objects = list(state.objects, 40).map(o => ({
    id: asId(o?.id), kind: asKey(o.kind), at: orNull(o.at, value => square(value) ? value : invalid()), destroyed: o.destroyed === true,
    open: o.open === true, health: orNull(o.health, value => int(value, 0, 100) ? value : invalid()), damage: count(o.damage, 100),
  }));
  const points = list(state.points, 40).map(p => ({
    id: asId(p?.id), kind: asKey(p.kind), colour: orNull(p.colour, asKey), at: square(p.at) ? p.at : invalid(), active: p.active === true,
  }));
  const active = state.active == null ? null : {
    figure: asId(state.active.figure), name: line(state.active.name, 60),
    actionsLeft: int(state.active.actionsLeft, 0, 5) ? state.active.actionsLeft : invalid(), movement: count(state.active.movement, 50),
  };
  return {
    threat: int(state.threat, 0, 20) ? state.threat : invalid(), threatLevel: int(state.threatLevel, 0, 10) ? state.threatLevel : invalid(),
    round: int(state.round, 0, 100) ? state.round : invalid(), figures, objects, points, active,
    lastRoll: state.lastRoll == null ? null : { attack: line(state.lastRoll.attack, 300), defence: line(state.lastRoll.defence, 300) },
    crates: count(state.crates, 20),
  };
}

function validateMission(info) {
  if (info === undefined || info === null) return null;
  if (typeof info !== 'object' || Array.isArray(info)) invalid();
  return { id: asKey(info.id), name: line(info.name, 60), intro: line(info.intro, 600), rules: lines(info.rules, 30, 300), goals: lines(info.goals, 10, 300), fired: lines(info.fired, 30, 300) };
}

function validateResult(result) {
  if (result === undefined || result === null) return null;
  if (typeof result !== 'object' || Array.isArray(result)) invalid();
  return {
    mission: asKey(result.mission), winner: ['rebels', 'empire', 'none'].includes(result.winner) ? result.winner : invalid(),
    ending: asKey(result.ending), round: int(result.round, 1, 100) ? result.round : invalid(),
    effects: list(result.effects, 30).map(e => ({
      kind: asKey(e?.kind), ...(e.card != null && { card: line(e.card, 60) }),
      ...(e.perHero != null && { perHero: count(e.perHero) }), ...(e.amount != null && { amount: count(e.amount) }), ...(e.each != null && { each: count(e.each, 100) }),
    })),
    heroes: list(result.heroes, 4).map(h => ({ hero: asKey(h?.hero), seat: asColour(h.seat) })),
    crates: count(result.crates, 20),
  };
}

// The campaign as everyone may see it (the agent's campaignView, from IACampaign.rebelView): never the agenda cards
// or the side mission deck. The Empire's class, XP, class cards and rewards are open information (Rules Reference Guide).
function validateCampaign(c) {
  if (c === undefined || c === null) return null;
  if (typeof c !== 'object' || Array.isArray(c)) invalid();
  return {
    group: orNull(c.group, value => typeof value === 'string' && /^[a-z0-9][a-z0-9-]{0,39}$/.test(value) ? value : invalid()),
    stage: int(c.stage, 1, 100) ? c.stage : invalid(), step: asKey(c.step), credits: count(c.credits), influence: count(c.influence),
    heroes: list(c.heroes, 4).map(h => ({ hero: asKey(h?.hero), xp: count(h.xp, 1000), items: list(h.items, 40).map(asId), classCards: list(h.classCards, 40).map(asId) })),
    imperial: c.imperial === undefined || c.imperial === null ? null : {
      class: orNull(c.imperial.class, asKey), xp: count(c.imperial.xp, 1000),
      classCards: list(c.imperial.classCards, 40).map(asId), rewards: list(c.imperial.rewards, 40).map(asId),
    },
    played: list(c.played, 60).map(x => ({ mission: asKey(x?.mission), winner: ['rebel', 'imperial', 'none'].includes(x?.winner) ? x.winner : invalid() })),
    activeSide: list(c.activeSide, 20).map(asKey), current: orNull(c.current, asKey), need: orNull(c.need, asKey),
    winner: orNull(c.winner, value => value === 'rebel' || value === 'imperial' ? value : invalid()), summary: line(c.summary, 300),
  };
}

export function validateImperialAssaultPublic(view) {
  if (!view || typeof view !== 'object' || view.ok !== true || view.protocol !== 2 || view.game !== 'imperial-assault' ||
      typeof view.matchId !== 'string' || !/^[A-Za-z0-9_.:-]{0,100}$/.test(view.matchId) || !int(view.revision) ||
      !phases.has(view.phase) || !statuses.has(view.status) || typeof view.busy !== 'boolean' || !int(view.round, 0, 1000)) {
    invalid();
  }
  const seats = list(view.seats, 5).map(seat => ({
    colour: asColour(seat?.colour), controller: controllers.has(seat.controller) ? seat.controller : invalid(),
    hero: orNull(seat.hero, asKey), team: seat.team === 'empire' || seat.team === 'rebels' ? seat.team : invalid(),
    side: sides.has(seat.side) ? seat.side : invalid(),
  }));
  const turn = view.turn == null ? null : {
    seat: orNull(view.turn.seat, asColour), side: sides.has(view.turn.side) ? view.turn.side : invalid(),
    figure: orNull(view.turn.figure, value => line(value, 60)), actionsLeft: orNull(view.turn.actionsLeft, value => int(value, 0, 5) ? value : invalid()),
    step: asKey(view.turn.step ?? 'activation'),
  };
  return {
    protocol: 2, game: 'imperial-assault', mission: asKey(view.mission), matchId: view.matchId, revision: view.revision, phase: view.phase,
    status: view.status, busy: view.busy, round: view.round, note: line(view.note, 300), seats, turn,
    waitingFor: list(view.waitingFor, 8).map(wait => ({ seat: asColour(wait?.seat), kind: waitKinds.has(wait.kind) ? wait.kind : invalid() })),
    missionInfo: validateMission(view.missionInfo), state: validateState(view.state),
    announcements: list(view.announcements, 60).map(item => int(item?.seq) ? { seq: item.seq, text: line(item.text, 400) } : invalid()),
    winner: ['rebels', 'empire', 'none'].includes(view.winner) ? view.winner : view.winner == null ? null : invalid(),
    result: validateResult(view.result), campaign: validateCampaign(view.campaign),
    // The mod's own campaign setup is on the table (its organisers decide the seats).
    modSetup: view.modSetup === true,
    // Read by the version 2 loop; Imperial Assault has no tutorial or guided pauses yet.
    guide: null, tutorial: null, guided: null,
  };
}

function validateAction(action) {
  if (!action || typeof action.id !== 'string' || !/^[\x21-\x7e]{1,60}$/.test(action.id)) invalid('a choice without a proper id');
  if (!actionTypes.has(action.type)) invalid(`an action of a kind Buddy doesn't know (${String(action.type).replace(/[^\w-]/g, '').slice(0, 30)})`);
  const out = { id: action.id, type: action.type, label: line(action.label, 160) };
  const copy = (field, check) => { if (action[field] !== undefined && action[field] !== null) out[field] = check(action[field]); };
  copy('figure', asId); copy('group', asId); copy('target', asId); copy('hero', asKey);
  copy('to', value => square(value) ? value : invalid()); copy('square', value => square(value) ? value : invalid());
  copy('space', value => square(value) ? value : invalid());
  copy('condition', asKey); copy('ability', asKey); copy('with', asKey); copy('kind', asKey);
  copy('card', asKey);
  // A number in a list, or a word a card or prompt answers with (Wookiee Fortitude's heal, a condition's name).
  copy('option', value => int(value, 1, 40) || (typeof value === 'string' && /^[A-Za-z][A-Za-z0-9 _-]{0,39}$/.test(value)) ? value : invalid(`a choice's option ${typeof value}`));
  copy('letter', value => letter(value) ? value : invalid());
  copy('cost', value => count(value)); copy('answer', value => value === 'yes' || value === 'no' ? value : invalid());
  copy('needsConsentFrom', asColour);
  copy('spend', value => list(value, 10).map(n => int(n, 1, 20) ? n : invalid()));
  return out;
}

function validateQuestion(q, ids) {
  if (q === undefined || q === null) return null;
  if (typeof q !== 'object' || Array.isArray(q)) invalid();
  const options = list(q.options, 26).map(o => letter(o?.letter) ? { letter: o.letter, text: line(o.text, 200) } : invalid());
  if (options.length > ids) invalid();
  return { kind: asKey(q.kind), text: line(q.text, 300), options, answer: letter(q.answer) && options.some(o => o.letter === q.answer) ? q.answer : invalid() };
}

// A seat's view: the public view plus that seat's choices. Black's also carries the Empire's secrets, the campaign
// record (for the keeper to save) and the lettered question; a Rebel's never does. It must be the seat Buddy asked for.
export function validateImperialAssaultSeatView(view, seat) {
  const out = validateImperialAssaultPublic(view);
  if (view.seat !== seat) invalid();
  const ids = new Set();
  const legalActions = list(view.legalActions, 600).map(action => {
    const checked = validateAction(action);
    if (ids.has(checked.id)) invalid();
    ids.add(checked.id);
    return checked;
  });
  const decision = view.decision == null ? null : {
    kind: asKey(view.decision.kind), prompt: line(view.decision.prompt, 300), options: list(view.decision.options, 600).map(validateAction),
  };
  let you = {};
  let question = null;
  if (seat === imperialSeat) {
    if (view.you && typeof view.you === 'object' && !Array.isArray(view.you)) {
      you = {
        reserved: list(view.you.reserved, 20).map(r => ({ unit: asKey(r?.unit), name: line(r.name, 60) })),
        events: list(view.you.events, 30).map(e => ({ id: asKey(e?.id), text: line(e.text, 300), fired: e.fired === true })),
        // Rules switched off and endings not yet revealed: the Empire knows them, the Rebels don't.
        keptRules: list(view.you.keptRules, 30).map(r => ({ id: asKey(r?.id), text: line(r.text, 300) })),
        keptEndings: list(view.you.keptEndings, 30).map(e => ({ id: asKey(e?.id), text: line(e.text, 300) })),
        record: typeof view.you.record === 'string' && view.you.record.length < 400000 ? view.you.record : null,
      };
    }
    question = validateQuestion(view.question, legalActions.length);
  }
  const suggested = typeof view.suggested === 'string' && ids.has(view.suggested) ? view.suggested : null;
  return { ...out, seat, you, legalActions, decision, question, suggested, reason: line(view.reason, 300) };
}

// Players ---------------------------------------------------------------------------------------------------------
// A Buddy seat plays its own player's pick, made on the table (view.suggested), or the first legal choice.
export function chooseSuggested(view) {
  if (view.suggested && view.legalActions.some(action => action.id === view.suggested)) return view.suggested;
  return view.legalActions[0]?.id ?? view.decision?.options[0]?.id ?? null;
}
export const chooseImperialStub = chooseSuggested;

// A plain scripted Rebel, for wiring tests only: attack, open a door, activate; otherwise end the activation.
const rebelOrder = ['attack', 'interact', 'activate', 'surges', 'reroll', 'cleave', 'followAttack', 'ordered', 'decide', 'end'];
export function chooseRebelScripted(view) {
  for (const type of rebelOrder) {
    const found = view.legalActions.find(action => action.type === type);
    if (found) return found.id;
  }
  return view.legalActions[0]?.id ?? null;
}

// Black's bigger choice as a question for a stronger model or a desktop assistant (the route Horrified's lettered
// questions take): the table's own options, with Buddy's Imperial player's answer named. Built only from Black's view.
// Said instead of the usual assistant privacy line: Black's player sees what the Rebels must not.
export const imperialPrivacyLine = "Buddy's Imperial player sees the Empire's secrets: its reserves, mission rules and endings not yet in play, " +
  "and its agenda cards. Keep the desktop assistant's window and the question page out of the Rebels' sight. Buddy does not print " +
  "the assistant's reasons or the question page's address here while it plays Imperial Assault.";

// The start-up line about the assistant port, without the question page's address (its key opens Black's questions).
export const imperialBrainLine = brain =>
  `Buddy is listening for a desktop assistant on ${brain.url}. The question page's address and key are in ${brain.file}; ` +
  "open it only where the Rebels can't see it.";

// A Rebel seat plays Buddy's rules-based Rebel teammate only. The one model or desktop assistant Buddy has also plays
// the Empire, so sending it a Rebel seat's questions would mix the two sides. Returns the reason, or null.
export function rebelSeatProblem(seats) {
  for (const [colour, kind] of Object.entries(seats?.players ?? {})) {
    if (colour !== 'Black' && (kind === 'model' || kind === 'assistant')) {
      return `${colour}=buddy:${kind} can't be used in Imperial Assault: the model or desktop assistant also plays the Empire and sees ` +
        `its secrets, so a Rebel Buddy plays with its own rules-based teammate. Write ${colour}=buddy or ${colour}=buddy:rules.`;
    }
  }
  return null;
}

export function imperialQuestion(view) {
  const q = view.question;
  if (!q) return null;
  const facts = [
    'You are Buddy, playing the Galactic Empire and running the mission as games master in Imperial Assault, a tactical board game against the Rebel heroes.',
    "Keep the Empire's secrets: this question may show reserves, hidden rules or agenda cards the Rebels must not learn. Don't repeat them in a reason or anywhere the Rebels may read; give no reason at all if it would give one away.",
    `Mission: ${view.missionInfo?.name ?? view.mission}, round ${view.round}${view.state ? `, threat ${view.state.threat}` : ''}.`,
    ...(view.missionInfo?.goals ?? []).map(goal => `Goal: ${goal}`),
    `${q.text} Buddy's rules-based player would choose ${q.answer}.`,
    'Options:',
    ...q.options.map(o => `${o.letter}: ${o.text}`),
    'Return JSON with choice equal to one letter.',
  ];
  return { prompt: facts.join('\n'), letters: q.options.map(o => o.letter), name: 'imperial_assault_choice', answer: q.answer };
}

// Black's player: the question goes to pick (a local model or desktop assistant) when there is one; an answer that
// isn't one of the letters falls back to the rules-based answer, so it can never make an illegal choice.
export async function chooseImperial(view, pick) {
  const question = pick ? imperialQuestion(view) : null;
  if (question && question.letters.length > 1) {
    let answer = null;
    try {
      answer = await pick(question);
    } catch {
      answer = null;
    }
    const index = question.letters.indexOf(answer);
    const chosen = view.legalActions[index >= 0 ? index : question.letters.indexOf(question.answer)];
    if (chosen) return chosen.id;
  }
  return chooseSuggested(view);
}

// Words -----------------------------------------------------------------------------------------------------------
const lowerFirst = text => text ? text[0].toLowerCase() + text.slice(1) : text;
export function seatLabel(view, colour) {
  const seat = view.seats.find(entry => entry.colour === colour);
  if (seat?.side === 'imperial') return `${colour} (Buddy, the Empire)`;
  const who = seat?.controller === 'person' ? 'a person' : 'Buddy';
  return `${colour} (${who}${seat?.hero ? ', ' + (heroNames[seat.hero] ?? seat.hero) : ''})`;
}

const verbs = new Set(['Move', 'Deploy', 'Reinforce', 'End', 'Spend', 'Surges', 'No', 'Reroll', 'Done', 'Cleave', 'Play', 'Buy', 'Take', 'Draw', 'Give']);
export function describeImperialAssaultAction(view, action) {
  const label = action.label || action.type;
  if (action.type === 'activate') return `activates ${label.replace(/^Activate /, '')}`;
  // Between missions the Empire's class cards are open information and are named; an agenda card stays secret, so for
  // the rest the Buddy window says only that it chose.
  if (action.type === 'campaign' && view.seat === imperialSeat) {
    return action.kind === 'classCard' && /^Take the class card /.test(label) ? `chooses: ${lowerFirst(label)}` : 'makes its choice between missions';
  }
  if (verbs.has(label.split(' ')[0])) return `chooses: ${lowerFirst(label)}`;
  return `chooses: ${label}`;
}

export function describeImperialAssaultPublic(view) {
  if (view.phase === 'campaign' && view.campaign) return view.campaign.summary || 'Between missions.';
  const name = view.missionInfo?.name ?? 'The mission';
  if (view.phase === 'seating' || !view.state) return `${name} has not started yet. Choose the Rebel seats and their heroes, then type start.`;
  const s = view.state;
  const terminals = s.objects.filter(o => o.kind === 'terminal');
  const left = terminals.filter(o => !o.destroyed).length;
  const winner = view.winner === 'rebels' ? ' The Rebels won.' : view.winner === 'empire' ? ' The Empire won.' : view.winner === 'none' ? ' It ended with no winner.' : '';
  const turn = view.turn?.seat ? ` Waiting for ${seatLabel(view, view.turn.seat)}${view.turn.figure ? ` (${view.turn.figure})` : ''}.` : '';
  return `${name}, round ${view.round}. Threat ${s.threat}, threat level ${s.threatLevel}.${terminals.length ? ` Terminals left: ${left} of ${terminals.length}.` : ''}${turn}${winner}`;
}

const publicAction = action => Object.fromEntries(['type', 'label', 'figure', 'group', 'to', 'target', 'condition', 'ability', 'option', 'kind', 'hero']
  .filter(field => action[field] !== undefined).map(field => [field, action[field]]));

export const imperialAssaultAdapter = {
  game: 'imperial-assault',
  title: 'Imperial Assault',
  validatePublic: validateImperialAssaultPublic,
  validateSeatView: validateImperialAssaultSeatView,
  describe: describeImperialAssaultPublic,
  label: seatLabel,
  heroName: hero => heroNames[hero] ?? hero,
  actionText: describeImperialAssaultAction,
  consentText: (view, action) => lowerFirst(action.label),
  // A blank line, the mission, and what to do about it, one short line each (src/console-format.js).
  // After the mod's own setup the organisers have decided the seats and heroes: only start is left.
  seatingLine: view => view.modSetup
    ? ['', `${view.missionInfo?.name ?? 'The mission'} is ready to start.`, "  Type start, or press Start the mission on Buddy's board."]
    : ['', `${view.missionInfo?.name ?? 'The mission'} has not started yet.`,
      '  Choose the Rebel seats and heroes on the table, or with seat <colour> <role>.', '  Black is Buddy, the Empire and games master.',
      '  Type start when the seats are set.'],
  finishLine: view => view.campaign?.winner
    ? `The campaign is over: the ${view.campaign.winner === 'rebel' ? 'Rebels' : 'Empire'} won.`
    : view.winner === 'rebels' ? `${view.missionInfo?.name ?? 'The mission'} is over: the Rebels won.`
      : view.winner === 'none' ? `${view.missionInfo?.name ?? 'The mission'} is over, scored, with no winner.`
        : `${view.missionInfo?.name ?? 'The mission'} is over: the Empire won.`,
  // History holds only what the table showed everyone: the Empire's move once made (and between missions not even
  // that), never its view.
  actRecord: (view, seat, action, time = new Date().toISOString()) => ({
    time, game: 'imperial-assault', type: 'act', matchId: view.matchId, revision: view.revision, round: view.round, seat,
    mission: view.mission, action: action.type === 'campaign' && seat === imperialSeat ? { type: 'campaign' } : publicAction(action),
  }),
  finishRecord: (view, time = new Date().toISOString()) => ({
    time, game: 'imperial-assault', type: 'finish', matchId: view.matchId, revision: view.revision, round: view.round, mission: view.mission,
    winner: view.winner, result: view.result, note: view.note, campaign: view.campaign ? { group: view.campaign.group, stage: view.campaign.stage, winner: view.campaign.winner } : null,
    seats: view.seats.map(seat => ({ colour: seat.colour, controller: seat.controller, hero: seat.hero })),
  }),
};

// The campaign keeper -------------------------------------------------------------------------------------------------
// The two files a mission needs on the table (its mission and its grid), as one chunk to install. The base agent
// carries only Aftermath's, to stay small.
export async function missionSource(mission, root = repositoryRoot) {
  if (!/^[a-z][a-z0-9-]{0,40}$/.test(mission)) throw Error(`${mission} is not a mission Buddy knows`);
  const missionText = await readFile(join(root, 'tts', 'imperial-assault', 'missions', `${mission}.lua`), 'utf8');
  const grid = /grid\s*=\s*'([a-z0-9-]+)'/.exec(missionText)?.[1] ?? mission;
  const gridText = await readFile(join(root, 'tts', 'imperial-assault', 'maps', `${grid}.lua`), 'utf8');
  return agentBundle([gridText, missionText], true).replace(/\r\n/g, '\n');
}

// Keeps the play group's campaign: saves Black's record whenever the campaign moves on, and sends the next mission's
// files when the table asks for them, then tells it to carry on. Runs from the loop's onView, one request at a time.
// The record is saved as the table made it and never logged.
export function campaignKeeper({ client, group, home, log = () => {}, install = source => client.install(source), save = saveCampaign, root }) {
  let saved = '';
  let loading = null;
  let session = null;
  return {
    attach(s) { session = s; },
    async view(view) {
      const c = view.campaign;
      if (!c || !group) return;
      const mark = `${view.matchId}:${c.stage}:${c.step}:${c.played.length}:${c.credits}:${c.influence}:${c.current}:${c.heroes.map(h => `${h.xp}/${h.items.length}/${h.classCards.length}`).join(',')}`;
      if (mark !== saved) {
        try {
          // The record comes only when asked for, so Black's other views stay small.
          const black = validateImperialAssaultSeatView(await client.call({ op: 'view', seat: imperialSeat, record: true }), imperialSeat);
          if (black.you.record) {
            save({ home, group, record: JSON.parse(black.you.record) });
            saved = mark;
          }
        } catch {
          log(`Buddy could not save the campaign for ${group} this time; it will try again.`);
        }
      }
      if (c.need && loading !== c.need) {
        loading = c.need;
        try {
          await install(await missionSource(c.need, root));
          session?.queue('continue');
        } catch (error) {
          log(`Buddy could not load ${c.need} onto the table (${error.message}). Type continue to try again.`);
          loading = null;
        }
      }
      if (!c.need) loading = null;
    },
  };
}

// --heroes Blue=fenn,Red=gaarkhan: which hero each Rebel seat plays, sent with the table's start.
export function parseHeroes(text) {
  const heroes = {};
  for (const part of String(text ?? '').split(',').map(entry => entry.trim()).filter(Boolean)) {
    const match = /^([A-Za-z]+)=([a-z]+)$/i.exec(part);
    if (!match) throw Error(`"${part}" is not a hero. Write each as Colour=hero, for example Blue=fenn,Red=gaarkhan.`);
    const seat = match[1][0].toUpperCase() + match[1].slice(1).toLowerCase();
    if (!['Blue', 'Red', 'Green', 'Purple'].includes(seat)) throw Error(`${seat} is not a Rebel seat. The Rebel seats are Blue, Red, Green and Purple.`);
    const hero = match[2].toLowerCase();
    if (!heroNames[hero]) throw Error(`${hero} is not a hero Buddy knows. The heroes are ${Object.keys(heroNames).join(', ')}.`);
    heroes[seat] = hero;
  }
  if (!Object.keys(heroes).length) throw Error('Say which heroes, for example --heroes Blue=fenn,Red=gaarkhan.');
  return heroes;
}

// fact <on> <id> in the Buddy window: a fact the table can't read, for the mission tracker.
export function parseFact(text) {
  const words = String(text ?? '').trim().split(/\s+/);
  const [on, what] = [words[0], words[1]];
  if (on === 'destroyed' && what) return { on, object: what };
  if (on === 'doorOpened' && what) return { on, door: what };
  if (on === 'heroesWounded') return { on };
  throw Error('Say fact destroyed <object>, fact doorOpened <door> or fact heroesWounded, for example fact destroyed terminal-2.');
}
