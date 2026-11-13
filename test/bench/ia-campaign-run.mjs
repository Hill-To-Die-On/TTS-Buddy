// Imperial Assault: whole Core campaigns played offline, Aftermath through to a finale, entirely in the rules logic
// (tts/imperial-assault/player/campaign.lua): every mission played by IAMatch with Buddy's Imperial player against
// scripted heroes and a Rebel Buddy, its real result put into the campaign record, and the stage between missions run
// through the players' legal choices. The record is checked after every step. Development tool, not part of npm test:
// without --run it does nothing.
//
//   node test/bench/ia-campaign-run.mjs --run
//   node test/bench/ia-campaign-run.mjs --run --campaigns 12 --heroes 3,2 --workers 4
//
// Options: --campaigns N for each party size (12), --heroes 3,2 (party sizes), --first-seed N (1), --workers N (4),
// --step-limit N (choices a mission may take before it counts as stalled, 4000), --settings name=value,... for the
// Imperial player, --out PATH (raw results; default in the temp folder). Each seed picks the heroes from the six and the
// Imperial class; the last hero is the Rebel Buddy's. --rebel-story enters every story result as a Rebel win (the
// missions are still played): for reaching every mission, not for win rates.
import { writeFileSync } from 'node:fs';
import { constants, setPriority, tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

function option(argv, name, fallback) {
  const i = argv.indexOf('--' + name);
  return i >= 0 && i + 1 < argv.length ? argv[i + 1] : fallback;
}
const HEROES = ['fenn', 'gaarkhan', 'diala', 'gideon', 'jyn', 'mak'];
const CLASSES = ['militaryMight', 'technologicalSuperiority', 'subversiveTactics'];

// The party and the Imperial class of a campaign seed: a fixed draw.
export function campaignFor(seed, size) {
  let x = (seed * 7919 + size * 104729 + 13) % 2147483647;
  const next = n => { for (let i = 0; i < 3; i++) x = (x * 48271) % 2147483647; return Math.floor((x / 2147483647) * n); };
  const pool = [...HEROES];
  const heroes = [];
  while (heroes.length < size) heroes.push(pool.splice(next(pool.length), 1)[0]);
  return { seed, heroes, buddy: heroes[heroes.length - 1], imperialClass: CLASSES[next(CLASSES.length)] };
}

async function main(argv) {
  const { wilson } = await import('../../src/learnings.js');
  const { pool } = await import('./ia-bench.mjs');
  const say = text => process.stdout.write(text + '\n');
  const campaigns = Number(option(argv, 'campaigns', '12'));
  const firstSeed = Number(option(argv, 'first-seed', '1'));
  const sizes = option(argv, 'heroes', '3,2').split(',').map(Number);
  const workers = Math.min(Number(option(argv, 'workers', '4')), 6);
  const stepLimit = Number(option(argv, 'step-limit', '4000'));
  const settings = Object.fromEntries((option(argv, 'settings', '') || '').split(',').filter(Boolean).map(p => { const [k, v] = p.split('='); return [k, Number(v)]; }));
  const out = option(argv, 'out', join(tmpdir(), `ia-campaign-run-${Date.now()}.json`));
  try { setPriority(constants.priority.PRIORITY_BELOW_NORMAL); } catch {}
  if (argv.includes('--rebel-story')) say('Coverage run: story results are entered as Rebel wins, so the win rates here mean nothing.');
  say(`Imperial Assault campaigns: ${campaigns} a party size (${sizes.join(' and ')} heroes), seeds ${firstSeed} to ${firstSeed + campaigns - 1}, ${workers} workers.`);
  const started = Date.now();
  const runner = pool(workers);
  const results = [];
  let done = 0;
  try {
    const jobs = [];
    for (const size of sizes) {
      for (let seed = firstSeed; seed < firstSeed + campaigns; seed++) {
        const c = { ...campaignFor(seed, size), settings, stepLimit, rebelStory: argv.includes('--rebel-story') };
        jobs.push(runner.campaign(c).catch(error => ({ ...c, error: error.message })).then(r => {
          r.size = size; results.push(r); done++;
          say(`  campaign ${done}: ${size} heroes, seed ${seed}: ${r.error ? 'FAILED ' + r.error.slice(0, 120) : (r.winner + ' won, ' + r.played.length + ' missions, ' + r.failures.length + ' failures, ' + Math.round(r.seconds / 60) + ' min')}`);
        }));
      }
    }
    await Promise.all(jobs);
  } finally {
    runner.close();
  }
  const pct = x => (100 * x).toFixed(1) + '%';
  say('');
  const reached = {};
  for (const size of sizes) {
    const rs = results.filter(r => r.size === size);
    const finished = rs.filter(r => !r.error && r.winner);
    const imperial = finished.filter(r => r.winner === 'imperial').length;
    const [lo, hi] = wilson(imperial, finished.length);
    const missionWins = {};
    for (const r of finished) for (const p of r.played) {
      reached[p.mission] = (reached[p.mission] ?? 0) + 1;
      const m = missionWins[p.mission] ??= { imperial: 0, played: 0 };
      m.played++; if (p.winner === 'imperial') m.imperial++;
    }
    say(`${size} heroes: ${finished.length} of ${rs.length} campaigns finished; the Empire won ${imperial} (${pct(imperial / Math.max(1, finished.length))}, 95%: ${pct(lo)} to ${pct(hi)}), the Rebels ${finished.length - imperial}.`);
    const missions = finished.reduce((t, r) => t + r.played.length, 0);
    const imperialMissions = Object.values(missionWins).reduce((t, m) => t + m.imperial, 0);
    say(`  missions played: ${missions}, the Empire won ${imperialMissions} (${pct(imperialMissions / Math.max(1, missions))}); stalled: ${finished.reduce((t, r) => t + r.stalled, 0)}.`);
    // the workarounds, counted apart so they can be weighed: each is in Project Memory's contradictions page
    const sum = k => finished.reduce((t, r) => t + (r[k] ?? 0), 0);
    say(`  workarounds: a defeated figure's activation ended by the match (Quick Draw and the like) ${sum('deadActive')} times in ${sum('deadActiveMissions')} missions; ` +
      `forced missions left to the campaign structure ${sum('droppedForced')}; scored missions entered as Rebel results ${sum('scored')}.`);
    const errors = finished.reduce((t, r) => t + r.failures.filter(f => f.what === 'play' || f.what === 'set up').length, 0);
    const clean = [];
    for (const r of finished) for (const res of r.results ?? []) if (!res.stalled) clean.push(res);
    const cleanImperial = clean.filter(x => x.winner === 'imperial').length;
    const [cl, ch] = wilson(cleanImperial, clean.length);
    say(`  missions that ended by the mission's own rules (no stall, no error): ${clean.length}, the Empire won ${cleanImperial} (${pct(cleanImperial / Math.max(1, clean.length))}, 95%: ${pct(cl)} to ${pct(ch)}); play errors: ${errors}.`);
    say(`  by mission (Empire wins of played): ${Object.entries(missionWins).sort().map(([k, m]) => `${k} ${m.imperial}/${m.played}`).join(', ')}`);
    for (const r of rs) {
      if (r.error) say(`  seed ${r.seed} failed: ${r.error}`);
      for (const f of r.failures ?? []) if (f.what !== 'stalled') say(`  seed ${r.seed}, step ${f.step}, ${f.mission ?? f.at}: ${f.what}: ${f.why.slice(0, 160)}`);
    }
  }
  say(`missions reached: ${Object.keys(reached).length}: ${Object.keys(reached).sort().join(', ')}`);
  const minutes = (Date.now() - started) / 60000;
  say(`${results.length} campaigns in ${minutes.toFixed(1)} minutes.`);
  writeFileSync(out, JSON.stringify({ tool: 'test/bench/ia-campaign-run.mjs', argv, minutes, results }, null, 1));
  say('Raw results: ' + out);
  return results.some(r => r.error) ? 1 : 0;
}

if (process.argv.includes('--run') && import.meta.url === pathToFileURL(process.argv[1] ?? '').href) process.exitCode = await main(process.argv.slice(2));
