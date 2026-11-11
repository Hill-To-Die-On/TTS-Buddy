import { defaultResources } from './resources.js';

// Horrified (Universal Monsters) on protocol version 2 (docs/multi-seat.md): the views Buddy reads, the rules-based
// cooperative Buddy, and the lettered question a local model or desktop assistant answers. Everything in Horrified
// is public apart from the order of the decks and the item bag, so a seat view adds only that seat's legal actions.

export const horrifiedResources = Object.freeze({ ...defaultResources });

const colours = new Set(['White', 'Brown', 'Red', 'Orange', 'Yellow', 'Green', 'Teal', 'Blue', 'Purple', 'Pink', 'Grey', 'Black']);
const controllers = new Set(['person', 'buddy', 'empty']);
const phases = new Set(['setup', 'hero', 'monster', 'finished']);
const statuses = new Set(['running', 'paused', 'attention']);
const waitKinds = new Set(['start', 'turn', 'perk', 'consent', 'decision', 'done']);
const itemColours = new Set(['red', 'blue', 'yellow']);
const spaceKinds = new Set(['place', 'street', 'bridge', 'water']);
const actionTypes = new Set(['move', 'guide', 'pickup', 'share', 'advance', 'defeat', 'special', 'perk', 'end', 'choose']);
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

function validateState(state) {
  if (!state || typeof state !== 'object') invalid();
  const items = {};
  for (const [id, item] of map(state.items, 200)) {
    if (!/^\d{1,4}$/.test(id) || !item || !itemColours.has(item.colour) || !name(item.place) || !(item.strength === null || item.strength === undefined || int(item.strength, 0, 20))) invalid();
    items[id] = { name: line(item.name, 40), colour: item.colour, strength: item.strength ?? null, place: item.place };
  }
  const itemsAt = {};
  for (const [space, ids] of map(state.itemsAt, 40)) itemsAt[asName(space)] = ints(ids, 60);
  const tablet = {};
  for (const [spot, scarab] of map(state.tablet, 7)) {
    if (!/^([1-6]|centre)$/.test(spot) || !scarab || !int(scarab.n, 1, 6) || typeof scarab.up !== 'boolean') invalid();
    tablet[spot] = { n: scarab.n, up: scarab.up };
  }
  const humanity = {};
  for (const [who, value] of map(state.humanity, 2)) humanity[who === 'bride' ? 'bride' : who === 'frankenstein' ? 'frankenstein' : invalid()] = int(value, 0, 100) ? value : invalid();
  const evidence = {};
  for (const [place, id] of map(state.evidence, 10)) evidence[asName(place)] = int(id, 1) ? id : invalid();
  const spaces = {};
  for (const [space, kind] of map(state.map?.spaces, 60)) spaces[asName(space)] = spaceKinds.has(kind) ? kind : invalid();
  const pairs = value => list(value, 120).map(pair => Array.isArray(pair) && pair.length === 2 && pair.every(space => spaces[space]) ? [pair[0], pair[1]] : invalid());
  const mats = state.mats ?? {};
  return {
    terror: int(state.terror, 0, 20) ? state.terror : invalid(),
    frenzy: orNull(state.frenzy, asKey),
    monsterCardsLeft: int(state.monsterCardsLeft, 0, 100) ? state.monsterCardsLeft : invalid(),
    heroes: list(state.heroes, 8).map(hero => ({
      seat: asColour(hero?.seat), hero: asKey(hero.hero), space: orNull(hero.space, asName), items: ints(hero.items, 60),
      perks: list(hero.perks, 20).map(perk => int(perk?.card, 1) && key(perk.perk) ? { card: perk.card, perk: perk.perk } : invalid()),
      cure: hero.cure === true,
    })),
    monsters: list(state.monsters, 10).map(monster => ({
      name: asKey(monster?.name), space: orNull(monster.space, asName), defeated: monster.defeated === true, frenzy: monster.frenzy === true,
    })),
    villagers: list(state.villagers, 20).map(villager => ({ name: asName(villager?.name), space: asName(villager.space), home: asName(villager.home) })),
    items, itemsAt, tablet, humanity, evidence,
    coffins: names(state.coffins, 10),
    smashed: int(state.smashed ?? 0, 0, 10) ? state.smashed ?? 0 : invalid(),
    boat: int(state.boat ?? 1, 0, 100) ? state.boat ?? 1 : invalid(),
    boatLength: int(state.boatLength ?? 0, 0, 100) ? state.boatLength ?? 0 : invalid(),
    cureSpots: list(state.cureSpots, 10).map(id => id === null ? null : int(id, 1) ? id : invalid()),
    map: { spaces, paths: pairs(state.map?.paths), waterPaths: pairs(state.map?.waterPaths) },
    mats: {
      humanityTarget: Object.fromEntries(map(mats.humanityTarget, 2).map(([who, n]) => [who === 'bride' ? 'bride' : who === 'frankenstein' ? 'frankenstein' : invalid(), int(n, 0, 100) ? n : invalid()])),
      evidencePlaces: names(mats.evidencePlaces, 10),
      boatPath: list(mats.boatPath, 40).map(step => step === 'start' || itemColours.has(step) ? step : invalid()),
      cureStrengths: list(mats.cureStrengths, 10).map(n => int(n, 0, 10) ? n : invalid()),
      coffinPlaces: names(mats.coffinPlaces, 10),
    },
  };
}

const spots = value => typeof value === 'string' && /^([1-6]|centre)$/.test(value);
function validateAction(action) {
  if (!action || typeof action.id !== 'string' || !/^[\x21-\x7e]{1,60}$/.test(action.id) || !actionTypes.has(action.type)) invalid();
  const out = { id: action.id, type: action.type };
  if (action.needsConsentFrom !== undefined && action.needsConsentFrom !== null) out.needsConsentFrom = asColour(action.needsConsentFrom);
  const copy = (field, check) => { if (action[field] !== undefined && action[field] !== null) out[field] = check(action[field]); };
  const seatOrSpace = value => colour(value) || name(value) ? value : invalid();
  copy('to', seatOrSpace);
  copy('from', seatOrSpace);
  copy('villager', asName);
  copy('with', value => names(value, 12));
  copy('items', value => ints(value, 12));
  copy('cure', value => value === true);
  copy('monster', asKey);
  copy('path', value => names(value, 10));
  copy('moves', value => list(value, 10).map(move => spots(move?.flip) ? { flip: move.flip }
    : Array.isArray(move?.slide) && move.slide.length === 2 && move.slide.every(spots) ? { slide: [move.slide[0], move.slide[1]] } : invalid()));
  copy('spot', value => int(value, 1, 10) ? value : invalid());
  copy('special', asKey);
  copy('perk', asKey);
  copy('card', value => int(value, 1) ? value : invalid());
  copy('hero', asColour);
  copy('heroes', value => list(value, 8).map(asColour));
  copy('space', asName);
  copy('place', asName);
  copy('paths', value => Object.fromEntries(map(value, 8).map(([monster, steps]) => [asKey(monster), names(steps, 4)])));
  copy('kind', asKey);
  copy('option', value => line(value, 60));
  copy('text', value => line(value, 120));
  return out;
}

// A whitelisted copy of the agent's public view. Anything not listed is dropped; anything listed with the wrong
// shape refuses the whole view.
export function validateHorrifiedPublic(view) {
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
    seat: asColour(view.turn.seat), step: asKey(view.turn.step), actionsLeft: int(view.turn.actionsLeft, 0, 20) ? view.turn.actionsLeft : invalid(),
  };
  const consent = view.consent === undefined || view.consent === null ? null : {
    id: typeof view.consent.id === 'string' && /^[\x21-\x7e]{1,80}$/.test(view.consent.id) ? view.consent.id : invalid(),
    from: asColour(view.consent.from), to: asColour(view.consent.to),
    actionId: typeof view.consent.actionId === 'string' && /^[\x21-\x7e]{1,60}$/.test(view.consent.actionId) ? view.consent.actionId : invalid(),
    answer: view.consent.answer === 'yes' || view.consent.answer === 'no' ? view.consent.answer : view.consent.answer == null ? null : invalid(),
  };
  return {
    protocol: 2, game: 'horrified', matchId: view.matchId, revision: view.revision, phase: view.phase, status: view.status,
    busy: view.busy, round: view.round, note: line(view.note, 300), seats, turn,
    waitingFor: list(view.waitingFor, 16).map(wait => ({ seat: asColour(wait?.seat), kind: waitKinds.has(wait.kind) ? wait.kind : invalid() })),
    state: validateState(view.state), consent,
    announcements: list(view.announcements, 50).map(item => int(item?.seq) ? { seq: item.seq, text: line(item.text, 300) } : invalid()),
    winner: view.winner === 'heroes' || view.winner === 'monsters' ? view.winner : view.winner == null ? null : invalid(),
    result: view.result == null ? null : { reason: line(view.result.reason, 100) },
  };
}

// A seat's view: the public view plus that seat's legal actions and any particular question it is asked. It must
// be the view of the seat Buddy asked for.
export function validateHorrifiedSeatView(view, seat) {
  const out = validateHorrifiedPublic(view);
  if (view.seat !== seat) invalid();
  const ids = new Set();
  const legalActions = list(view.legalActions, 120).map(action => {
    const checked = validateAction(action);
    if (ids.has(checked.id)) invalid();
    ids.add(checked.id);
    return checked;
  });
  const decision = view.decision == null ? null : {
    kind: asKey(view.decision.kind), prompt: line(view.decision.prompt, 300), options: list(view.decision.options, 20).map(validateAction),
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
  pickupPerItem: 8, // each Item picked up
  shareUseful: 15, // handing an Item to a Hero who can use it on a task when the giver can't
  distanceDecay: 0.7, // how much a goal is worth per space away (0 to 1)
  dangerPenalty: 12, // ending up in a Monster's space without a task there
  endTurn: 0.05, // ending the turn: anything worth more is done first, so spare actions walk towards a goal
  perkCost: 10, // what playing a Perk card costs (it's gone once played)
  dawnFromTerror: 4, // play Break of Dawn from this Terror level
  blockFromTerror: 0, // spend Items to block hits from this Terror level (a defeated Hero adds Terror too)
  focusBonus: 1.5, // how much more a Hero's own Monster's task counts than another's
  agree: true, // say yes when another Hero asks to take an Item or move this Hero
});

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

function context(view) {
  const state = view.state;
  const land = graph(state);
  const cache = new Map();
  const dist = from => {
    if (!cache.has(from)) cache.set(from, distances(state, land, from));
    return cache.get(from);
  };
  const me = state.heroes.find(hero => hero.seat === view.seat);
  const monsters = state.monsters.filter(monster => !monster.defeated && monster.space);
  return { state, land, dist, me, monsters, item: id => state.items[String(id)] };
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
    bonus = (monster.name === 'bride' ? 'frankenstein' : monster.name) === focus ? settings.focusBonus : 1;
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
  return total;
}

// What an Item is worth: most for a colour this Hero's own Monster needs, less for one another task needs.
const needsOf = { dracula: ['red', 'yellow'], mummy: ['yellow', 'red'], frankenstein: ['yellow', 'blue'], creature: ['red', 'blue', 'yellow'], wolfman: ['blue', 'red'], invisibleman: ['red'] };
function itemWorth(ctx, settings, id, focus) {
  const colour = ctx.item(id)?.colour;
  if (!colour) return settings.pickupPerItem / 2;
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
    case 'pickup': return action.items?.length ? worthOf(ctx, settings, action.items, ctx.me && focusOf(ctx, ctx.me)) : settings.pickupPerItem;
    case 'guide': return villagerGain(ctx, settings, action.villager, action.to);
    case 'move': return moveTo(action.to) + (action.with ?? []).reduce((total, villager) => total + villagerGain(ctx, settings, villager, action.to), 0);
    case 'share': {
      if (action.cure) return settings.shareUseful;
      const giver = ctx.state.heroes.find(hero => hero.seat === action.from);
      const taker = ctx.state.heroes.find(hero => hero.seat === action.to);
      if (!giver || !taker) return -1;
      const ids = action.items ?? [];
      const useful = hero => goals(ctx, { ...hero, items: [...hero.items, ...ids] }, settings).filter(goal => goal.value >= settings.advance).length >
        goals(ctx, hero, settings).filter(goal => goal.value >= settings.advance).length;
      const giverNeeds = goals(ctx, giver, settings).filter(goal => goal.value >= settings.advance).length >
        goals(ctx, { ...giver, items: giver.items.filter(id => !ids.includes(id)) }, settings).filter(goal => goal.value >= settings.advance).length;
      return useful(taker) && !giverNeeds ? settings.shareUseful : -1;
    }
    case 'special':
      if (action.special === 'pickup-adjacent') return action.items?.length ? worthOf(ctx, settings, action.items, ctx.me && focusOf(ctx, ctx.me)) : settings.pickupPerItem;
      if (action.special === 'nudge') return action.villager ? villagerGain(ctx, settings, action.villager, action.to) : -1;
      return action.to ? moveTo(action.to) : -1;
    case 'perk': return scorePerk(ctx, settings, action, cache, moveTo);
    case 'end': return settings.endTurn;
    case 'choose': return 0;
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
    case 'rush': {
      const to = action.to ?? action.path?.at(-1);
      return myTurn && (!action.hero || action.hero === ctx.me?.seat) && to ? moveTo(to) * 2 - settings.perkCost : -1;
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

// Every legal action with its score, best first (ties keep the agent's order).
export function scoreHorrifiedActions(view, settings = defaultHorrifiedSettings) {
  const ctx = context(view);
  const myTurn = view.turn?.seat === view.seat && view.phase === 'hero';
  const cache = { myTurn, actionsLeft: view.turn?.actionsLeft };
  cache.goals = ctx.me ? goals(ctx, ctx.me, settings) : [];
  const nonPerk = view.legalActions.filter(action => action.type !== 'perk');
  cache.bestOther = Math.max(-Infinity, ...nonPerk.map(action => scoreAction(ctx, settings, action, cache)));
  return view.legalActions
    .map((action, index) => ({ action, index, score: scoreAction(ctx, settings, action, cache) }))
    .sort((a, b) => b.score - a.score || a.index - b.index);
}

// The rules-based Buddy's choice. For a decision it may pass on (a Perk outside its turn) it returns null when
// nothing is worth doing. It only ever returns the ID of an offered action.
export function chooseHorrifiedRules(view, settings = defaultHorrifiedSettings, { optional = false } = {}) {
  if (view.decision?.options.length) return chooseDecision(view, settings);
  if (!view.legalActions.length) return null;
  const [best] = scoreHorrifiedActions(view, settings);
  if (optional && best.score <= 0) return null;
  return best.action.id;
}

// A particular question from the table during the Monster Phase: block hits only when Terror is high.
function chooseDecision(view, settings) {
  const options = view.decision.options;
  if (view.decision.kind === 'block') {
    const wanted = view.state.terror >= settings.blockFromTerror ? 'block' : 'yield';
    return (options.find(option => option.option === wanted) ?? options[0]).id;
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
      if (action.special === 'pickup-adjacent') return `picks up ${itemText(view, action.items)} from ${the(action.from)}`;
      if (action.villager) return `nudges ${action.villager} to ${the(action.to)}`;
      return `goes straight to ${the(action.to)}`;
    case 'perk': {
      const what = perkNames[action.perk] ?? 'a Perk';
      const where = action.to && !colours.has(action.to) ? ` to go to ${the(action.to)}` : action.path?.length ? ` to walk to ${the(action.path.at(-1))}` : '';
      return `plays a Perk for ${what}${where}`;
    }
    case 'end': return 'ends the turn';
    case 'choose': return `chooses ${action.option ?? 'an option'}`;
    default: return 'does something';
  }
}

// The status command's summary: whose turn, Terror, and the Monsters still in the game.
export function describeHorrifiedPublic(view) {
  if (view.phase === 'setup') return 'Horrified has not started yet. Choose the seats, then type start.';
  const monsters = view.state.monsters.filter(monster => !monster.defeated).map(monster => monsterNames[monster.name] ?? monster.name);
  const winner = view.winner === 'heroes' ? ' The Heroes won.' : view.winner === 'monsters' ? ' The Monsters won.' : '';
  const turn = view.turn ? ` It's ${seatLabel(view, view.turn.seat)}'s turn, with ${view.turn.actionsLeft} ${view.turn.actionsLeft === 1 ? 'action' : 'actions'} left.` : '';
  return `Round ${view.round}. Terror ${view.state.terror} of 7. Monsters left: ${monsters.length ? listed(monsters) : 'none'}.${turn}${winner}`;
}

// The lettered question for a local model or desktop assistant: the rules-based Buddy's best few options, in
// plain words, built only from the validated view.
const optionLetter = index => String.fromCharCode(65 + index);
export function horrifiedQuestion(view, settings = defaultHorrifiedSettings, { optional = false, top = 8 } = {}) {
  const ranked = scoreHorrifiedActions(view, settings).map(entry => entry.action);
  const chosen = ranked.slice(0, top);
  const end = ranked.find(action => action.type === 'end');
  if (end && !chosen.includes(end)) chosen.push(end);
  if (!chosen.length) throw Error('Invalid table view');
  const options = chosen.map((action, index) => `${optionLetter(index)}: ${describeHorrifiedAction(view, action)}${action.needsConsentFrom ? ` (${action.needsConsentFrom} must agree)` : ''}`);
  if (optional) options.push(`${optionLetter(chosen.length)}: do nothing for now`);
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
    actions: [...chosen.map(action => action.id), ...(optional ? [null] : [])],
  };
}

// A local model or desktop assistant chooses; a single sensible option is played without asking.
export async function chooseHorrifiedModel(view, pick, settings = defaultHorrifiedSettings, { optional = false } = {}) {
  if (view.decision?.options.length) return chooseDecision(view, settings);
  if (!view.legalActions.length) return null;
  if (optional && chooseHorrifiedRules(view, settings, { optional: true }) === null) return null;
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
      `${seatLabel(view, request.from)} wants to ${request.text.replace(/\btheir\b/g, 'your')}. It needs your yes.`,
      'Options:', 'A: yes', 'B: no', 'Return JSON with choice equal to one letter.',
    ].join('\n'),
    letters: ['A', 'B'], name: 'horrified_consent', answers: [true, false],
  };
}

// What an action that needs another player's yes would do to them, as "take their red 4".
export function consentText(view, action) {
  if (action.type === 'share') return `take their ${bareItems(view, action.items)}`;
  if (action.type === 'special') return `move their Hero to ${the(action.to)}`;
  if (action.type === 'perk') {
    if (action.perk === 'gather') return `bring their Hero to ${the(action.space)}`;
    if (action.perk === 'delivery') return `pass their ${bareItems(view, action.items)} to ${action.to}`;
    if (action.to && !colours.has(action.to)) return `send their Hero to ${the(action.to)}`;
    if (action.path?.length) return `walk their Hero to ${the(action.path.at(-1))}`;
  }
  return 'play a Perk on their Hero';
}

const reasonWords = { terror: 'Terror reached 7', time: 'the Monster cards ran out' };
const publicAction = action => Object.fromEntries(['type', 'to', 'from', 'villager', 'with', 'items', 'monster', 'special', 'perk', 'space', 'path', 'cure']
  .filter(field => action[field] !== undefined).map(field => [field, Array.isArray(action[field]) ? [...action[field]] : action[field]]));

// The version 2 loop's view of Horrified (src/multi-seat.js). History records hold only public facts.
export const horrifiedAdapter = {
  game: 'horrified',
  title: 'Horrified',
  validatePublic: validateHorrifiedPublic,
  validateSeatView: validateHorrifiedSeatView,
  describe: describeHorrifiedPublic,
  label: seatLabel,
  heroName: hero => `the ${heroNames[hero] ?? hero}`,
  actionText: describeHorrifiedAction,
  consentText,
  finishLine: view => view.winner === 'heroes'
    ? 'Horrified is over: the Heroes won.'
    : `Horrified is over: the Monsters won${view.result?.reason ? ` (${reasonWords[view.result.reason] ?? view.result.reason})` : ''}.`,
  actRecord: (view, seat, action, time = new Date().toISOString()) => ({
    time, game: 'horrified', type: 'act', matchId: view.matchId, revision: view.revision, round: view.round, seat,
    hero: view.seats.find(entry => entry.colour === seat)?.hero ?? null, action: publicAction(action),
  }),
  finishRecord: (view, time = new Date().toISOString()) => ({
    time, game: 'horrified', type: 'finish', matchId: view.matchId, revision: view.revision, round: view.round, winner: view.winner,
    reason: view.result?.reason ?? null, terror: view.state.terror,
    monstersLeft: view.state.monsters.filter(monster => !monster.defeated).map(monster => monster.name),
    seats: view.seats.map(seat => ({ colour: seat.colour, controller: seat.controller, hero: seat.hero })),
  }),
};
