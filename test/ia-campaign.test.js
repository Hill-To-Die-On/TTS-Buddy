import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { campaignFolder, campaignGame, forgetCampaign, isPlayGroup, listCampaigns, loadCampaign, saveCampaign } from '../src/ia-campaign.js';
import { memoryHome } from '../src/game-memory.js';

// The Imperial Assault campaign record in game memory, one file per play group (docs/imperial-assault.md).
function tempHome(t) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-ia-campaign-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}
const at = iso => () => new Date(iso);
const record = (extra = {}) => ({ schema: 1, campaign: 'core', stage: 1, step: 'mission', heroes: [{ id: 'fenn', xp: 0 }], credits: 0, ...extra });

test('campaigns live in Imperial Assault\'s game folder, one file per play group, moved by TTS_BUDDY_HOME', t => {
  const home = tempHome(t);
  assert.equal(campaignGame, 'imperial-assault');
  assert.equal(campaignFolder(home), join(home, 'games', 'imperial-assault', 'campaigns'));
  const old = process.env.TTS_BUDDY_HOME;
  process.env.TTS_BUDDY_HOME = home;
  t.after(() => { if (old === undefined) delete process.env.TTS_BUDDY_HOME; else process.env.TTS_BUDDY_HOME = old; });
  const { file } = saveCampaign({ group: 'thursday-group', record: record(), now: at('2026-11-12T20:00:00.000Z') });
  assert.equal(file, join(memoryHome(), 'games', 'imperial-assault', 'campaigns', 'thursday-group.json'));
  assert.ok(existsSync(file));
  for (const bad of ['', '..', 'a/b', 'A', 'x'.repeat(41), 'a\\b', 'con.json']) assert.equal(isPlayGroup(bad), false, bad);
  assert.equal(isPlayGroup('joel-and-sam'), true);
});

test('a saved campaign loads back exactly, and each play group keeps its own', t => {
  const home = tempHome(t);
  const a = record({ credits: 300, played: [{ mission: 'aftermath', winner: 'rebel', facts: {} }] });
  const b = record({ stage: 4, step: 'rebelUpgrade' });
  saveCampaign({ home, group: 'one', record: a, now: at('2026-11-12T20:00:00.000Z') });
  saveCampaign({ home, group: 'two', record: b, now: at('2026-11-12T21:00:00.000Z') });
  assert.deepEqual(loadCampaign({ home, group: 'one' }), a);
  assert.deepEqual(loadCampaign({ home, group: 'two' }), b);
  const saved = JSON.parse(readFileSync(join(campaignFolder(home), 'one.json'), 'utf8'));
  assert.equal(saved.game, 'imperial-assault'); assert.equal(saved.group, 'one'); assert.equal(saved.savedAt, '2026-11-12T20:00:00.000Z');
  assert.deepEqual(listCampaigns({ home }), [
    { group: 'one', campaign: 'core', stage: 1, step: 'mission', winner: null, savedAt: '2026-11-12T20:00:00.000Z' },
    { group: 'two', campaign: 'core', stage: 4, step: 'rebelUpgrade', winner: null, savedAt: '2026-11-12T21:00:00.000Z' },
  ]);
  // saving again replaces the file whole, leaving no temporary files behind
  saveCampaign({ home, group: 'one', record: record({ stage: 2 }), now: at('2026-11-12T22:00:00.000Z') });
  assert.equal(loadCampaign({ home, group: 'one' }).stage, 2);
  assert.deepEqual(readdirSync(campaignFolder(home)).sort(), ['one.json', 'two.json']);
  assert.equal(forgetCampaign({ home, group: 'two' }), true);
  assert.equal(forgetCampaign({ home, group: 'two' }), false);
  assert.equal(loadCampaign({ home, group: 'two' }), null, 'a group with no campaign has none, quietly');
});

test('only a campaign record is saved', t => {
  const home = tempHome(t);
  for (const bad of [null, [], 'x', { schema: 1 }, { schema: 'one', campaign: 'core', stage: 1 }, record({ stage: 0 })]) {
    assert.throws(() => saveCampaign({ home, group: 'g', record: bad }), /campaign record/);
  }
  assert.throws(() => saveCampaign({ home, group: '../g', record: record() }), /play group/);
});

test('a file that cannot be read, or that a newer Buddy wrote, is moved aside and reported, never overwritten', t => {
  const home = tempHome(t);
  const folder = campaignFolder(home);
  saveCampaign({ home, group: 'g', record: record() });
  writeFileSync(join(folder, 'g.json'), '{ not json');
  const lines = [];
  assert.equal(loadCampaign({ home, group: 'g', report: line => lines.push(line), now: at('2026-11-12T20:00:00.000Z') }), null);
  assert.ok(existsSync(join(folder, 'g.corrupt-2026-11-12T20-00-00-000Z.json')));
  assert.match(lines[0], /could not read .*campaign.* for the play group g.*moved it to g\.corrupt-.*Nothing was deleted/);
  writeFileSync(join(folder, 'h.json'), JSON.stringify({ schema: 2, game: 'imperial-assault', group: 'h', record: record({ schema: 2 }) }));
  lines.length = 0;
  assert.equal(loadCampaign({ home, group: 'h', report: line => lines.push(line), now: at('2026-11-12T20:00:00.000Z') }), null);
  assert.ok(existsSync(join(folder, 'h.newer-2026-11-12T20-00-00-000Z.json')));
  assert.match(lines[0], /newer version of Buddy/);
  assert.deepEqual(listCampaigns({ home }), [], 'moved-aside files are not campaigns');
});

test('a record the Lua campaign layer made saves and loads as JSON', t => {
  const home = tempHome(t);
  const script = join(home, 'make-record.lua');
  writeFileSync(script, [
    "dofile('tts/imperial-assault/missions/campaign.lua')",
    "dofile('tts/imperial-assault/missions/core-campaign.lua')",
    "dofile('tts/imperial-assault/campaign/record.lua')",
    "dofile('tts/imperial-assault/campaign/upgrades.lua')",
    "dofile('test/ia-campaign-fixture.lua')",
    "local C, K = IACampaign, IACampaigns.core",
    "local r = assert(C.start(K, CARDS, {heroes={'fenn','gaarkhan','diala'}, imperialClass='militaryMight', green=GREEN, agendaSets=SETS, seed=3}))",
    "assert(C.choose(K, CARDS, r, 'mission:aftermath'))",
    "assert(C.applyResult(K, CARDS, r, {mission='aftermath', winner='imperial', facts={roundsPlayed=6}, crates=1}))",
    "print(C.toJSON(r))",
  ].join('\n'));
  const run = spawnSync(process.execPath, ['node_modules/fengari-node-cli/src/lua-cli.js', script], { encoding: 'utf8' });
  assert.equal(run.status, 0, run.stderr);
  const made = JSON.parse(run.stdout);
  assert.equal(made.story, 'under-siege'); assert.equal(made.step, 'rebelUpgrade'); assert.equal(made.played[0].facts.roundsPlayed, 6);
  saveCampaign({ home, group: 'g', record: made });
  assert.deepEqual(loadCampaign({ home, group: 'g' }), made);
});
