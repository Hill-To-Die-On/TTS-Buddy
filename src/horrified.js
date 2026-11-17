import { horrifiedBoard } from './horrified-data.js';
import { defaultResources } from './resources.js';
import { HorrifiedTeamPlanner, expectedHorrifiedTerror, horrifiedPeople } from './horrified-strategy.js';

// Horrified (Universal Monsters) on protocol version 2 (docs/multi-seat.md): the views Buddy reads, the rules-based
// cooperative Buddy, and the lettered question a local model or desktop assistant answers. Everything in Horrified
// is public apart from the order of the decks and the item bag, so a seat view adds only that seat's legal actions.

export const horrifiedResources = Object.freeze({ ...defaultResources });

const colours = new Set(['White', 'Brown', 'Red', 'Orange', 'Yellow', 'Green', 'Teal', 'Blue', 'Purple', 'Pink', 'Grey', 'Black']);
const controllers = new Set(['person', 'buddy', 'empty']);
const phases = new Set(['seating', 'playing', 'finished']);
const statuses = new Set(['running', 'paused', 'tutorial']);
const waitKinds = new Set(['turn', 'perk', 'consent', 'decision', 'learn', 'guide', 'confirm']);
const itemColours = new Set(['red', 'blue', 'yellow']);
const spaceKinds = new Set(['place', 'street', 'bridge', 'water']);
const actionTypes = new Set(['move', 'guide', 'pickup', 'share', 'advance', 'defeat', 'special', 'perk', 'end', 'pass', 'consent', 'answer', 'next']);
export const monsterNames = {
  dracula: 'Dracula', mummy: 'the Mummy', frankenstein: 'Frankenstein', bride: 'the Bride', creature: 'the Creature',
  wolfman: 'the Wolf Man', invisibleman: 'the Invisible Man',
};
export const heroNames = {
  archaeologist: 'Archaeologist', courier: 'Courier', explorer: 'Explorer', inspector: 'Inspector', mayor: 'Mayor', professor: 'Professor', scientist: 'Scientist',
};
const perkNames = {
  dawn: 'Break of Dawn', night: 'a long night', taxi: 'a ride', rush: 'a rush', hurry: 'a hurry', overstock: 'more Items', delivery: 'a delivery',
  gather: 'a gathering', repel: 'a push back', 'place-invisibleman': 'a sighting', 'place-dracula': 'a sighting', 'place-frankenstein': 'a sighting',
  'place-wolfman': 'a sighting', 'place-mummy': 'a sighting', 'place-creature': 'a sighting',
};

function invalid() {
  throw Error('Invalid table view');
}
const int = (value, min = 0, max = 100000) => Number.isSafeInteger(value) && value >= min && value <= max;
const name = value => typeof value === 'string' && /^[A-Za-z][A-Za-z0-9 .'&-]{0,39}$/.test(value);
const key = value => typeof value === 'string' && /^[a-z][a-z-]{0,39}$/.test(value);
const colour = value => typeof value === 'string' && colours.has(value);
const asName = value => name(value) ? value : invalid();
const asColour = value => colour(value) ? value : invalid();
const asKey = value => key(value) ? value : invalid();
const orNull = (value, check) => value === undefined || value === null ? null : check(value);

// Lua's JSON encoder writes an empty list as {} and leaves out a missing one.
function list(value, max) {
  if (value === undefined || value === null) return [];
  if (Array.isArray(value)) return value.length <= max ? value : invalid();
  if (typeof value === 'object' && Object.keys(value).length === 0) return [];
  return invalid();
}
function map(value, max) {
  if (value === undefined || value === null) return {};
  if (typeof value !== 'object' || Array.isArray(value) && value.length) invalid();
  const entries = Array.isArray(value) ? [] : Object.entries(value);
  return entries.length <= max ? entries : invalid();
}
function line(value, max) {
  if (value === undefined || value === null) return '';
  if (typeof value !== 'string') invalid();
  return value.replace(/[\x00-\x1f\x7f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max).trim();
}
const ints = (value, max) => list(value, max).map(item => int(item, 1) ? item : invalid());
const names = (value, max) => list(value, max).map(asName);

// The views follow tts/horrified/agent.lua (docs/notes/horrified-agent.md). They are checked field by field and turned
// into the shape Buddy's players read: Items by ID with one table of every Item in sight, Heroes and their seats by
// colour (the agent numbers Heroes in turn order), lists of Monsters and Villagers, and the board, the Villagers'
// homes and the mats' targets from the game pack's data, which the views don't carry.
const asItem = (item, items) => {
  if (!item || !int(item.id, 1, 1000) || !itemColours.has(item.colour) || !name(item.place) ||
      !(item.strength === null || item.strength === undefined || int(item.strength, 0, 20))) invalid();
  items[String(item.id)] = { name: line(item.name, 40), colour: item.colour, strength: item.strength ?? null, place: item.place };
  return item.id;
};
const itemList = (value, max, items) => list(value, max).map(item => asItem(item, items));

function validateState(state, board) {
  if (!state || typeof state !== 'object' || Array.isArray(state)) invalid();
  const items = {};
  const heroes = list(state.heroes, 8).map(hero => ({
    seat: asColour(hero?.seat), hero: asKey(hero.hero), space: orNull(hero.space, asName), items: itemList(hero.items, 60, items),
    perks: list(hero.perks, 20).map(perk => int(perk?.card, 1) && key(perk.perk) ? { card: perk.card, perk: perk.perk, text: line(perk.text, 200) } : invalid()),
    cure: hero.cure === true, soul: hero.soul === true, hunted: hero.hunted === true, actions: int(hero.actions ?? 0, 0, 20) ? hero.actions ?? 0 : invalid(),
  }));
  const frenzy = orNull(state.frenzy, asKey);
  const monsters = map(state.monsters, 10).map(([monster, entry]) => ({
    name: asKey(monster), space: orNull(entry?.space, asName), defeated: entry?.defeated === true, frenzy: frenzy === monster,
  })).sort((a, b) => a.name.localeCompare(b.name));
  const villagers = map(state.villagers, 20).map(([villager, space]) => ({ name: asName(villager), space: asName(space), home: board.homes[villager] ?? null }))
    .sort((a, b) => a.name.localeCompare(b.name));
  const itemsAt = {};
  for (const [space, onBoard] of map(state.items, 40)) itemsAt[asName(space)] = itemList(onBoard, 60, items);
  const tablet = {};
  for (const [spot, scarab] of map(state.tablet, 7)) {
    if (!/^([1-6]|centre)$/.test(spot) || !scarab || !int(scarab.n, 1, 6) || typeof scarab.up !== 'boolean') invalid();
    tablet[spot] = { n: scarab.n, up: scarab.up };
  }
  const humanity = {};
  for (const [who, value] of map(state.humanity, 2)) {
    humanity[who === 'bride' || who === 'frankenstein' ? who : invalid()] = int(value, 0, 100) ? value : invalid();
  }
  const evidence = {};
  for (const [place, item] of map(state.evidence, 10)) evidence[asName(place)] = asItem(item, items);
  const learnedItems = {};
  for (const [itemName, learned] of map(state.learnedItems, 60)) {
    if (!name(itemName) || !learned || !int(learned.strength, 1, 9) || !itemColours.has(learned.colour)) invalid();
    learnedItems[itemName] = { strength: learned.strength, colour: learned.colour, how: line(learned.how, 120) };
  }
  return {
    terror: int(state.terror, 0, 20) ? state.terror : invalid(),
    terrorMax: int(state.terrorMax ?? 7, 1, 20) ? state.terrorMax ?? 7 : invalid(),
    frenzy, heroes, monsters, villagers, items, itemsAt, tablet, humanity, evidence,
    monsterCardsLeft: int(state.monsterDeckCount ?? 0, 0, 100) ? state.monsterDeckCount ?? 0 : invalid(),
    monsterDiscard: ints(state.monsterDiscard, 100),
    bagCount: int(state.bagCount ?? 0, 0, 200) ? state.bagCount ?? 0 : invalid(),
    coffins: names(state.coffins, 10),
    smashed: int(state.smashed ?? 0, 0, 10) ? state.smashed ?? 0 : invalid(),
    boat: int(state.boat ?? 1, 0, 100) ? state.boat ?? 1 : invalid(),
    boatLength: int(state.boatLength ?? 0, 0, 100) ? state.boatLength ?? 0 : invalid(),
    cureSpots: list(state.cureSpots, 10).map(item => item === null ? null : asItem(item, items)),
    skipMonster: state.skipMonster === true,
    unknownItems: list(state.unknownItems, 60).map(item => name(item?.name) && itemColours.has(item.colour) ? { name: item.name, colour: item.colour } : invalid()),
    learnedItems,
    map: { spaces: board.spaces, paths: board.paths, waterPaths: board.waterPaths },
    mats: board.mats,
  };
}

const spots = value => typeof value === 'string' && /^([1-6]|centre)$/.test(value);
// Heroes are numbered in turn order in the agent's actions; Buddy names them by seat colour.
const heroSeat = (state, n) => int(n, 1, 8) && state.heroes[n - 1] ? state.heroes[n - 1].seat : invalid();
function validateAction(action, state) {
  if (!action || typeof action.id !== 'string' || !/^[\x21-\x7e]{1,60}$/.test(action.id) || !actionTypes.has(action.type)) invalid();
  const out = { id: action.id, type: action.type, label: line(action.label, 160) };
  if (action.needsConsentFrom !== undefined && action.needsConsentFrom !== null) out.needsConsentFrom = asColour(action.needsConsentFrom);
  const copy = (field, check) => { if (action[field] !== undefined && action[field] !== null) out[field] = check(action[field]); };
  if (action.type === 'share') {
    out.from = heroSeat(state, action.from);
    out.to = heroSeat(state, action.to);
  } else {
    copy('to', asName);
    copy('from', asName);
  }
  copy('hero', value => heroSeat(state, value));
  copy('villager', asName);
  copy('with', value => names(value, 12));
  copy('items', value => itemList(value, 60, state.items)); // a Delivery hands over every Item a Hero holds
  copy('cure', value => value === true);
  copy('monster', asKey);
  copy('path', value => names(value, 10));
  copy('moves', value => list(value, 10).map(move => spots(move?.flip) ? { flip: move.flip }
    : Array.isArray(move?.slide) && move.slide.length === 2 && move.slide.every(spots) ? { slide: [move.slide[0], move.slide[1]] } : invalid()));
  copy('perk', asKey);
  copy('card', value => int(value, 1) ? value : invalid());
  copy('text', value => line(value, 200));
  copy('answer', value => value === 'yes' || value === 'no' ? value : invalid());
  copy('option', value => int(value, 1, 20) ? value : invalid());
  return out;
}

// The tutorial before a game, as the public view shows it while it's open. The practice choices are the table's own
// buttons, so they're left out.
function validateTutorial(tutorial) {
  if (tutorial === undefined || tutorial === null) return null;
  if (typeof tutorial !== 'object' || !key(tutorial.game) || typeof tutorial.id !== 'string' || !/^[A-Za-z0-9_.:-]{1,80}$/.test(tutorial.id) ||
      typeof tutorial.stepId !== 'string' || !/^[a-z0-9-]{1,40}$/.test(tutorial.stepId) || !int(tutorial.step, 0, 100) || !int(tutorial.total, 1, 100) ||
      (tutorial.status !== 'teaching' && tutorial.status !== 'complete')) invalid();
  return {
    game: tutorial.game, id: tutorial.id, stepId: tutorial.stepId, step: tutorial.step, total: tutorial.total, status: tutorial.status,
    title: line(tutorial.title, 120), text: line(tutorial.text, 700), hint: line(tutorial.hint, 200), note: line(tutorial.note, 300),
    feedback: line(tutorial.feedback, 300), needsPractice: tutorial.needsPractice === true, practiceDone: tutorial.practiceDone === true,
  };
}

// A whitelisted copy of the agent's public view. Anything not listed is dropped; anything listed with the wrong
// shape refuses the whole view.
export function validateHorrifiedPublic(view, board = horrifiedBoard()) {
  if (!view || typeof view !== 'object' || view.ok !== true || view.protocol !== 2 || view.game !== 'horrified' ||
      typeof view.matchId !== 'string' || !/^[A-Za-z0-9_.:-]{0,100}$/.test(view.matchId) || !int(view.revision) ||
      !phases.has(view.phase) || !statuses.has(view.status) || typeof view.busy !== 'boolean' || !int(view.round, 0, 10000)) {
    invalid();
  }
  const seats = list(view.seats, 8).map(seat => ({
    colour: asColour(seat?.colour), controller: controllers.has(seat.controller) ? seat.controller : invalid(),
    hero: orNull(seat.hero, asKey), team: orNull(seat.team, asKey) ?? 'heroes',
  }));
  const turn = view.turn === undefined || view.turn === null ? null : {
    seat: asColour(view.turn.seat), step: view.turn.step === 'monster' ? 'monster' : view.turn.step === 'hero' ? 'hero' : invalid(),
    actionsLeft: int(view.turn.actionsLeft, 0, 20) ? view.turn.actionsLeft : invalid(),
  };
  const state = view.state === undefined || view.state === null ? null : validateState(view.state, board);
  // A guided game (control start with guided): its setting, and the pause on screen with Buddy's note if it has one.
  const guided = view.guided == null ? null : { confirm: view.guided.confirm === true };
  const guide = view.guide == null ? null : {
    id: typeof view.guide.id === 'string' && /^[A-Za-z0-9_.:-]{1,60}$/.test(view.guide.id) ? view.guide.id : invalid(),
    kind: view.guide.kind === 'hero' || view.guide.kind === 'monster' ? view.guide.kind : invalid(),
    seat: asColour(view.guide.seat), text: line(view.guide.text, 500), note: line(view.guide.note, 300),
  };
  return {
    protocol: 2, game: 'horrified', matchId: view.matchId, revision: view.revision, phase: view.phase, status: view.status,
    busy: view.busy, round: view.round, note: line(view.note, 300), seats, turn, guided, guide, tutorial: validateTutorial(view.tutorial),
    waitingFor: list(view.waitingFor, 16).map(wait => ({ seat: asColour(wait?.seat), kind: waitKinds.has(wait.kind) ? wait.kind : invalid() })),
    monsters: list(view.monsters, 7).map(asKey),
    state,
    announcements: list(view.announcements, 50).map(item => int(item?.seq) ? { seq: item.seq, text: line(item.text, 300) } : invalid()),
    winner: view.winner === 'heroes' || view.winner === 'monsters' ? view.winner : view.winner == null ? null : invalid(),
    result: view.result === 'won' || view.result === 'lost' ? view.result : view.result == null ? null : invalid(),
  };
}

// A seat's view: the public view plus that seat's legal actions and any particular question it is asked. It must
// be the view of the seat Buddy asked for.
export function validateHorrifiedSeatView(view, seat, board = horrifiedBoard()) {
  const out = validateHorrifiedPublic(view, board);
  if (view.seat !== seat) invalid();
  const state = out.state ?? { heroes: [], items: {} };
  const ids = new Set();
  const legalActions = list(view.legalActions, 2000).map(action => {
    const checked = validateAction(action, state);
    if (ids.has(checked.id)) invalid();
    ids.add(checked.id);
    return checked;
  });
  const decision = view.decision == null ? null : {
    kind: ['consent', 'decision', 'confirm'].includes(view.decision.kind) ? view.decision.kind : invalid(),
    prompt: line(view.decision.prompt, 300),
    options: list(view.decision.options, 20).map(action => validateAction(action, state)),
  };
  return { ...out, seat, you: {}, legalActions, decision };
}

// The rules-based cooperative Buddy ---------------------------------------------------------------------------
// Each legal action gets a score; the best is played and ties keep the agent's order. The numbers are named
// settings so the game's memory can tune them later, as Flamme Rouge's are.
export const defaultHorrifiedSettings = Object.freeze({
  defeat: 100, // defeating a Monster
  advance: 60, // a step on a Monster's task
  villagerHome: 40, // bringing a Villager home
  villagerStep: 10, // each space a Villager comes nearer home
  pickupPerItem: 24, // each Item picked up (tuned from 8 in the benchmark; Items both fund tasks and block hits)
  shareUseful: 15, // handing an Item to a Hero who can use it on a task when the giver can't
  distanceDecay: 0.7, // how much a goal is worth per space away (0 to 1)
  dangerPenalty: 4, // a Monster's reach, halving each space away (tuned from 12 in the benchmark)
  endTurn: 0.05, // ending the turn: anything worth more is done first, so spare actions walk towards a goal
  perkCost: 10, // what playing a Perk card costs (it's gone once played)
  dawnFromTerror: 4, // play Break of Dawn from this Terror level
  blockFromTerror: 0, // spend Items to block hits from this Terror level (a defeated Hero adds Terror too)
  focusBonus: 1.5, // how much more a Hero's own Monster's task counts than another's
  reserveItems: 2, // Items a Hero wants in hand to block hits with
  reserveBonus: 6, // what each Item picked up is worth until the Hero holds reserveItems
  bareExposure: 2, // how much more a Monster's reach counts for a Hero with no Items to block with
  agree: true, // say yes when another Hero asks to take an Item or move this Hero
  // The team plan (docs/strategy.md, phase S10; src/horrified-strategy.js): off keeps the seat-order share-out.
  teamPlan: false, // steer by the team plan: who takes which Monster, which Item colours, and the Monster deck's threat
  planFocus: 2, // how much more the planned Monster's work counts than another's (instead of focusBonus)
  threatWeight: 40, // each point of Terror the next Monster Phase is expected to add, avoided by an action
  // Pick up and share by the plan's Item colours. Off: in the benchmark it left Heroes with too few Items to block
  // (more Heroes defeated, fewer wins), so Items are valued as without the plan, for the planned Monster.
  planItems: false,
});

// Plain names for the start-up line, in the order of the settings above.
export const settingNames = {
  defeat: 'defeating a Monster', advance: 'task step', villagerHome: 'Villager home', villagerStep: 'Villager step',
  pickupPerItem: 'Items', shareUseful: 'sharing', distanceDecay: 'distance', dangerPenalty: 'danger', endTurn: 'ending a turn',
  perkCost: 'Perk cost', dawnFromTerror: 'Break of Dawn from Terror', blockFromTerror: 'blocking from Terror', focusBonus: 'own Monster',
  reserveItems: 'Items kept', reserveBonus: 'Items kept bonus', bareExposure: 'no Items danger', agree: 'saying yes',
  teamPlan: 'team plan', planFocus: 'planned Monster', threatWeight: 'Terror threat', planItems: 'planned Item colours',
};
const wholeSettings = new Set(['dawnFromTerror', 'blockFromTerror', 'reserveItems']);

// Settings read back from the game's memory. A setting it doesn't name takes the built-in value, so settings
// tuned before a new one was added still load; anything out of range means none of them are used.
export function checkHorrifiedSettings(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  const out = {};
  for (const [name, builtIn] of Object.entries(defaultHorrifiedSettings)) {
    const entry = name in value ? value[name] : builtIn;
    if (typeof builtIn === 'boolean') {
      if (typeof entry !== 'boolean') return null;
    } else if (typeof entry !== 'number' || !Number.isFinite(entry) || entry < 0 || entry > 1000
      || (wholeSettings.has(name) && !Number.isInteger(entry)) || (name === 'distanceDecay' && !(entry > 0 && entry <= 1))) {
      return null;
    }
    out[name] = entry;
  }
  return Object.freeze(out);
}

// One plain phrase for the start-up line and the tuner: the settings that differ from the built-in ones.
export function describeHorrifiedSettings(settings) {
  const word = value => value === true ? 'yes' : value === false ? 'no' : String(value);
  const changed = Object.entries(defaultHorrifiedSettings).filter(([name, builtIn]) => settings[name] !== builtIn)
    .map(([name, builtIn]) => `${settingNames[name]} ${word(settings[name])} (built in ${word(builtIn)})`);
  return changed.length ? changed.join(', ') : 'the built-in settings';
}

const kindOf = state => state.map.spaces;
function graph(state) {
  const land = {};
  for (const space of Object.keys(state.map.spaces)) land[space] = [];
  for (const [a, b] of state.map.paths) {
    land[a]?.push(b);
    land[b]?.push(a);
  }
  return land;
}
function distances(state, land, from) {
  const dist = { [from]: 0 };
  const queue = [from];
  while (queue.length) {
    const at = queue.shift();
    for (const next of land[at] ?? []) {
      if (dist[next] === undefined && kindOf(state)[next] !== 'water') {
        dist[next] = dist[at] + 1;
        queue.push(next);
      }
    }
  }
  return dist;
}

function context(view, plan = null) {
  const state = view.state;
  const land = graph(state);
  const cache = new Map();
  const dist = from => {
    if (!cache.has(from)) cache.set(from, distances(state, land, from));
    return cache.get(from);
  };
  const me = state.heroes.find(hero => hero.seat === view.seat);
  const monsters = state.monsters.filter(monster => !monster.defeated && monster.space);
  return { state, land, dist, me, monsters, plan, item: id => state.items[String(id)] };
}

const sum = (ctx, ids, colour) => ids.reduce((total, id) => total + (ctx.item(id)?.colour === colour ? ctx.item(id).strength ?? 0 : 0), 0);
const has = (ctx, hero, colour) => hero.items.some(id => ctx.item(id)?.colour === colour);
const inGame = (ctx, monster) => ctx.monsters.find(entry => entry.name === monster);
const taught = (state, who) => (state.humanity[who] ?? 0) >= (state.mats.humanityTarget[who] ?? 99);
const together = ctx => {
  const frankenstein = inGame(ctx, 'frankenstein');
  const bride = inGame(ctx, 'bride');
  return !frankenstein || !bride || frankenstein.space === bride.space;
};

// Where this Hero could do something useful, and how much it is worth.
// Heroes share out the Monsters: each one's own (by seat order) counts focusBonus times as much, so they don't all
// chase the same task. Frankenstein and the Bride are one task.
function focusOf(ctx, hero) {
  // With the team plan, the plan says who takes which Monster; a Hero it gives none (seeing to the Villagers, say)
  // keeps the seat-order one.
  const planned = ctx.plan?.intents?.[hero.seat]?.monster;
  if (planned) return planned;
  const names = [...new Set(ctx.monsters.map(monster => monster.name === 'bride' ? 'frankenstein' : monster.name))].sort();
  const index = ctx.state.heroes.findIndex(entry => entry.seat === hero.seat);
  return names.length && index >= 0 ? names[index % names.length] : null;
}

function goals(ctx, hero, settings) {
  const { state } = ctx;
  const out = [];
  const focus = focusOf(ctx, hero);
  let bonus = 1;
  const add = (space, value) => { if (space && kindOf(state)[space] && kindOf(state)[space] !== 'water') out.push({ space, value: value >= settings.advance ? value * bonus : value }); };
  const red = sum(ctx, hero.items, 'red');
  const yellow = sum(ctx, hero.items, 'yellow');
  for (const monster of ctx.monsters) {
    bonus = (monster.name === 'bride' ? 'frankenstein' : monster.name) === focus ? (ctx.plan ? settings.planFocus : settings.focusBonus) : 1;
    switch (monster.name) {
      case 'dracula':
        if (state.coffins.length && red >= 6) state.coffins.forEach(place => add(place, settings.advance));
        if (!state.coffins.length && yellow >= 6) add(monster.space, settings.defeat);
        break;
      case 'mummy': {
        const solved = [1, 2, 3, 4, 5, 6].every(k => state.tablet[String(k)]?.n === k && state.tablet[String(k)].up);
        if (!solved && has(ctx, hero, 'yellow')) add('Museum', settings.advance);
        if (solved && red >= 9) add(monster.space, settings.defeat);
        break;
      }
      case 'frankenstein':
      case 'bride': {
        const need = monster.name === 'frankenstein' ? 'yellow' : 'blue';
        // Teaching goes on until both are taught, and then teaching walks one towards the other until they meet.
        if (has(ctx, hero, need) && (!taught(state, monster.name) || !together(ctx))) add(monster.space, settings.advance);
        break;
      }
      case 'creature': {
        const ahead = new Set(state.mats.boatPath.slice(state.boat));
        if (state.boat < state.boatLength && hero.items.some(id => ahead.has(ctx.item(id)?.colour))) add('Camp', settings.advance);
        if (state.boatLength && state.boat >= state.boatLength && ['red', 'blue', 'yellow'].every(c => has(ctx, hero, c))) add(monster.space, settings.defeat);
        break;
      }
      case 'wolfman': {
        const open = state.cureSpots.map((id, i) => id === null ? state.mats.cureStrengths[i] : null).filter(n => n !== null);
        if (hero.items.some(id => ctx.item(id)?.colour === 'blue' && open.includes(ctx.item(id).strength))) add('Laboratory', settings.advance);
        if (hero.cure && red >= 6) add(monster.space, settings.defeat);
        break;
      }
      case 'invisibleman': {
        const missing = state.mats.evidencePlaces.filter(place => state.evidence[place] === undefined);
        if (missing.length && hero.items.some(id => missing.includes(ctx.item(id)?.place))) add('Precinct', settings.advance);
        if (!missing.length && red >= 9) add(monster.space, settings.defeat);
        break;
      }
      default:
    }
  }
  bonus = 1;
  for (const [space, ids] of Object.entries(state.itemsAt)) if (ids.length) add(space, worthOf(ctx, settings, ids, focus));
  for (const villager of state.villagers) add(villager.space, settings.villagerHome / 2);
  return out;
}

// The best goal's worth seen from a space, fading with distance.
function potential(ctx, hero, settings, space, cache) {
  if (!space) return 0;
  const list = cache.goals ?? (cache.goals = goals(ctx, hero, settings));
  const dist = ctx.dist(space);
  let best = 0;
  for (const goal of list) {
    const d = dist[goal.space];
    if (d !== undefined) best = Math.max(best, goal.value * settings.distanceDecay ** d);
  }
  return best;
}

// How exposed a space is to the Monsters: each one counts, fading by half for every space away. A Monster the
// Hero has business with (a task or a defeat in its space) doesn't count.
function danger(ctx, space, settings, cache) {
  if (!space) return 0;
  const business = new Set((cache.goals ?? []).filter(goal => goal.value >= settings.advance).map(goal => goal.space));
  let total = 0;
  for (const monster of ctx.monsters) {
    if (business.has(monster.space)) continue;
    const d = ctx.dist(monster.space)[space];
    if (d !== undefined && d <= 3) total += settings.dangerPenalty * 0.5 ** d;
  }
  // A Hero with no Items can't block a single hit, and is defeated (Terror up one) by it.
  return total * exposure(ctx, settings);
}
function exposure(ctx, settings) {
  const held = ctx.me?.items.length ?? settings.reserveItems;
  if (held >= settings.reserveItems) return 1;
  return 1 + (settings.bareExposure - 1) * (settings.reserveItems - held) / settings.reserveItems;
}
// Picking up is worth more while the Hero has fewer Items than it wants in hand for blocking.
function reserveWorth(ctx, settings, count) {
  const gap = Math.max(0, settings.reserveItems - (ctx.me?.items.length ?? settings.reserveItems));
  return settings.reserveBonus * Math.min(gap, count);
}

// What an Item is worth: most for a colour this Hero's own Monster needs, less for one another task needs.
const needsOf = { dracula: ['red', 'yellow'], mummy: ['yellow', 'red'], frankenstein: ['yellow', 'blue'], creature: ['red', 'blue', 'yellow'], wolfman: ['blue', 'red'], invisibleman: ['red'] };
function itemWorth(ctx, settings, id, focus) {
  const colour = ctx.item(id)?.colour;
  if (!colour) return settings.pickupPerItem / 2;
  // The plan's share-out of the Item economy: a colour this Hero's planned work spends counts fully. It only ever
  // raises an Item's worth, since every Item also blocks a hit.
  if (ctx.plan && settings.planItems && (ctx.plan.intents?.[ctx.me?.seat]?.colours ?? []).includes(colour)) return settings.pickupPerItem;
  if (focus && needsOf[focus]?.includes(colour)) return settings.pickupPerItem;
  return (cachedNeeds(ctx).has(colour) ? 0.5 : 0.25) * settings.pickupPerItem;
}
function cachedNeeds(ctx) {
  if (ctx.needs) return ctx.needs;
  const needs = new Set();
  const { state } = ctx;
  for (const monster of ctx.monsters) {
    if (monster.name === 'dracula') { if (state.coffins.length) needs.add('red'); needs.add('yellow'); }
    if (monster.name === 'mummy') { needs.add('yellow'); needs.add('red'); }
    if (monster.name === 'frankenstein') needs.add('yellow');
    if (monster.name === 'bride') needs.add('blue');
    if (monster.name === 'creature') ['red', 'blue', 'yellow'].forEach(c => needs.add(c));
    if (monster.name === 'wolfman') { needs.add('blue'); needs.add('red'); }
    if (monster.name === 'invisibleman') { needs.add('red'); state.mats.evidencePlaces.forEach(() => needs.add('red')); }
  }
  ctx.needs = needs;
  return needs;
}
const worthOf = (ctx, settings, ids, focus) => (ids ?? []).reduce((total, id) => total + itemWorth(ctx, settings, id, focus), 0);

function villagerGain(ctx, settings, villagerName, to) {
  const villager = ctx.state.villagers.find(entry => entry.name === villagerName);
  if (!villager) return 0;
  if (to === villager.home) return settings.villagerHome;
  const before = ctx.dist(villager.space)[villager.home] ?? 9;
  const after = ctx.dist(to)[villager.home] ?? 9;
  return settings.villagerStep * (before - after);
}

function scoreAction(ctx, settings, action, cache) {
  const me = ctx.me;
  const here = me?.space;
  const moveTo = to => potential(ctx, me, settings, to, cache) - potential(ctx, me, settings, here, cache) - danger(ctx, to, settings, cache) + danger(ctx, here, settings, cache);
  switch (action.type) {
    case 'defeat': return settings.defeat;
    case 'advance': {
      // Once both are taught, only a teach that brings them nearer each other is progress.
      const pair = action.monster === 'frankenstein' || action.monster === 'bride';
      if (pair && taught(ctx.state, 'frankenstein') && taught(ctx.state, 'bride')) return action.path?.length ? settings.advance + action.path.length : -1;
      return settings.advance + (action.moves?.length ?? 0) + (action.path?.length ?? 0);
    }
    case 'pickup': return (action.items?.length ? worthOf(ctx, settings, action.items, ctx.me && focusOf(ctx, ctx.me)) : settings.pickupPerItem) +
      reserveWorth(ctx, settings, action.items?.length || 1);
    case 'guide': return villagerGain(ctx, settings, action.villager, action.to);
    case 'move': return moveTo(action.to) + (action.with ?? []).reduce((total, villager) => total + villagerGain(ctx, settings, villager, action.to), 0);
    case 'share': {
      if (action.cure) return settings.shareUseful;
      const giver = ctx.state.heroes.find(hero => hero.seat === action.from);
      const taker = ctx.state.heroes.find(hero => hero.seat === action.to);
      if (!giver || !taker) return -1;
      const ids = action.items ?? [];
      if (ctx.plan && settings.planItems) {
        // Sharing moves Items to the Hero whose planned work spends their colour, from one whose work doesn't.
        const colours = seat => ctx.plan.intents?.[seat]?.colours ?? [];
        const moves = ids.map(id => ctx.item(id)?.colour).filter(Boolean);
        if (moves.length && giver.items.length - moves.length >= settings.reserveItems &&
            moves.every(colour => colours(action.to).includes(colour) && !colours(action.from).includes(colour))) return settings.shareUseful;
      }
      const useful = hero => goals(ctx, { ...hero, items: [...hero.items, ...ids] }, settings).filter(goal => goal.value >= settings.advance).length >
        goals(ctx, hero, settings).filter(goal => goal.value >= settings.advance).length;
      const giverNeeds = goals(ctx, giver, settings).filter(goal => goal.value >= settings.advance).length >
        goals(ctx, { ...giver, items: giver.items.filter(id => !ids.includes(id)) }, settings).filter(goal => goal.value >= settings.advance).length;
      return useful(taker) && !giverNeeds ? settings.shareUseful : -1;
    }
    case 'special':
      // The Archaeologist picks up next door (from), the Professor sends a Villager or a Hero one space, and the
      // others go somewhere (to).
      if (action.from) return worthOf(ctx, settings, ctx.state.itemsAt[action.from] ?? [], ctx.me && focusOf(ctx, ctx.me)) || settings.pickupPerItem;
      if (action.villager) return villagerGain(ctx, settings, action.villager, action.to);
      if (action.hero) return action.hero === ctx.me?.seat ? moveTo(action.to) : -1;
      return action.to ? moveTo(action.to) : -1;
    case 'pass': return 0;
    case 'consent':
    case 'answer': return 0;
    case 'perk': return scorePerk(ctx, settings, action, cache, moveTo);
    case 'end': return settings.endTurn;
    default: return -1;
  }
}

function scorePerk(ctx, settings, action, cache, moveTo) {
  const myTurn = cache.myTurn;
  switch (action.perk) {
    case 'dawn': return ctx.state.terror >= settings.dawnFromTerror ? settings.advance - settings.perkCost : -1;
    case 'night': return myTurn && cache.bestOther > settings.endTurn && (cache.actionsLeft ?? 0) <= 1 ? settings.advance / 2 - settings.perkCost : -1;
    case 'overstock': return myTurn ? settings.pickupPerItem - settings.perkCost / 2 : -1;
    case 'taxi':
    case 'rush':
    case 'hurry': {
      // Where the Perk takes the Hero is in its fields (to, or the end of path); older agents only said it in the
      // label, "Taxi the Mayor to the Barn".
      let to = action.to ?? action.path?.at(-1);
      let mine = action.hero ? action.hero === ctx.me?.seat : action.perk === 'hurry';
      if (!to) {
        const where = /(?:to|goes to) the ([A-Z][A-Za-z .'&-]*)$/.exec(action.label ?? '');
        to = where?.[1];
        mine = Boolean(ctx.me && (action.label ?? '').includes(`the ${heroNames[ctx.me.hero] ?? '?'}`));
      }
      return myTurn && mine && to && kindOf(ctx.state)[to] ? moveTo(to) * 2 - settings.perkCost : -1;
    }
    case 'repel':
      return ctx.monsters.some(monster => ctx.state.villagers.some(villager => villager.space === monster.space)) ? settings.villagerHome - settings.perkCost : -1;
    default:
      if (action.perk?.startsWith('place-') && action.place) {
        const near = ctx.monsters.find(monster => monster.name === action.monster);
        const crowded = near && ctx.state.villagers.some(villager => villager.space === near.space);
        return crowded ? settings.villagerHome - settings.perkCost : -1;
      }
      return -1;
  }
}

// Where the people would stand after an action, and the Items each Hero would hold: what the Monster deck's threat
// is read from. Only the Hero Phase's own changes are modelled; a Villager who reaches home leaves the board. Until its
// last action the Hero itself is read where it stands now: only where it ends the turn matters, so walking through
// danger to work isn't counted against it, while Villagers moved and Items held are.
function peopleAfter(ctx, action, last = true) {
  const people = horrifiedPeople(ctx.state).map(p => ({ ...p }));
  const hero = seat => people.find(p => p.hero === seat);
  const villager = name => people.find(p => p.villager === name);
  const me = ctx.me && hero(ctx.me.seat);
  const walk = (p, to) => {
    if (!p || !to || (p === me && !last)) return;
    p.space = to;
    if (p.villager && ctx.state.villagers.find(v => v.name === p.villager)?.home === to) people.splice(people.indexOf(p), 1);
  };
  switch (action.type) {
    case 'move':
      for (const name of action.with ?? []) walk(villager(name), action.to);
      walk(me, action.to);
      break;
    case 'guide': walk(villager(action.villager), action.to); break;
    case 'pickup': if (me) me.items += action.items?.length || 1; break;
    case 'advance':
    case 'defeat': if (me) me.items = Math.max(0, me.items - (action.items?.length ?? 0)); break;
    case 'share': {
      const n = action.items?.length ?? 0;
      const from = hero(action.from);
      const to = hero(action.to);
      if (from) from.items -= n;
      if (to) to.items += n;
      break;
    }
    case 'special':
      if (action.from) { if (me) me.items += (ctx.state.itemsAt[action.from] ?? []).length; }
      else if (action.villager) walk(villager(action.villager), action.to);
      else if (action.hero) walk(hero(action.hero), action.to);
      else walk(me, action.to);
      break;
    default:
  }
  return people;
}

// The Terror an action takes off the next Monster Phase's expected Terror (negative when it adds to it). A defeat takes
// its Monster's strikes off the table altogether.
function threatGain(ctx, settings, action, cache) {
  const strikes = ctx.plan?.threat?.strikes;
  if (!strikes || !cache.myTurn) return 0;
  let table = strikes;
  if (action.type === 'defeat') table = Object.fromEntries(Object.entries(strikes).filter(([name]) => name !== action.monster && !(action.monster === 'frankenstein' && name === 'bride')));
  return settings.threatWeight * (cache.threatNow - expectedHorrifiedTerror(ctx.state, table, peopleAfter(ctx, action, (cache.actionsLeft ?? 1) <= 1)));
}

// The team plan for a view, kept between calls by one planner per process (a new match starts a new plan). It is
// re-made only at a new turn or when the board's progress changes, not for every action.
const sharedPlanner = new HorrifiedTeamPlanner();
let lastPlan = null;
export function teamPlanFor(view) {
  const s = view.state;
  const key = JSON.stringify([view.matchId, view.round, view.turn?.seat, s.terror, s.coffins, s.tablet, s.boat, s.humanity, s.cureSpots,
    Object.keys(s.evidence), s.monsters.map(m => m.defeated), s.villagers.length, s.heroes.map(h => [h.space === null, h.cure])]);
  if (lastPlan?.key !== key) {
    const started = performance.now();
    lastPlan = { key, plan: sharedPlanner.plan(view) };
    const ms = performance.now() - started;
    teamPlanStats.plans++;
    teamPlanStats.ms += ms;
    teamPlanStats.max = Math.max(teamPlanStats.max, ms);
  }
  return lastPlan.plan;
}
// How many team plans this process has made and how long they took, for the benchmark.
export const teamPlanStats = { plans: 0, ms: 0, max: 0 };

// The Monster this seat's Hero works for: the team plan's when the teamPlan setting is on, otherwise by seat order.
export function horrifiedFocus(view, settings = defaultHorrifiedSettings, plan = null) {
  const ctx = context(view, settings.teamPlan ? plan ?? teamPlanFor(view) : null);
  return ctx.me ? focusOf(ctx, ctx.me) : null;
}

// Every legal action with its score, best first (ties keep the agent's order). With the teamPlan setting on, the
// scores follow the team plan (passed in, or made here) and count the Terror each action is expected to save.
export function scoreHorrifiedActions(view, settings = defaultHorrifiedSettings, { plan = null } = {}) {
  const ctx = context(view, settings.teamPlan && view.state && view.phase === 'playing' ? plan ?? teamPlanFor(view) : null);
  const myTurn = view.turn?.seat === view.seat && view.turn.step === 'hero' && view.phase === 'playing';
  const cache = { myTurn, actionsLeft: view.turn?.actionsLeft };
  cache.goals = ctx.me ? goals(ctx, ctx.me, settings) : [];
  if (ctx.plan?.threat?.strikes) cache.threatNow = expectedHorrifiedTerror(ctx.state, ctx.plan.threat.strikes);
  const score = action => scoreAction(ctx, settings, action, cache) + threatGain(ctx, settings, action, cache);
  const nonPerk = view.legalActions.filter(action => action.type !== 'perk');
  cache.bestOther = Math.max(-Infinity, ...nonPerk.map(score));
  return view.legalActions
    .map((action, index) => ({ action, index, score: score(action) }))
    .sort((a, b) => b.score - a.score || a.index - b.index);
}

// The rules-based Buddy's choice. Outside its turn it passes on its Perks unless playing one is clearly good. It
// only ever returns the ID of an offered action (or null when nothing is offered).
export function chooseHorrifiedRules(view, settings = defaultHorrifiedSettings, { optional = false, plan = null } = {}) {
  if (view.decision?.options.length) return chooseDecision(view, settings);
  if (!view.legalActions.length) return null;
  const [best] = scoreHorrifiedActions(view, settings, { plan });
  if (optional && best.score <= 0) return view.legalActions.find(action => action.type === 'pass')?.id ?? null;
  return best.action.id;
}

// A particular question from the table: another Hero's request (say yes, as a teammate), or one of the Monster
// Phase's two questions. Block a hit (discard Items) from Terror blockFromTerror; let a Monster attack the Hero
// holding the most Items, who can best block.
function chooseDecision(view, settings) {
  const { kind, prompt, options } = view.decision;
  if (kind === 'consent') return (options.find(option => option.answer === (agreeHorrifiedRules(settings) ? 'yes' : 'no')) ?? options[0]).id;
  if (/stay on the board\?$/.test(prompt) && options.length === 2) return (view.state.terror >= settings.blockFromTerror ? options[0] : options[1]).id;
  if (/^Who does .* attack\?$/.test(prompt)) {
    const items = option => {
      const hero = view.state.heroes.find(entry => option.label.toLowerCase() === `the ${(heroNames[entry.hero] ?? '').toLowerCase()}`);
      return hero ? hero.items.length : -1;
    };
    return [...options].sort((a, b) => items(b) - items(a))[0].id;
  }
  return options[0].id;
}

// Whether this seat agrees when another Hero asks to take its Item or move its Hero.
export function agreeHorrifiedRules(settings = defaultHorrifiedSettings) {
  return settings.agree !== false;
}

// Words ---------------------------------------------------------------------------------------------------------
const the = space => `the ${space}`;
const heroOfSeat = (view, seat) => view.state.heroes.find(hero => hero.seat === seat);
const itemText = (view, ids) => {
  const items = (ids ?? []).map(id => view.state.items[String(id)]).filter(Boolean);
  if (!items.length) return `${ids?.length ?? 0} ${ids?.length === 1 ? 'Item' : 'Items'}`;
  return items.map(item => `a ${item.colour} ${item.strength ?? '?'}`).join(' and ');
};
// Without the article, after "their": "red 4 and blue 2".
const bareItems = (view, ids) => itemText(view, ids).replace(/\ba (red|blue|yellow) /g, '$1 ');
const lowerFirst = text => text ? text[0].toLowerCase() + text.slice(1) : text;
const listed = items => items.length < 2 ? items.join('') : items.slice(0, -1).join(', ') + ' and ' + items.at(-1);

export function seatLabel(view, colour) {
  const seat = view.seats.find(entry => entry.colour === colour);
  const who = seat?.controller === 'person' ? 'a person' : 'Buddy';
  return `${colour} (${who}${seat?.hero ? ', the ' + (heroNames[seat.hero] ?? seat.hero) : ''})`;
}

// What an action does, in a few plain words after the seat's name: "guides Maria to the Barn".
export function describeHorrifiedAction(view, action) {
  switch (action.type) {
    case 'move': return `moves to ${the(action.to)}${action.with?.length ? ' with ' + listed(action.with) : ''}`;
    case 'guide': return `guides ${action.villager} to ${the(action.to)}`;
    case 'pickup': return `picks up ${itemText(view, action.items)}`;
    case 'share':
      if (action.from === view.seat) return `gives ${action.cure ? 'the Cure' : itemText(view, action.items)} to ${action.to}`;
      return `takes ${itemText(view, action.items)} from ${action.from}`;
    case 'advance': return `works on ${monsterNames[action.monster] ?? action.monster}'s task with ${itemText(view, action.items)}`;
    case 'defeat': return `defeats ${monsterNames[action.monster] ?? action.monster}`;
    case 'special':
      if (action.from) return `picks up ${itemText(view, view.state.itemsAt[action.from])} from ${the(action.from)}`;
      if (action.villager) return `sends ${action.villager} to ${the(action.to)}`;
      if (action.hero) return `sends ${action.hero} to ${the(action.to)}`;
      return `goes straight to ${the(action.to)}`;
    case 'perk': return `plays a Perk: ${lowerFirst(action.label || perkNames[action.perk] || 'a Perk')}`;
    case 'pass': return 'keeps its Perk for now';
    case 'consent': return action.answer === 'yes' ? 'says yes' : 'says no';
    case 'answer': return `chooses: ${lowerFirst(action.label)}`;
    case 'end': return 'ends the turn';
    default: return lowerFirst(action.label || 'does something');
  }
}

// The status command's summary: whose turn, Terror, and the Monsters still in the game.
export function describeHorrifiedPublic(view) {
  if (view.phase === 'seating' || !view.state) return 'Horrified has not started yet. Choose the seats, then type start.';
  const monsters = view.state.monsters.filter(monster => !monster.defeated).map(monster => monsterNames[monster.name] ?? monster.name);
  const winner = view.winner === 'heroes' ? ' The Heroes won.' : view.winner === 'monsters' ? ' The Monsters won.' : '';
  const turn = view.turn ? ` It's ${seatLabel(view, view.turn.seat)}'s turn, with ${view.turn.actionsLeft} ${view.turn.actionsLeft === 1 ? 'action' : 'actions'} left.` : '';
  return `Round ${view.round}. Terror ${view.state.terror} of 7. Monsters left: ${monsters.length ? listed(monsters) : 'none'}.${turn}${winner}`;
}

// The lettered question for a local model or desktop assistant: the rules-based Buddy's best few options, in
// plain words, built only from the validated view.
const optionLetter = index => String.fromCharCode(65 + index);
export function horrifiedQuestion(view, settings = defaultHorrifiedSettings, { optional = false, top = 8 } = {}) {
  const ranked = scoreHorrifiedActions(view, settings).map(entry => entry.action).filter(action => action.type !== 'pass');
  const chosen = ranked.slice(0, top);
  const end = ranked.find(action => action.type === 'end');
  if (end && !chosen.includes(end)) chosen.push(end);
  const pass = view.legalActions.find(action => action.type === 'pass');
  if (!chosen.length && !pass && !optional) throw Error('Invalid table view');
  const words = action => action.label || describeHorrifiedAction(view, action);
  const options = chosen.map((action, index) => `${optionLetter(index)}: ${words(action)}${action.needsConsentFrom ? ` (${action.needsConsentFrom} must agree)` : ''}`);
  if (optional) options.push(`${optionLetter(chosen.length)}: ${pass ? 'keep my Perk for now' : 'do nothing for now'}`);
  const me = heroOfSeat(view, view.seat);
  const state = view.state;
  const facts = [
    `You are Buddy, playing the ${heroNames[me?.hero] ?? 'Hero'} at the ${view.seat} seat in Horrified, a cooperative game. Everyone wins together by defeating every Monster before Terror reaches 7 or the Monster cards run out.`,
    `Terror is ${state.terror} of 7. Monster cards left: ${state.monsterCardsLeft}.`,
    `Monsters: ${state.monsters.filter(monster => !monster.defeated).map(monster => `${monsterNames[monster.name]} at ${the(monster.space)}`).join(', ') || 'none'}.`,
    `Villagers: ${state.villagers.map(villager => `${villager.name} at ${the(villager.space)} (home: ${the(villager.home)})`).join(', ') || 'none'}.`,
    `Heroes: ${state.heroes.map(hero => `${hero.seat} the ${heroNames[hero.hero] ?? hero.hero} at ${hero.space ? the(hero.space) : 'the Hospital'} with ${itemText(view, hero.items)}`).join('; ')}.`,
    view.turn?.seat === view.seat ? `It's your turn, with ${view.turn.actionsLeft} actions left.` : "It isn't your turn; you may play a Perk.",
    'Options:',
    ...options,
    'Return JSON with choice equal to one letter.',
  ];
  return {
    prompt: facts.join('\n'), letters: options.map((_, index) => optionLetter(index)), name: 'horrified_turn',
    actions: [...chosen.map(action => action.id), ...(optional ? [pass?.id ?? null] : [])],
  };
}

// A local model or desktop assistant chooses; a single sensible option is played without asking.
export async function chooseHorrifiedModel(view, pick, settings = defaultHorrifiedSettings, { optional = false } = {}) {
  if (view.decision?.options.length) return chooseDecision(view, settings);
  if (!view.legalActions.length) return null;
  if (optional) {
    const rules = chooseHorrifiedRules(view, settings, { optional: true });
    const pass = view.legalActions.find(action => action.type === 'pass');
    if (rules === null || rules === pass?.id) return rules;
  }
  const question = horrifiedQuestion(view, settings, { optional });
  if (question.actions.length === 1) return question.actions[0];
  const index = question.letters.indexOf(await pick(question));
  if (index < 0) throw Error('Invalid model response');
  return question.actions[index];
}

// The yes or no question when another Hero asks this seat.
export function consentQuestion(view, request) {
  return {
    prompt: [
      `You are Buddy, playing the ${heroNames[heroOfSeat(view, view.seat)?.hero] ?? 'Hero'} at the ${view.seat} seat in Horrified, a cooperative game.`,
      `The table asks: ${request.text}`,
      'Saying yes helps the team when the move is a good one; saying no only makes them choose again.',
      'Options:', 'A: yes', 'B: no', 'Return JSON with choice equal to one letter.',
    ].join('\n'),
    letters: ['A', 'B'], name: 'horrified_consent', answers: [true, false],
  };
}

// What an action that needs another player's yes would do, in the agent's words: "take the Torch from the Mayor".
export function consentText(view, action) {
  if (action.label) return lowerFirst(action.label);
  if (action.type === 'share') return `take ${bareItems(view, action.items)} from ${action.from}`;
  return 'play a Perk on their Hero';
}

const publicAction = action => Object.fromEntries(['type', 'label', 'to', 'from', 'hero', 'villager', 'with', 'items', 'monster', 'perk', 'path', 'cure', 'answer', 'option']
  .filter(field => action[field] !== undefined).map(field => [field, Array.isArray(action[field]) ? [...action[field]] : action[field]]));

// The version 2 loop's view of Horrified (src/multi-seat.js). History records hold only public facts.
// Every name in the game, for the tutor's check that Buddy's note names only what the step's own text names.
function teachingNames(view, board = horrifiedBoard()) {
  const items = Object.values(view.state?.items ?? {}).map(entry => entry.name).filter(Boolean);
  return [...new Set([
    ...Object.keys(board.spaces), ...Object.keys(board.homes), ...Object.values(monsterNames).map(monster => monster.replace(/^the /, '')),
    ...Object.values(heroNames), ...items,
  ])];
}

// What Buddy explains now, if anything: the tutorial step on screen, or a guided game's pause. The key says when it's
// a new one; stepId is what the teach request names.
function teachingLesson(view) {
  const tutorial = view.status === 'tutorial' ? view.tutorial : null;
  if (tutorial) {
    if (tutorial.status !== 'teaching' || !tutorial.text) return null;
    const { game, stepId, step, total, title, text, hint, needsPractice } = tutorial;
    return { kind: 'tutorial', key: `${tutorial.id}:${stepId}`, stepId, step: { game, stepId, step, total, title, text, hint, needsPractice, names: teachingNames(view) } };
  }
  const guide = view.guide;
  if (!guide || !guide.text) return null;
  const hero = `the ${heroNames[view.seats.find(seat => seat.colour === guide.seat)?.hero] ?? guide.seat}`;
  const title = guide.kind === 'hero' ? `Before ${hero} plays` : `The Monster Phase after ${hero}'s turn`;
  return { kind: 'guide', key: `guide:${guide.id}`, stepId: guide.id, step: { game: 'horrified', kind: 'guide', title, text: guide.text, names: teachingNames(view) } };
}

export const horrifiedAdapter = {
  game: 'horrified',
  title: 'Horrified',
  lesson: teachingLesson,
  validatePublic: validateHorrifiedPublic,
  validateSeatView: validateHorrifiedSeatView,
  describe: describeHorrifiedPublic,
  label: seatLabel,
  heroName: hero => `the ${heroNames[hero] ?? hero}`,
  actionText: describeHorrifiedAction,
  consentText,
  finishLine: view => view.winner === 'heroes' ? 'Horrified is over: the Heroes won.' : 'Horrified is over: the Monsters won.',
  actRecord: (view, seat, action, time = new Date().toISOString()) => ({
    time, game: 'horrified', type: 'act', matchId: view.matchId, revision: view.revision, round: view.round, seat,
    hero: view.seats.find(entry => entry.colour === seat)?.hero ?? null, action: publicAction(action),
  }),
  finishRecord: (view, time = new Date().toISOString()) => ({
    time, game: 'horrified', type: 'finish', matchId: view.matchId, revision: view.revision, round: view.round, winner: view.winner,
    result: view.result, note: view.note, terror: view.state.terror,
    monstersLeft: view.state.monsters.filter(monster => !monster.defeated).map(monster => monster.name),
    seats: view.seats.map(seat => ({ colour: seat.colour, controller: seat.controller, hero: seat.hero })),
  }),
};
