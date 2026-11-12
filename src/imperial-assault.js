import { defaultResources } from './resources.js';

// Imperial Assault on protocol version 2 (docs/multi-seat.md): the views Buddy reads from the table agent
// (tts/imperial-assault/agent/), the words it says, the Imperial seat's player and the campaign hook.
//
// Black is the Imperial seat, always Buddy, the Empire and games master. Its view alone carries the Empire's secrets
// (you.reserved, you.events, a decision's options); only its player reads that view, and nothing from it is said in
// the Buddy window, which the person at the computer, a Rebel, reads. What Buddy says comes from the public view and
// from the Empire's moves once made, which the table shows anyway.

export const imperialAssaultResources = Object.freeze({ ...defaultResources });

const colours = new Set(['Black', 'Blue', 'Red', 'Green', 'Purple']);
const controllers = new Set(['person', 'buddy', 'empty']);
const phases = new Set(['seating', 'playing', 'finished']);
const statuses = new Set(['running', 'paused']);
const waitKinds = new Set(['turn', 'decision', 'campaign']);
const sides = new Set(['imperial', 'rebel']);
const actionTypes = new Set(['activate', 'move', 'spend', 'strain', 'attack', 'attackObject', 'interact', 'rest', 'recover', 'special',
  'surges', 'reroll', 'cleave', 'ordered', 'followAttack', 'endOfRound', 'end', 'decide']);
export const heroNames = { fenn: 'Fenn Signis', gaarkhan: 'Gaarkhan', diala: 'Diala Passil', jyn: 'Jyn Odan', mak: 'Mak Eshkarey', gideon: 'Gideon Argus' };
export const imperialSeat = 'Black';

function invalid() {
  throw Error('Invalid table view');
}
const int = (value, min = 0, max = 100000) => Number.isSafeInteger(value) && value >= min && value <= max;
const id = value => typeof value === 'string' && /^[A-Za-z~][A-Za-z0-9 ._:,|~-]{0,79}$/.test(value);
const key = value => typeof value === 'string' && /^[a-z][A-Za-z0-9-]{0,39}$/.test(value);
const colour = value => typeof value === 'string' && colours.has(value);
const square = value => typeof value === 'string' && /^\d{1,2},\d{1,2}(:\d+x\d+)?$/.test(value);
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

function validateState(state) {
  if (state === undefined || state === null) return null;
  if (typeof state !== 'object' || Array.isArray(state)) invalid();
  const figures = list(state.figures, 80).map(f => ({
    id: asId(f?.id), name: line(f.name, 60), unit: line(f.unit, 60), side: sides.has(f.side) ? f.side : invalid(),
    seat: orNull(f.seat, asColour), at: orNull(f.at, value => square(value) ? value : invalid()), square: orNull(f.square, value => square(value) ? value : invalid()),
    damage: int(f.damage, 0, 100) ? f.damage : invalid(), health: int(f.health, 1, 100) ? f.health : invalid(),
    strain: int(f.strain ?? 0, 0, 100) ? f.strain ?? 0 : invalid(), endurance: orNull(f.endurance, value => int(value, 0, 100) ? value : invalid()),
    conditions: list(f.conditions, 8).map(asKey), wounded: f.wounded === true, alive: f.alive === true,
  }));
  const objects = list(state.objects, 40).map(o => ({
    id: asId(o?.id), kind: asKey(o.kind), at: orNull(o.at, value => square(value) ? value : invalid()), destroyed: o.destroyed === true,
    open: o.open === true, health: orNull(o.health, value => int(value, 0, 100) ? value : invalid()), damage: int(o.damage ?? 0, 0, 100) ? o.damage ?? 0 : invalid(),
  }));
  const points = list(state.points, 40).map(p => ({
    id: asId(p?.id), kind: asKey(p.kind), colour: orNull(p.colour, asKey), at: square(p.at) ? p.at : invalid(), active: p.active === true,
  }));
  const active = state.active == null ? null : {
    figure: asId(state.active.figure), name: line(state.active.name, 60),
    actionsLeft: int(state.active.actionsLeft, 0, 5) ? state.active.actionsLeft : invalid(), movement: int(state.active.movement ?? 0, 0, 50) ? state.active.movement ?? 0 : invalid(),
  };
  return {
    threat: int(state.threat, 0, 20) ? state.threat : invalid(), threatLevel: int(state.threatLevel, 0, 10) ? state.threatLevel : invalid(),
    round: int(state.round, 0, 100) ? state.round : invalid(), figures, objects, points, active,
    lastRoll: state.lastRoll == null ? null : { attack: line(state.lastRoll.attack, 300), defence: line(state.lastRoll.defence, 300) },
    crates: int(state.crates ?? 0, 0, 20) ? state.crates ?? 0 : invalid(),
  };
}

function validateMission(info) {
  if (info === undefined || info === null) return null;
  if (typeof info !== 'object' || Array.isArray(info)) invalid();
  return { id: asKey(info.id), name: line(info.name, 60), intro: line(info.intro, 600), rules: lines(info.rules, 20, 300), goals: lines(info.goals, 10, 300), fired: lines(info.fired, 20, 300) };
}

function validateResult(result) {
  if (result === undefined || result === null) return null;
  if (typeof result !== 'object' || Array.isArray(result)) invalid();
  return {
    mission: asKey(result.mission), winner: result.winner === 'rebels' || result.winner === 'empire' ? result.winner : invalid(),
    ending: asKey(result.ending), round: int(result.round, 1, 100) ? result.round : invalid(),
    effects: list(result.effects, 20).map(e => ({
      kind: asKey(e?.kind), ...(e.card != null && { card: line(e.card, 60) }),
      ...(e.perHero != null && { perHero: int(e.perHero, 0, 10000) ? e.perHero : invalid() }),
      ...(e.amount != null && { amount: int(e.amount, 0, 10000) ? e.amount : invalid() }),
      ...(e.each != null && { each: int(e.each, 0, 100) ? e.each : invalid() }),
    })),
    heroes: list(result.heroes, 4).map(h => ({ hero: asKey(h?.hero), seat: asColour(h.seat) })),
    crates: int(result.crates ?? 0, 0, 20) ? result.crates ?? 0 : invalid(),
  };
}

function validateCampaign(c) {
  if (c === undefined || c === null) return null;
  if (typeof c !== 'object' || Array.isArray(c)) invalid();
  return {
    id: asId(c.id), prompt: line(c.prompt, 300),
    choices: list(c.choices, 20).map(x => ({ option: int(x?.option, 1, 20) ? x.option : invalid(), id: asId(x.id), label: line(x.label, 120) })),
    answer: orNull(c.answer, value => int(value, 1, 20) ? value : invalid()),
  };
}

// A whitelisted copy of the agent's public view. Anything not listed is dropped; anything listed with the wrong shape
// refuses the whole view.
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
    winner: view.winner === 'rebels' || view.winner === 'empire' ? view.winner : view.winner == null ? null : invalid(),
    result: validateResult(view.result), campaign: validateCampaign(view.campaign),
    // Read by the version 2 loop; Imperial Assault has no tutorial or guided pauses yet.
    guide: null, tutorial: null, guided: null,
  };
}

function validateAction(action) {
  if (!action || typeof action.id !== 'string' || !/^[\x21-\x7e]{1,60}$/.test(action.id) || !actionTypes.has(action.type)) invalid();
  const out = { id: action.id, type: action.type, label: line(action.label, 160) };
  const copy = (field, check) => { if (action[field] !== undefined && action[field] !== null) out[field] = check(action[field]); };
  copy('figure', asId); copy('group', asId); copy('target', asId);
  copy('to', value => square(value) ? value : invalid()); copy('square', value => square(value) ? value : invalid());
  copy('space', value => square(value) ? value : invalid());
  copy('condition', asKey); copy('ability', asKey); copy('with', asKey);
  copy('option', value => int(value, 1, 40) ? value : invalid());
  copy('spend', value => list(value, 10).map(n => int(n, 1, 20) ? n : invalid()));
  return out;
}

// A seat's view: the public view plus that seat's choices. Black's also carries the Empire's secrets and the Imperial
// player's suggestion. It must be the view of the seat Buddy asked for.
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
    kind: asKey(view.decision.kind), prompt: line(view.decision.prompt, 300), options: list(view.decision.options, 40).map(validateAction),
  };
  let you = {};
  if (seat === imperialSeat && view.you && typeof view.you === 'object' && !Array.isArray(view.you)) {
    you = {
      reserved: list(view.you.reserved, 20).map(r => ({ unit: asKey(r?.unit), name: line(r.name, 60) })),
      events: list(view.you.events, 20).map(e => ({ id: asKey(e?.id), text: line(e.text, 300), fired: e.fired === true })),
    };
  }
  const suggested = typeof view.suggested === 'string' && ids.has(view.suggested) ? view.suggested : null;
  return { ...out, seat, you, legalActions, decision, suggested };
}

// Players ---------------------------------------------------------------------------------------------------------
// The Imperial seat's player for now: the choice Buddy's Imperial player on the table suggests (tts/imperial-assault/
// player/, when its files are in the agent), or else the first legal choice. It only ever returns an offered id.
export function chooseImperialStub(view) {
  if (view.suggested && view.legalActions.some(action => action.id === view.suggested)) return view.suggested;
  return view.legalActions[0]?.id ?? view.decision?.options[0]?.id ?? null;
}

// A plain scripted Rebel for tests and benchmarks of the wiring (the real one is tts/imperial-assault/player/): attack
// an object, then a figure, open a door, activate; otherwise end the activation.
const rebelOrder = ['attackObject', 'attack', 'interact', 'activate', 'surges', 'reroll', 'cleave', 'followAttack', 'ordered', 'decide', 'end'];
export function chooseRebelScripted(view) {
  for (const type of rebelOrder) {
    const found = view.legalActions.find(action => action.type === type);
    if (found) return found.id;
  }
  return view.legalActions[0]?.id ?? null;
}

// Words -----------------------------------------------------------------------------------------------------------
const lowerFirst = text => text ? text[0].toLowerCase() + text.slice(1) : text;
export function seatLabel(view, colour) {
  const seat = view.seats.find(entry => entry.colour === colour);
  if (seat?.side === 'imperial') return `${colour} (Buddy, the Empire)`;
  const who = seat?.controller === 'person' ? 'a person' : 'Buddy';
  return `${colour} (${who}${seat?.hero ? ', ' + (heroNames[seat.hero] ?? seat.hero) : ''})`;
}

// What a choice does, in a few words after the seat's name. The agent's own label says it best; this only shapes it:
// a label that starts with a verb reads on from the seat ("moves ..."), one that starts with a figure's name is quoted
// after a colon.
const verbs = new Set(['Move', 'Deploy', 'Reinforce', 'End', 'Spend', 'Surges', 'No', 'Reroll', 'Done', 'Cleave']);
export function describeImperialAssaultAction(view, action) {
  const label = action.label || action.type;
  if (action.type === 'activate') return `activates ${label.replace(/^Activate /, '')}`;
  if (verbs.has(label.split(' ')[0])) return `chooses: ${lowerFirst(label)}`;
  return `chooses: ${label}`;
}

export function describeImperialAssaultPublic(view) {
  const name = view.missionInfo?.name ?? 'The mission';
  if (view.phase === 'seating' || !view.state) return `${name} has not started yet. Choose the Rebel seats and their heroes, then type start.`;
  const s = view.state;
  const terminals = s.objects.filter(o => o.kind === 'terminal');
  const left = terminals.filter(o => !o.destroyed).length;
  const winner = view.winner === 'rebels' ? ' The Rebels won.' : view.winner === 'empire' ? ' The Empire won.' : '';
  const turn = view.turn?.seat ? ` Waiting for ${seatLabel(view, view.turn.seat)}${view.turn.figure ? ` (${view.turn.figure})` : ''}.` : '';
  return `${name}, round ${view.round}. Threat ${s.threat}, threat level ${s.threatLevel}.${terminals.length ? ` Terminals left: ${left} of ${terminals.length}.` : ''}${turn}${winner}`;
}

const publicAction = action => Object.fromEntries(['type', 'label', 'figure', 'group', 'to', 'target', 'condition', 'ability', 'option']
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
  seatingLine: view => `${view.missionInfo?.name ?? 'The mission'} has not started yet. Choose the Rebel seats and heroes on the table or with seat <colour> <role>, then type start. Black is Buddy, the Empire and games master.`,
  finishLine: view => view.winner === 'rebels' ? `${view.missionInfo?.name ?? 'The mission'} is over: the Rebels won.` : `${view.missionInfo?.name ?? 'The mission'} is over: the Empire won.`,
  // History holds only what the table showed everyone: the Empire's move once made, never its view.
  actRecord: (view, seat, action, time = new Date().toISOString()) => ({
    time, game: 'imperial-assault', type: 'act', matchId: view.matchId, revision: view.revision, round: view.round, seat,
    mission: view.mission, action: publicAction(action),
  }),
  finishRecord: (view, time = new Date().toISOString()) => ({
    time, game: 'imperial-assault', type: 'finish', matchId: view.matchId, revision: view.revision, round: view.round, mission: view.mission,
    winner: view.winner, result: view.result, note: view.note,
    seats: view.seats.map(seat => ({ colour: seat.colour, controller: seat.controller, hero: seat.hero })),
  }),
};

// The campaign hook ---------------------------------------------------------------------------------------------------
// The stage between missions is ia-campaign's (src/ia-campaign.js, tts/imperial-assault/campaign/). Buddy hands it each
// mission's result; it may answer with Rebel-facing choices to show on the table ({id, prompt, choices: [{id, label}]}),
// and hears the answer when a person picks one. The Empire's own campaign choices (upgrades, agendas) are its to make
// with Buddy's player, never shown on the table. Any part of the hook may be missing.
export function campaignHook(campaign, { log = () => {} } = {}) {
  const asked = new Set();
  const told = new Set();
  return {
    // After a mission: what to ask the Rebels, as the control request's fields, or null.
    async afterMission(result) {
      if (!campaign?.afterMission) return null;
      try {
        const stage = await campaign.afterMission(result);
        if (!stage || !Array.isArray(stage.choices) || !stage.choices.length) return null;
        return { id: String(stage.id ?? 'stage'), prompt: String(stage.prompt ?? 'Choose:'), choices: stage.choices.map(c => ({ id: String(c.id), label: String(c.label ?? c.id) })) };
      } catch {
        log('Buddy could not reach the campaign stage this time; the mission result is kept in its history.');
        return null;
      }
    },
    // Each public view: an answer to a question on the table goes to the campaign once.
    async view(view) {
      const c = view.campaign;
      if (!c || c.answer === null || told.has(`${view.matchId}:${c.id}`)) return;
      told.add(`${view.matchId}:${c.id}`);
      const choice = c.choices.find(x => x.option === c.answer);
      try {
        await campaign?.answered?.({ stage: c.id, choice: choice?.id ?? null, label: choice?.label ?? null });
      } catch {
        log('Buddy could not pass that choice to the campaign this time.');
      }
    },
    once(matchId) {
      if (asked.has(matchId)) return false;
      asked.add(matchId);
      return true;
    },
  };
}

// --heroes Blue=fenn,Red=gaarkhan: which hero each Rebel seat plays, sent with the table's start. Throws with a plain
// reason.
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

// fact <on> <id> in the Buddy window: a fact the table can't read, for the mission tracker. Returns the control
// request's fact, or throws with a plain reason.
export function parseFact(text) {
  const words = String(text ?? '').trim().split(/\s+/);
  const [on, what] = [words[0], words[1]];
  if (on === 'destroyed' && what) return { on, object: what };
  if (on === 'doorOpened' && what) return { on, door: what };
  if (on === 'heroesWounded') return { on };
  throw Error('Say fact destroyed <object>, fact doorOpened <door> or fact heroesWounded, for example fact destroyed terminal-2.');
}
