// Tendencies (docs/strategy.md, section 5; strategy phase S6): small counters with decay about how a play group plays,
// learned across games from public facts only, and bounded when they move an estimate. Kept per play group, per game
// and per side by src/learnings.js (tendencyStore); read on the table by the shared opponent model
// (tts/strategy/opponent.lua), which takes the digest for its own seat's side alone.
//
// A tendency counts yes and no observations of one habit of the other side: for Imperial Assault, whether they go for
// objectives rather than fights, whether a hero rests when low, whether they split up. Each game's counts are scaled
// so one game adds at most perGame observations, and earlier counts decay by decay a game, so recent games count most.
// Its lean, from -1 to 1, is (yes - no) / (yes + no). It is drafted, and moves nothing, until it has seen minSeen
// observations; then it moves an estimate by at most its bound (and never by more than maxBound).
//
// Nothing hidden is ever counted: a fact keeps only its kind, side and round (publicFact), a fact marked hidden or
// private is dropped, a kind the game doesn't list is ignored, and facts about the learner's own side are ignored.

export const tendencySchema = 1;
export const tendencySettings = Object.freeze({ bound: 0.2, maxBound: 0.5, minSeen: 5, decay: 0.8, perGame: 10 });

// Each game's tendencies: the sides, and for each tendency the fact kinds that count as yes and no, its bound, and
// what it means in words. The Lua game half (tts/imperial-assault/strategy/reads.lua) gives the facts.
export const tendencyGames = Object.freeze({
  'imperial-assault': Object.freeze({
    sides: Object.freeze(['rebel', 'imperial']),
    tendencies: Object.freeze({
      objective: Object.freeze({ yes: 'progress', no: 'fight', bound: 0.2, says: 'goes for its objectives rather than a fight' }),
      rests: Object.freeze({ yes: 'rest', no: 'press', bound: 0.2, says: 'rests a hero that is low on health' }),
      splits: Object.freeze({ yes: 'apart', no: 'together', bound: 0.2, says: 'splits up' }),
    }),
  }),
});

const round4 = value => Math.round(value * 1e4) / 1e4;
const isCount = value => typeof value === 'number' && Number.isFinite(value) && value >= 0;

function definition(game, side) {
  const def = tendencyGames[game];
  if (!def) throw Error(`Buddy keeps no tendencies for the game ${game}`);
  if (!def.sides.includes(side)) throw Error(`Not a side of ${game}: ${side}`);
  return def;
}

// The public part of one fact, or null. Only kind, side and round are read; anything else is never looked at.
export function publicFact(fact) {
  if (!fact || typeof fact !== 'object' || Array.isArray(fact)) return null;
  if (fact.hidden === true || fact.private === true) return null;
  const { kind, side, round } = fact;
  if (typeof kind !== 'string' || typeof side !== 'string' || !Number.isInteger(round) || round < 0) return null;
  return { kind, side, round };
}

export function emptyTendencies(game, side) {
  const def = definition(game, side);
  const tendencies = {};
  for (const name of Object.keys(def.tendencies)) tendencies[name] = { yes: 0, no: 0 };
  return { schema: tendencySchema, game, side, games: 0, tendencies };
}

// A learned state as read back from a file, checked, or null.
export function checkTendencies(state, game, side) {
  let def;
  try { def = definition(game, side); } catch { return null; }
  if (!state || typeof state !== 'object' || state.schema !== tendencySchema || state.game !== game || state.side !== side) return null;
  if (!Number.isInteger(state.games) || state.games < 0 || !state.tendencies || typeof state.tendencies !== 'object') return null;
  const tendencies = {};
  for (const name of Object.keys(def.tendencies)) {
    const t = state.tendencies[name] ?? { yes: 0, no: 0 };
    if (!isCount(t.yes) || !isCount(t.no)) return null;
    tendencies[name] = { yes: t.yes, no: t.no };
  }
  return { schema: tendencySchema, game, side, games: state.games, tendencies };
}

// One game learned: the state after it. Pure; record = {game, side, facts}, side the learner's own.
export function learnGame(state, { game, side, facts = [] }, settings = tendencySettings) {
  const def = definition(game, side);
  const before = state ? checkTendencies(state, game, side) : emptyTendencies(game, side);
  if (!before) throw Error('Not a tendencies state for this game and side');
  const counts = {};
  const byKind = {};
  for (const [name, t] of Object.entries(def.tendencies)) {
    counts[name] = { yes: 0, no: 0 };
    byKind[t.yes] = [name, 'yes'];
    byKind[t.no] = [name, 'no'];
  }
  for (const raw of Array.isArray(facts) ? facts : []) {
    const fact = publicFact(raw);
    if (!fact || fact.side === side || !def.sides.includes(fact.side)) continue;
    const hit = byKind[fact.kind];
    if (hit) counts[hit[0]][hit[1]] += 1;
  }
  const tendencies = {};
  for (const [name, c] of Object.entries(counts)) {
    const total = c.yes + c.no;
    const scale = total > settings.perGame ? settings.perGame / total : 1;
    const was = before.tendencies[name];
    tendencies[name] = { yes: round4(was.yes * settings.decay + c.yes * scale), no: round4(was.no * settings.decay + c.no * scale) };
  }
  return { schema: tendencySchema, game, side, games: before.games + 1, tendencies };
}

export function leanOf(t) {
  const seen = (t?.yes ?? 0) + (t?.no ?? 0);
  return seen > 0 ? (t.yes - t.no) / seen : 0;
}

// What the table's opponent model takes: for this side only, each tendency's lean, what it has seen, its bound, and
// whether it is used yet. No play group name, no counts of anything but the tendencies.
export function tendencyDigest(state, settings = tendencySettings) {
  const def = definition(state.game, state.side);
  const tendencies = {};
  for (const [name, t] of Object.entries(def.tendencies)) {
    const c = state.tendencies[name] ?? { yes: 0, no: 0 };
    const seen = round4(c.yes + c.no);
    tendencies[name] = { lean: round4(leanOf(c)), seen, bound: Math.min(t.bound, settings.maxBound), use: seen >= settings.minSeen };
  }
  return { schema: tendencySchema, game: state.game, side: state.side, tendencies };
}

// The pure rule, the same as StrategyOpponent.move: estimate * (1 + lean * bound), lean held to -1..1 and bound to
// 0..maxBound, so an estimate moves by at most bound times its size.
export function moveEstimate(estimate, lean, bound, settings = tendencySettings) {
  if (typeof estimate !== 'number' || !Number.isFinite(estimate)) return estimate;
  const l = typeof lean === 'number' && !Number.isNaN(lean) ? Math.max(-1, Math.min(1, lean)) : 0;
  const b = typeof bound === 'number' && !Number.isNaN(bound) ? Math.max(0, Math.min(settings.maxBound, bound)) : 0;
  return estimate * (1 + l * b);
}

// An estimate moved by one tendency of a digest; unchanged for an unknown or drafted one.
export function adjustEstimate(digest, name, estimate, settings = tendencySettings) {
  const t = digest?.tendencies?.[name];
  if (!t || !t.use) return estimate;
  return moveEstimate(estimate, t.lean, t.bound, settings);
}
