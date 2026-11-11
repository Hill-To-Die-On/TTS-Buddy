// The Flamme Rouge settings tuner's logic (docs/game-memory.md, first step 4), kept apart from the engine so it can
// be tested with made-up results. fr-tune.mjs runs it against the real rules engine.
//
// From the current settings, every candidate one step away races the current settings over a fixed set of seeds,
// each seed twice with the sides swapped. The best candidate that passes the keep rule becomes current, and the
// climb repeats until none passes. The result is then raced against the settings it started from on a second,
// separate set of seeds, and is written to the game's memory only if it passes the same rule there too.
import { checkFlammeRougeSettings, describeFlammeRougeSettings } from '../../src/flamme-rouge.js';
import { flammeRougeSettingsFrom, saveTunedSettings, wilson } from '../../src/learnings.js';

// Wins more often than it loses, and the lower end of its 95% interval is above an even split.
export function keepCandidate({ wins, races }) {
  return races > 0 && wins * 2 > races && wilson(wins, races)[0] > 0.5;
}

const runInSteps = [-16, -8, -4, 4, 8, 16];
const runInMax = 80;
// The hold-back thresholds that make a difference. Rouleur cards are 3 to 7 and Sprinteur cards 2, 3, 4, 5 and 9
// (exhaustion cards are 2s), so for the Sprinteur 6 to 9 all hold back only the 9 (7 stands for them), and one
// above the biggest card holds back nothing.
const holdLevels = { R: [3, 4, 5, 6, 7, 8], S: [3, 4, 5, 7, 10] };

function levelNeighbours(levels, value) {
  let at = levels.indexOf(value);
  if (at < 0) at = levels.reduce((best, level, i) => Math.abs(level - value) < Math.abs(levels[best] - value) ? i : best, 0);
  return [levels[at - 1], levels[at + 1], levels.at(-1)].filter(level => level !== undefined && level !== value);
}

// Every valid setting one step from the current ones, each with a short note of what changed.
export function neighbours(settings) {
  const out = [];
  const seen = new Set([JSON.stringify(settings)]);
  const add = (change, next) => {
    const checked = checkFlammeRougeSettings(next);
    const key = JSON.stringify(checked);
    if (!checked || seen.has(key)) return;
    seen.add(key);
    out.push({ settings: checked, change });
  };
  for (const kind of ['R', 'S']) {
    const now = settings.runIn[kind];
    for (const value of [...runInSteps.map(step => Math.min(runInMax, Math.max(0, now + step))), runInMax]) {
      add(`runIn.${kind} ${now} to ${value}`, { ...settings, runIn: { ...settings.runIn, [kind]: value } });
    }
  }
  for (const kind of ['R', 'S']) {
    const now = settings.holdFrom[kind];
    for (const value of levelNeighbours(holdLevels[kind], now)) {
      add(`holdFrom.${kind} ${now} to ${value}`, { ...settings, holdFrom: { ...settings.holdFrom, [kind]: value } });
    }
  }
  for (const name of ['placeFirst', 'drawFirst']) {
    const flipped = settings[name] === 'R' ? 'S' : 'R';
    add(`${name} ${settings[name]} to ${flipped}`, { ...settings, [name]: flipped });
  }
  return out;
}

const spec = settings => ({ kind: 'settings', settings });
const pct = share => (100 * share).toFixed(1) + '%';
export const resultText = ({ wins, races }) => {
  const [low, high] = wilson(wins, races);
  return `${wins} of ${races} (${pct(wins / races)}, 95% interval ${pct(low)} to ${pct(high)})`;
};

// evaluate(subject, opponent, { firstSeed, pairs }) races the subject against the opponent and returns its wins.
export async function tune({ start, evaluate, pairs, firstSeed, maxPasses = 8, log = () => {} }) {
  let current = start;
  const steps = [];
  for (let pass = 1; pass <= maxPasses; pass++) {
    // Every candidate races the same seeds, so they can all run at once.
    const candidates = neighbours(current);
    const results = await Promise.all(candidates.map(candidate => evaluate(spec(candidate.settings), spec(current), { firstSeed, pairs })));
    const tried = candidates.map((candidate, i) => ({ ...candidate, wins: results[i].wins, races: results[i].races }));
    for (const entry of tried) log(`  pass ${pass}: ${entry.change.padEnd(22)} won ${resultText(entry)}${keepCandidate(entry) ? ', passes' : ''}`);
    const passing = tried.filter(keepCandidate).sort((a, b) => b.wins / b.races - a.wins / a.races);
    if (!passing.length) break;
    const best = passing[0];
    steps.push({ change: best.change, wins: best.wins, races: best.races, settings: best.settings });
    log(`Pass ${pass} keeps ${best.change}: won ${resultText(best)} against the settings before it.`);
    current = best.settings;
  }
  return { settings: current, steps };
}

// The whole run: start from the settings Buddy uses now (tuned ones from memory, or the built-in ones), climb,
// confirm on separate seeds, and keep the result in memory only if it passes there too.
export async function runTuning({ memory, evaluate, pairs, firstSeed, confirmFirstSeed, maxPasses, dryRun = false, log = () => {} }) {
  const { settings: start, source } = flammeRougeSettingsFrom(memory);
  log(`Starting from the ${source === 'tuned' ? 'tuned settings in memory' : 'built-in settings'}: ${describeFlammeRougeSettings(start)}.`);
  log(`Tuning on seeds ${firstSeed} to ${firstSeed + pairs - 1}, each raced twice with the sides swapped (${pairs * 2} races a candidate).`);
  const climbed = await tune({ start, evaluate, pairs, firstSeed, maxPasses, log });
  if (!climbed.steps.length) {
    log('No candidate beat the current settings, so nothing was kept.');
    return { kept: false, start, settings: start, steps: [] };
  }
  const result = await evaluate(spec(climbed.settings), spec(start), { firstSeed: confirmFirstSeed, pairs });
  const confirmation = { ...result, firstSeed: confirmFirstSeed, pairs };
  log(`Confirmation on seeds ${confirmFirstSeed} to ${confirmFirstSeed + pairs - 1}: won ${resultText(result)} against the settings it started from.`);
  if (!keepCandidate(result)) {
    log('The new settings did not beat the settings before on the confirmation seeds, so nothing was kept.');
    return { kept: false, start, settings: climbed.settings, steps: climbed.steps, confirmation };
  }
  if (dryRun) {
    log(`Would keep: ${describeFlammeRougeSettings(climbed.settings)} (dry run, nothing written).`);
    return { kept: false, dryRun: true, start, settings: climbed.settings, steps: climbed.steps, confirmation };
  }
  const part = saveTunedSettings(memory, {
    settings: climbed.settings, previous: start, races: result.races, wins: result.wins, firstSeed: confirmFirstSeed, pairs,
    steps: climbed.steps.map(({ change, wins, races }) => ({ change, wins, races })),
  });
  log(`Kept: ${describeFlammeRougeSettings(climbed.settings)}. Written to ${memory.folder} as ${part.file}.`);
  return { kept: true, start, settings: climbed.settings, steps: climbed.steps, confirmation, part };
}
