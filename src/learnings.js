// What Buddy learns about a game and keeps in its memory (docs/game-memory.md): tuned settings for Flamme Rouge's
// rules-based play and Horrified's, and benchmark results that say which models have been tested on the game. Each is a learned
// part at trust level tested, with the evidence in its basis. Also the tendencies each side's seats learned about a play
// group (strategy S6), kept and cleared per play group.
import { join } from 'node:path';
import { checkFlammeRougeSettings, defaultFlammeRougeSettings, describeFlammeRougeSettings } from './flamme-rouge.js';
import { dayText } from './game-memory.js';
import { checkHorrifiedSettings, defaultHorrifiedSettings, describeHorrifiedSettings, monsterNames } from './horrified.js';
import { isPlayGroup } from './ia-campaign.js';
import { checkTendencies, emptyTendencies, learnGame, tendencyDigest, tendencyGames, tendencySettings } from './tendencies.js';

// Wilson score interval for a win rate.
export function wilson(wins, n, z = 1.96) {
  if (n === 0) return [0, 1];
  const p = wins / n;
  const centre = (p + z * z / (2 * n)) / (1 + z * z / n);
  const half = z * Math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n);
  return [Math.max(0, centre - half), Math.min(1, centre + half)];
}

const percent = share => `${Math.round(100 * share)}%`;
const isCount = value => Number.isInteger(value) && value >= 0;

// The settings Buddy's rules-based Flamme Rouge play uses, and one line saying which and where they came from.
export function flammeRougeSettingsFrom(memory) {
  const builtIn = describeFlammeRougeSettings(defaultFlammeRougeSettings);
  const part = memory?.part('settings');
  if (!part) {
    return { settings: defaultFlammeRougeSettings, source: 'built-in', line: `Buddy's rules-based play for Flamme Rouge uses its built-in settings: ${builtIn}.` };
  }
  const data = memory.read('settings');
  const settings = data?.schema === 1 && data.game === 'flamme-rouge' ? checkFlammeRougeSettings(data.settings) : null;
  if (settings && data.edited) return editedLoad(settings, part, 'Flamme Rouge', describeFlammeRougeSettings(settings));
  const tuning = data?.tuning;
  if (!settings || !isCount(tuning?.races) || !isCount(tuning.wins) || tuning.races === 0 || tuning.wins > tuning.races) {
    return {
      settings: defaultFlammeRougeSettings, source: 'unreadable',
      line: `Buddy could not use the tuned Flamme Rouge settings in its memory because they are not valid, so its rules-based play uses its built-in settings: ${builtIn}.`,
    };
  }
  return {
    settings, source: 'tuned', part,
    line: `Buddy's rules-based play for Flamme Rouge uses settings tuned on this PC on ${dayText(part.createdAt)}, which won ` +
      `${percent(tuning.wins / tuning.races)} of ${tuning.races} simulated races against the settings before: ${describeFlammeRougeSettings(settings)}.`,
  };
}

// Settings set by hand on the settings page (docs/settings-page.md) carry no tuning evidence, so they are kept at trust
// level drafted and say so at start-up. The tuner starts from them like any other settings.
function editedLoad(settings, part, title, described) {
  return {
    settings, source: 'edited', part,
    line: `Buddy's rules-based play for ${title} uses settings set by hand on this PC on ${dayText(part.createdAt)}: ${described}.`,
  };
}

const settingsChecks = { 'flamme-rouge': checkFlammeRougeSettings, horrified: checkHorrifiedSettings };

export function saveEditedSettings(memory, game, settings, { previous = null } = {}) {
  const checked = settingsChecks[game]?.(settings);
  if (!checked) throw Error('Not settings Buddy can keep');
  return memory.save({
    id: 'settings', kind: 'settings', title: 'Tuned settings', trust: 'drafted',
    basis: 'Set by hand on the settings page, with no tuning run behind them.',
    data: { schema: 1, game, settings: checked, edited: { previous } },
  });
}

// Keeps a set of settings that beat the ones before it. The tuner decides; this only records the evidence.
export function saveTunedSettings(memory, { settings, previous, races, wins, firstSeed, pairs, steps = [], checks = {} }) {
  const checked = checkFlammeRougeSettings(settings);
  if (!checked || !isCount(races) || !isCount(wins) || races === 0 || wins > races) throw Error('Not settings Buddy can keep');
  const [low, high] = wilson(wins, races);
  return memory.save({
    id: 'settings', kind: 'settings', title: 'Tuned settings', trust: 'tested',
    basis: `Won ${wins} of ${races} simulated races (${percent(wins / races)}, 95% interval ${Math.round(100 * low)} to ${Math.round(100 * high)}%) ` +
      `against the settings before, on seeds ${firstSeed} to ${firstSeed + pairs - 1} with the sides swapped.`,
    data: {
      schema: 1, game: 'flamme-rouge', settings: checked,
      tuning: { tool: 'test/bench/fr-tune.mjs', previous, races, wins, winRate: wins / races, interval95: [low, high], seeds: { first: firstSeed, pairs }, steps, checks },
    },
  });
}

// The settings Buddy's rules-based Horrified play uses, and one line saying which and where they came from.
// Horrified is cooperative, so a tuning run counts the games that one set of settings won and the other lost.
export function horrifiedSettingsFrom(memory) {
  const part = memory?.part('settings');
  if (!part) return { settings: defaultHorrifiedSettings, source: 'built-in', line: "Buddy's rules-based play for Horrified uses its built-in settings." };
  const data = memory.read('settings');
  const settings = data?.schema === 1 && data.game === 'horrified' ? checkHorrifiedSettings(data.settings) : null;
  if (settings && data.edited) return editedLoad(settings, part, 'Horrified', describeHorrifiedSettings(settings));
  const tuning = data?.tuning;
  if (!settings || !isCount(tuning?.onlyNew) || !isCount(tuning.onlyOld) || tuning.onlyNew + tuning.onlyOld === 0) {
    return {
      settings: defaultHorrifiedSettings, source: 'unreadable',
      line: 'Buddy could not use the tuned Horrified settings in its memory because they are not valid, so its rules-based play uses its built-in settings.',
    };
  }
  const apart = tuning.onlyNew + tuning.onlyOld;
  return {
    settings, source: 'tuned', part,
    line: `Buddy's rules-based play for Horrified uses settings tuned on this PC on ${dayText(part.createdAt)}, which won ` +
      `${percent(tuning.onlyNew / apart)} of the ${apart} games where they and the settings before differed: ${describeHorrifiedSettings(settings)}.`,
  };
}

const listText = items => items.length < 2 ? items.join('') : `${items.slice(0, -1).join(', ')} and ${items.at(-1)}`;
const capital = text => text.charAt(0).toUpperCase() + text.slice(1);

// Keeps a set of Horrified settings that beat the ones before it on the same games. The tuner decides; this
// only records the evidence: onlyNew and onlyOld are the games won by one set and lost by the other.
export function saveHorrifiedSettings(memory, { settings, previous, onlyNew, onlyOld, games, firstSeed, seeds, seats, monsters, bag, steps = [] }) {
  const checked = checkHorrifiedSettings(settings);
  const apart = onlyNew + onlyOld;
  if (!checked || !isCount(onlyNew) || !isCount(onlyOld) || apart === 0 || !isCount(games) || !Array.isArray(seats) || !seats.length
    || !Array.isArray(monsters) || !monsters.length) throw Error('Not settings Buddy can keep');
  const [low, high] = wilson(onlyNew, apart);
  const seatText = `${listText(seats.map(String))} Buddy seat${seats.length === 1 && seats[0] === 1 ? '' : 's'}`;
  return memory.save({
    id: 'settings', kind: 'settings', title: 'Tuned settings', trust: 'tested',
    basis: `Won ${onlyNew} of the ${apart} games where they and the settings before differed (${percent(onlyNew / apart)}, 95% interval ` +
      `${Math.round(100 * low)} to ${Math.round(100 * high)}%), over ${games} games of ${capital(listText(monsters.map(name => monsterNames[name] ?? name)))} ` +
      `with ${seatText} on seeds ${firstSeed} to ${firstSeed + seeds - 1}.`,
    data: {
      schema: 1, game: 'horrified', settings: checked,
      tuning: {
        tool: 'test/bench/hr-tune.mjs', previous, games, onlyNew, onlyOld, share: onlyNew / apart, interval95: [low, high],
        seeds: { first: firstSeed, count: seeds }, seats, monsters, bag, steps,
      },
    },
  });
}

// A model counts as tested on a game once it has won more than half of enough benchmark races with almost no
// invalid replies. A timeout counts as an invalid reply.
export const testedRule = Object.freeze({ minRaces: 20, maxInvalidShare: 0.02 });

function totals(runs) {
  const byModel = new Map();
  for (const run of runs) {
    const key = `${run.provider}\n${run.model}`;
    const total = byModel.get(key) ?? { provider: run.provider, model: run.model, races: 0, wins: 0, bad: 0, asked: 0 };
    total.races += run.races;
    total.wins += run.wins;
    total.bad += run.invalid + (run.timeouts ?? 0);
    total.asked += run.asked;
    byModel.set(key, total);
  }
  return [...byModel.values()].map(total => ({
    ...total,
    winRate: total.races ? total.wins / total.races : 0,
    tested: total.races >= testedRule.minRaces && total.wins * 2 > total.races && total.asked > 0 && total.bad <= testedRule.maxInvalidShare * total.asked,
  })).sort((a, b) => b.winRate - a.winRate || b.races - a.races);
}

function validRuns(data) {
  return Array.isArray(data?.runs) ? data.runs.filter(run => typeof run?.model === 'string' && typeof run.provider === 'string' &&
    [run.races, run.wins, run.invalid, run.asked].every(isCount) && run.wins <= run.races) : [];
}

const summary = list => list.map(total => `${total.model} (won ${percent(total.winRate)} of ${total.races} races)`).join(', ');

// Stores one benchmark run for a model. A run with the same model, opponent and seeds replaces the earlier one.
export function saveBenchmarkResult(memory, run) {
  const entry = {
    provider: run.provider, model: run.model, opponent: run.opponent, firstSeed: run.firstSeed, races: run.races, wins: run.wins,
    invalid: run.invalid, timeouts: run.timeouts ?? 0, asked: run.asked, measuredAt: run.measuredAt ?? memory.now().toISOString(),
  };
  if (typeof entry.model !== 'string' || !/^[\x21-\x7e]{1,120}$/.test(entry.model) || typeof entry.provider !== 'string' || !entry.provider ||
      ![entry.races, entry.wins, entry.invalid, entry.timeouts, entry.asked].every(isCount) || entry.races === 0 || entry.wins > entry.races) {
    throw Error('Not a benchmark result Buddy can keep');
  }
  const same = other => other.provider === entry.provider && other.model === entry.model && other.opponent === entry.opponent && other.firstSeed === entry.firstSeed;
  const runs = [...validRuns(memory.read('players')).filter(other => !same(other)), entry];
  const all = totals(runs);
  const tested = all.filter(total => total.tested);
  const notYet = all.filter(total => !total.tested);
  let basis = `Benchmarked against the rules-based Buddy. ${tested.length ? `Counted as tested: ${summary(tested)}.` : 'No model counts as tested yet.'}` +
    (notYet.length ? ` Not yet: ${summary(notYet)}.` : '');
  if (basis.length > 400) basis = basis.slice(0, 396).replace(/[ ,(]*[^ ,(]*$/, '') + '...';
  return memory.save({ id: 'players', kind: 'players', title: 'Tested players', trust: 'tested', basis, data: { schema: 1, game: memory.index.game, runs } });
}

// The names of the models that count as tested on this game, best first, for start-up's preference order.
export function testedModels(memory) {
  if (!memory?.part('players')) return [];
  return [...new Set(totals(validRuns(memory.read('players'))).filter(total => total.tested).map(total => total.model))];
}

// Whether a run counts as tested, and the one plain line the benchmark prints about it.
export function testedVerdict(memory, model) {
  const total = memory ? totals(validRuns(memory.read('players'))).find(entry => entry.model === model) : null;
  if (!total) return null;
  return total.tested
    ? `${model} counts as tested on ${memory.title}: it has won ${percent(total.winRate)} of ${total.races} benchmark races, so Buddy will try it early at start-up.`
    : `${model} does not count as tested on ${memory.title} yet: it needs to win more than half of at least ${testedRule.minRaces} races with no more than 2% invalid replies ` +
      `(so far ${percent(total.winRate)} of ${total.races} races, ${total.bad} invalid of ${total.asked}).`;
}

// Item numbers the Horrified table can't read off its tokens (docs/notes/horrified-agent.md). The table is told
// them, by a person at the table or in the Buddy window, and Buddy keeps them as a learned part so the next game
// starts knowing them. A number a person gave is tested; any other (a guess from the token's picture) is drafted,
// and the part is only as sure as its least sure number. A number remembered and told to the table again keeps
// where it first came from.
const fromAPerson = how => /^told by [A-Za-z]+ at the table$|by the person at the computer$/.test(how ?? '');
const fromMemory = how => /^remembered from an earlier game/.test(how ?? '');

export function rememberedItems(memory) {
  const data = memory?.read('items');
  if (data?.schema !== 1 || !data.items || typeof data.items !== 'object') return {};
  const out = {};
  for (const [name, entry] of Object.entries(data.items)) {
    if (typeof name === 'string' && Number.isInteger(entry?.strength) && entry.strength >= 1 && entry.strength <= 9 && typeof entry.colour === 'string') {
      out[name] = { strength: entry.strength, colour: entry.colour, how: String(entry.how ?? '') };
    }
  }
  return out;
}

export function saveLearnedItems(memory, learned) {
  const items = rememberedItems(memory);
  for (const [name, entry] of Object.entries(learned ?? {})) {
    if (!Number.isInteger(entry?.strength)) continue;
    const before = items[name];
    if (before && before.strength === entry.strength && (fromMemory(entry.how) || fromAPerson(before.how) && !fromAPerson(entry.how))) continue;
    items[name] = { strength: entry.strength, colour: entry.colour, how: entry.how };
  }
  const names = Object.keys(items).sort();
  if (!names.length) return null;
  const tested = names.every(name => fromAPerson(items[name].how));
  const listedItems = names.map(name => `${name} ${items[name].colour} ${items[name].strength}`).join(', ');
  let basis = `The numbers on ${names.length} Item ${names.length === 1 ? 'token' : 'tokens'}, as ${tested ? 'people at the table read them' : 'the table was told them, not all checked by a person'}: ${listedItems}.`;
  if (basis.length > 400) basis = basis.slice(0, 396).replace(/[ ,]*[^ ,]*$/, '') + '...';
  return memory.save({ id: 'items', kind: 'items', title: 'Item numbers', trust: tested ? 'tested' : 'drafted', basis, data: { schema: 1, game: memory.index.game, items } });
}

// Tendencies per play group (docs/strategy.md section 5, strategy S6): what each side's Buddy seats learned about how
// a play group plays, from public facts only (src/tendencies.js). One learned part per side, `tendencies-<side>`,
// holds every play group's state for that side. A seat's store is bound to one side's file and one play group: it has
// no call that names a side, so a Rebel seat can't open the Empire's tendencies, and the reverse. A person clears one
// group's learnings (both sides) with forgetGroupLearnings; resetting the game's learnings clears them all.
const tendencyPartOf = side => `tendencies-${side}`;
const tendencyBasis = side => `How each play group plays, as Buddy's ${side} seats saw it, counted from public moves only. ` +
  `A tendency is used once it has ${tendencySettings.minSeen} observations, and moves an estimate by at most ${Math.round(100 * tendencySettings.bound)}%.`;

function tendencyFile(memory, side) {
  const data = memory.read(tendencyPartOf(side));
  if (data?.schema !== 1 || data.game !== memory.index.game || data.side !== side || !data.groups || typeof data.groups !== 'object' || Array.isArray(data.groups)) return null;
  return data;
}

function saveTendencyFile(memory, side, groups) {
  const id = tendencyPartOf(side);
  if (!Object.keys(groups).length) return memory.forgetPart(id);
  return memory.save({ id, kind: 'tendencies', title: `Tendencies seen by the ${side} side`, trust: 'drafted', basis: tendencyBasis(side),
    data: { schema: 1, game: memory.index.game, side, groups } });
}

export function tendencyStore(memory, { group, side }) {
  const game = memory?.index?.game;
  const def = tendencyGames[game];
  if (!def) throw Error('Buddy keeps no tendencies for this game');
  if (!def.sides.includes(side)) throw Error(`Not a side of this game: ${side}`);
  if (!isPlayGroup(group)) throw Error('Not a play group name Buddy can keep learnings for');
  const part = tendencyPartOf(side);
  const load = () => checkTendencies(tendencyFile(memory, side)?.groups?.[group], game, side) ?? emptyTendencies(game, side);
  const save = state => {
    const groups = { ...(tendencyFile(memory, side)?.groups ?? {}) };
    groups[group] = state;
    saveTendencyFile(memory, side, groups);
    return state;
  };
  return Object.freeze({
    game, side, group, part, file: join(memory.folder, `${part}.json`),
    load,
    // What the table's opponent model for this side takes (StrategyOpponent.tendencies).
    digest: () => tendencyDigest(load()),
    // One game's public facts learned and kept: {facts}. A record naming another side is refused.
    learn: record => {
      if (record?.side !== undefined && record.side !== side) throw Error('A seat learns only into its own side\'s tendencies');
      return save(learnGame(load(), { game, side, facts: record?.facts ?? [] }));
    },
    clear: () => {
      const groups = { ...(tendencyFile(memory, side)?.groups ?? {}) };
      if (!(group in groups)) return false;
      delete groups[group];
      saveTendencyFile(memory, side, groups);
      return true;
    },
  });
}

// Clears one play group's learnings, every side's. Returns the sides that had any.
export function forgetGroupLearnings(memory, group) {
  const def = tendencyGames[memory?.index?.game];
  if (!def) return [];
  return def.sides.filter(side => tendencyStore(memory, { group, side }).clear());
}

// Every play group's learnings, for the settings page and the memory command: [{group, side, games, tendencies}].
export function groupLearnings(memory) {
  const def = tendencyGames[memory?.index?.game];
  if (!def) return [];
  const out = [];
  for (const side of def.sides) {
    for (const group of Object.keys(tendencyFile(memory, side)?.groups ?? {})) {
      if (!isPlayGroup(group)) continue;
      const state = tendencyStore(memory, { group, side }).load();
      out.push({ group, side, games: state.games, tendencies: tendencyDigest(state).tendencies });
    }
  }
  return out.sort((a, b) => a.group.localeCompare(b.group) || a.side.localeCompare(b.side));
}
