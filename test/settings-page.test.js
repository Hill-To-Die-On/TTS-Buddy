import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { request } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { saveCampaign } from '../src/ia-campaign.js';
import { GameMemory } from '../src/game-memory.js';
import { builtInPack, packFor } from '../src/game-packs.js';
import { flammeRougeSettingsFrom, horrifiedSettingsFrom } from '../src/learnings.js';
import { GB } from '../src/resources.js';
import { readSettings, saveSetting } from '../src/settings.js';
import { JobRunner, jobArgs, maxWorkers } from '../src/ui-jobs.js';
import { SettingsPage } from '../src/ui-server.js';

const folder = t => {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-ui-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
};

// A fake child process for a job: lines go out on stdout, kill() ends it as a cancelled process would.
function fakeSpawn() {
  const spawned = [];
  const spawn = (command, args, options) => {
    const child = new EventEmitter();
    child.stdout = new PassThrough();
    child.stderr = new PassThrough();
    child.killed = false;
    child.kill = () => {
      child.killed = true;
      setImmediate(() => child.emit('close', null, 'SIGTERM'));
      return true;
    };
    child.finish = (code = 0) => child.emit('close', code, null);
    spawned.push({ command, args, options, child });
    return child;
  };
  return { spawn, spawned };
}

const fakeHardware = async () => ({
  graphics: { name: 'Test card', totalBytes: 24 * GB, usedBytes: 4 * GB, freeBytes: 20 * GB, utilization: 7 },
  system: { totalBytes: 64 * GB, freeBytes: 40 * GB }, processor: { busy: 0.2 },
});
const fakeModels = async () => ({
  models: [{ provider: 'Ollama', name: 'qwen3:4b', size: 2.5 * GB, loaded: true }, { provider: 'LM Studio', name: 'qwen3.5-27b', size: 13 * GB, loaded: false }],
  problems: ['Unsloth Studio did not answer.'],
});

async function openPage(t, options = {}) {
  const home = options.home ?? folder(t);
  const fake = fakeSpawn();
  const page = await SettingsPage.open({
    port: 0, home, env: {}, measure: fakeHardware, listModels: fakeModels, statusFile: join(home, 'status.json'),
    jobs: new JobRunner({ home, spawn: fake.spawn, tmp: home }), ...options,
  });
  t.after(() => page.close());
  return { page, home, fake };
}

// A raw request, so the test can send any Host and Origin.
function call(page, { method = 'GET', path = '/', token = page.token, host = `127.0.0.1:${page.port}`, origin, body, type = 'application/json', bearer = true } = {}) {
  return new Promise((resolve, reject) => {
    const headers = { host };
    if (origin) headers.origin = origin;
    if (token && bearer && path.startsWith('/api/')) headers.authorization = `Bearer ${token}`;
    if (body !== undefined) headers['content-type'] = type;
    const req = request({ host: '127.0.0.1', port: page.port, method, path, headers }, res => {
      const chunks = [];
      res.on('data', chunk => chunks.push(chunk));
      res.on('end', () => {
        const text = Buffer.concat(chunks).toString('utf8');
        let json;
        try { json = JSON.parse(text); } catch {}
        resolve({ status: res.statusCode, headers: res.headers, text, json });
      });
    });
    req.on('error', reject);
    if (body !== undefined) req.write(typeof body === 'string' ? body : JSON.stringify(body));
    req.end();
  });
}

async function until(predicate, what, timeoutMs = 4000) {
  const end = Date.now() + timeoutMs;
  while (!await predicate()) {
    if (Date.now() > end) throw Error('Timed out waiting for ' + what);
    await sleep(5);
  }
}

// Where it listens and who may ask -------------------------------------------------------------------------------

test('the settings page listens on 127.0.0.1 only, with a long random token in its address', async t => {
  const { page } = await openPage(t);
  assert.equal(page.server.address().address, '127.0.0.1');
  assert.match(page.token, /^[A-Za-z0-9_-]{40,}$/);
  assert.equal(page.pageUrl, `http://127.0.0.1:${page.port}/?token=${page.token}`);
  const { page: other } = await openPage(t);
  assert.notEqual(other.token, page.token);
});

test('the page and the API refuse a missing or wrong token', async t => {
  const { page } = await openPage(t);
  assert.equal((await call(page, { path: '/' , token: null })).status, 403);
  assert.equal((await call(page, { path: '/?token=wrong' })).status, 403);
  const ok = await call(page, { path: `/?token=${page.token}` });
  assert.equal(ok.status, 200);
  assert.match(ok.headers['content-type'], /text\/html/);
  assert.match(ok.headers['content-security-policy'], /default-src 'none'/);
  assert.match(ok.text, /<html lang="en-GB">/);
  assert.equal((await call(page, { path: '/api/settings', token: null })).status, 403);
  assert.equal((await call(page, { path: '/api/settings', token: 'x'.repeat(43) })).status, 403);
  assert.equal((await call(page, { path: '/api/settings' })).status, 200);
});

test('the page refuses other hosts and other origins', async t => {
  const { page } = await openPage(t);
  assert.equal((await call(page, { path: '/api/settings', host: 'evil.example' })).status, 421);
  assert.equal((await call(page, { path: '/api/settings', host: `evil.example:${page.port}` })).status, 421);
  assert.equal((await call(page, { path: '/api/settings', host: `localhost:${page.port}` })).status, 200);
  assert.equal((await call(page, { path: '/api/settings', origin: 'http://evil.example' })).status, 403);
  assert.equal((await call(page, { path: '/api/settings', origin: 'null' })).status, 403);
  assert.equal((await call(page, { path: '/api/settings', origin: `http://127.0.0.1:${page.port}` })).status, 200);
});

test('a change must be sent as JSON, so a plain web form cannot make one', async t => {
  const { page, home } = await openPage(t);
  const form = await call(page, { method: 'POST', path: '/api/settings', body: 'mayUnloadModels=true', type: 'application/x-www-form-urlencoded' });
  assert.equal(form.status, 415);
  assert.deepEqual(readSettings(home), {});
});

test('the script and style the page loads are served with no token and no secrets', async t => {
  const { page } = await openPage(t);
  const script = await call(page, { path: '/ui.js', token: null });
  assert.equal(script.status, 200);
  assert.match(script.headers['content-type'], /javascript/);
  assert.ok(!script.text.includes(page.token));
  const style = await call(page, { path: '/ui.css', token: null });
  assert.equal(style.status, 200);
  assert.match(style.text, /prefers-color-scheme: dark/);
  assert.equal((await call(page, { path: '/../package.json', token: null })).status, 404);
});

// Models and the player ------------------------------------------------------------------------------------------

test('settings are read and written through settings.json, keeping what the page does not show', async t => {
  const { page, home } = await openPage(t);
  saveSetting(home, 'somethingElse', 'kept');
  const first = await call(page, { path: '/api/settings' });
  assert.deepEqual(first.json.settings.player, { primary: 'auto', model: null, fallbacks: [] });
  assert.equal(first.json.settings.mayUnloadModels, false);
  assert.equal(first.json.settings.assistantWhenShort, true);

  const saved = await call(page, {
    method: 'POST', path: '/api/settings',
    body: { mayUnloadModels: true, assistantWhenShort: false, player: { primary: 'model', model: { provider: 'LM Studio', name: 'qwen3.5-27b' }, fallbacks: ['assistant', 'rules'] } },
  });
  assert.equal(saved.status, 200, saved.text);
  assert.deepEqual(readSettings(home), {
    somethingElse: 'kept', mayUnloadModels: true, assistantWhenShort: false,
    player: { primary: 'model', model: { provider: 'LM Studio', name: 'qwen3.5-27b' }, fallbacks: ['assistant', 'rules'] },
  });

  const bad = await call(page, { method: 'POST', path: '/api/settings', body: { player: { primary: 'model' } } });
  assert.equal(bad.status, 400);
  assert.match(bad.json.error, /model/i);
  assert.equal((await call(page, { method: 'POST', path: '/api/settings', body: { mayUnloadModels: 'yes' } })).status, 400);
  assert.equal(readSettings(home).mayUnloadModels, true, 'a refused change changes nothing');
});

test('the models view shows graphics memory, the processor and what each provider has', async t => {
  const { page } = await openPage(t);
  const { json } = await call(page, { path: '/api/models' });
  assert.equal(json.hardware.graphics.freeBytes, 20 * GB);
  assert.equal(json.hardware.processor.busy, 0.2);
  assert.match(json.line, /24 GB graphics card, 20 GB free/);
  assert.deepEqual(json.models.map(m => m.name), ['qwen3:4b', 'qwen3.5-27b']);
  assert.deepEqual(json.problems, ['Unsloth Studio did not answer.']);
});

test('no API answer ever carries the token or an API key from the environment', async t => {
  const { page } = await openPage(t, { env: { TTS_BUDDY_LM_STUDIO_API_KEY: 'lm-secret-key', TTS_BUDDY_UNSLOTH_API_KEY: 'unsloth-secret-key' } });
  for (const path of ['/api/settings', '/api/models', '/api/games', '/api/status', '/api/jobs']) {
    const { text, status } = await call(page, { path });
    assert.equal(status, 200, path);
    for (const secret of [page.token, 'lm-secret-key', 'unsloth-secret-key']) assert.ok(!text.includes(secret), `${path} showed a secret`);
  }
});

// Games ----------------------------------------------------------------------------------------------------------

test('games list their saved defaults, tuned settings and memory', async t => {
  const { page } = await openPage(t);
  const { json } = await call(page, { path: '/api/games' });
  assert.deepEqual(json.games.map(game => game.id), ['signal-run', 'flamme-rouge', 'horrified', 'imperial-assault']);
  const fr = json.games.find(game => game.id === 'flamme-rouge');
  assert.deepEqual(fr.options, ['chat', 'taunts']);
  assert.equal(fr.tuned.source, 'built-in');
  assert.deepEqual(fr.tuned.settings.runIn, { R: 14, S: 18 });
  assert.ok(fr.tuned.fields.length > 0);
  const ia = json.games.find(game => game.id === 'imperial-assault');
  assert.deepEqual(ia.campaigns, []);
  assert.equal(ia.tuned, null);
});

test('game defaults are saved, checked with the start-up parsers', async t => {
  const { page, home } = await openPage(t);
  const ok = await call(page, { method: 'POST', path: '/api/games/horrified/defaults', body: { seats: 'Red=person,Blue=buddy', monsters: 'dracula,creature', guided: true, chat: 'quiet', taunts: false } });
  assert.equal(ok.status, 200, ok.text);
  assert.deepEqual(readSettings(home).games.horrified, { seats: 'Red=person,Blue=buddy', monsters: 'dracula,creature', guided: true, chat: 'quiet', taunts: false });
  const bad = await call(page, { method: 'POST', path: '/api/games/horrified/defaults', body: { monsters: 'godzilla' } });
  assert.equal(bad.status, 400);
  assert.equal((await call(page, { method: 'POST', path: '/api/games/chess/defaults', body: {} })).status, 404);
});

test('tuned settings can be edited within bounds and reset to the defaults', async t => {
  const { page, home } = await openPage(t);
  const settings = { runIn: { R: 22, S: 30 }, holdFrom: { R: 6, S: 9 }, placeFirst: 'S', drawFirst: 'R' };
  const ok = await call(page, { method: 'POST', path: '/api/games/flamme-rouge/tuned', body: { settings } });
  assert.equal(ok.status, 200, ok.text);
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  assert.equal(flammeRougeSettingsFrom(memory).source, 'edited');
  assert.deepEqual(flammeRougeSettingsFrom(memory).settings.runIn, { R: 22, S: 30 });

  const tooFar = await call(page, { method: 'POST', path: '/api/games/flamme-rouge/tuned', body: { settings: { ...settings, runIn: { R: 150, S: 30 } } } });
  assert.equal(tooFar.status, 400);
  assert.match(tooFar.json.error, /0 to 80/);

  const horrified = await call(page, { method: 'POST', path: '/api/games/horrified/tuned', body: { settings: { dangerPenalty: 5000 } } });
  assert.equal(horrified.status, 400);

  const reset = await call(page, { method: 'POST', path: '/api/games/flamme-rouge/tuned/reset', body: {} });
  assert.equal(reset.status, 200);
  assert.equal(flammeRougeSettingsFrom(GameMemory.open({ home, pack: builtInPack('flamme-rouge') })).source, 'built-in');
});

test('resetting learnings and forgetting a game need the game named again as confirmation', async t => {
  const { page, home } = await openPage(t);
  await call(page, { method: 'POST', path: '/api/games/flamme-rouge/tuned', body: { settings: { runIn: { R: 22, S: 30 }, holdFrom: { R: 6, S: 9 }, placeFirst: 'S', drawFirst: 'R' } } });
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  memory.appendHistory({ game: 'flamme-rouge', moves: 1 });

  const unconfirmed = await call(page, { method: 'POST', path: '/api/games/flamme-rouge/reset-learnings', body: {} });
  assert.equal(unconfirmed.status, 400);
  assert.ok(memory.read('settings'), 'nothing was removed without the confirmation');
  const wrong = await call(page, { method: 'POST', path: '/api/games/flamme-rouge/reset-learnings', body: { confirm: 'horrified' } });
  assert.equal(wrong.status, 400);

  const reset = await call(page, { method: 'POST', path: '/api/games/flamme-rouge/reset-learnings', body: { confirm: 'flamme-rouge' } });
  assert.equal(reset.status, 200, reset.text);
  assert.deepEqual(reset.json.removed, ['Tuned settings']);
  const after = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  assert.equal(after.part('settings'), null);
  assert.equal(after.historyCount(), 1, 'the history stays');

  assert.equal((await call(page, { method: 'POST', path: '/api/games/flamme-rouge/forget', body: { confirm: 'flamme' } })).status, 400);
  const forgot = await call(page, { method: 'POST', path: '/api/games/flamme-rouge/forget', body: { confirm: 'flamme-rouge' } });
  assert.equal(forgot.status, 200);
  assert.equal(existsSync(join(home, 'games', 'flamme-rouge')), false);
});

test('Imperial Assault play groups can be listed, opened without secrets, and forgotten with confirmation', async t => {
  const { page, home } = await openPage(t);
  saveCampaign({ home, group: 'friday-group', record: {
    schema: 1, campaign: 'core', stage: 3, step: 'mission', rng: 12345, credits: 400, influence: 1,
    heroes: [{ id: 'fenn', xp: 2, items: ['a280'], classCards: [], rewards: [] }],
    imperial: { class: 'militaryMight', xp: 3, classCards: ['x'], agendaDeck: ['secret-deck'], agendaHand: ['secret-hand'], agendaInPlay: [], villains: [], rewards: [] },
    sideDeck: ['secret-side'], itemDecks: { 1: ['secret-item'] }, played: [{ mission: 'aftermath', winner: 'rebel' }],
  } });
  const games = await call(page, { path: '/api/games' });
  const ia = games.json.games.find(game => game.id === 'imperial-assault');
  assert.deepEqual(ia.campaigns.map(c => [c.group, c.stage]), [['friday-group', 3]]);

  const opened = await call(page, { path: '/api/campaigns/friday-group' });
  assert.equal(opened.status, 200);
  assert.equal(opened.json.campaign.credits, 400);
  assert.deepEqual(opened.json.campaign.played, [{ mission: 'aftermath', winner: 'rebel' }]);
  for (const secret of ['secret-deck', 'secret-hand', 'secret-side', 'secret-item', '12345']) assert.ok(!opened.text.includes(secret), secret);

  assert.equal((await call(page, { path: '/api/campaigns/Not%20A%20Group' })).status, 404);
  assert.equal((await call(page, { method: 'POST', path: '/api/campaigns/friday-group/forget', body: {} })).status, 400);
  const forgot = await call(page, { method: 'POST', path: '/api/campaigns/friday-group/forget', body: { confirm: 'friday-group' } });
  assert.equal(forgot.status, 200);
  assert.equal((await call(page, { path: '/api/campaigns/friday-group' })).status, 404);
});

// Status ---------------------------------------------------------------------------------------------------------

test('status reads what a running Buddy writes, and says when none is running', async t => {
  const { page, home } = await openPage(t);
  let status = await call(page, { path: '/api/status' });
  assert.equal(status.json.running, false);
  writeFileSync(join(home, 'status.json'), JSON.stringify({ schema: 1, pid: process.pid, state: 'attached', game: 'Horrified', seats: { Red: 'person', Blue: 'buddy' }, lines: ['Buddy joined Horrified.'] }));
  status = await call(page, { path: '/api/status' });
  assert.equal(status.json.running, true);
  assert.equal(status.json.game, 'Horrified');
  assert.deepEqual(status.json.lines, ['Buddy joined Horrified.']);
});

// Training jobs --------------------------------------------------------------------------------------------------

test('job commands run the existing tools with at most 4 workers, as dry runs that write only to a results file', () => {
  const tune = jobArgs({ game: 'flamme-rouge', kind: 'tune', options: { pairs: 100, workers: 16 }, home: 'H', out: 'O.json' });
  assert.equal(tune.script, 'test/bench/fr-tune.mjs');
  assert.deepEqual(tune.args, ['--run', '--pairs', '100', '--workers', String(maxWorkers), '--memory-home', 'H', '--out', 'O.json', '--dry-run']);
  assert.equal(maxWorkers, 4);
  const hr = jobArgs({ game: 'horrified', kind: 'tune', options: { games: 50, heroes: '2', monsters: 'dracula,mummy' }, home: 'H', out: 'O' });
  assert.deepEqual(hr.args, ['--run', '--games', '50', '--heroes', '2', '--monster-set', 'dracula,mummy', '--workers', '4', '--memory-home', 'H', '--out', 'O', '--dry-run']);
  const bench = jobArgs({ game: 'flamme-rouge', kind: 'bench', options: { subject: 'model', provider: 'ollama', model: 'qwen3:4b', pairs: 10 }, home: 'H', out: 'O' });
  assert.deepEqual(bench.args, ['--run', '--subject', 'model', '--opponent', 'rules', '--pairs', '10', '--provider', 'ollama', '--model', 'qwen3:4b', '--out', 'O', '--no-memory']);
  assert.deepEqual(jobArgs({ game: 'imperial-assault', kind: 'campaign', options: { campaigns: 2, workers: 2 }, home: 'H', out: 'O' }).args,
    ['--run', '--campaigns', '2', '--workers', '2', '--out', 'O']);
  assert.throws(() => jobArgs({ game: 'flamme-rouge', kind: 'tune', options: { pairs: 'lots' }, home: 'H', out: 'O' }), /pairs/);
  assert.throws(() => jobArgs({ game: 'flamme-rouge', kind: 'bench', options: { subject: 'model', provider: 'ollama', model: '--evil' }, home: 'H', out: 'O' }), /model/);
  assert.throws(() => jobArgs({ game: 'signal-run', kind: 'tune', options: {}, home: 'H', out: 'O' }), /training/);
});

test('one job runs at a time, shows its output, and can be cancelled', async t => {
  const { page, fake } = await openPage(t);
  const started = await call(page, { method: 'POST', path: '/api/jobs', body: { game: 'horrified', kind: 'bench', options: { games: 20, workers: 8 } } });
  assert.equal(started.status, 200, started.text);
  assert.equal(fake.spawned.length, 1);
  const { command, args, options } = fake.spawned[0];
  assert.equal(command, process.execPath);
  assert.equal(args[0].replaceAll('\\', '/').endsWith('test/bench/hr-bench.mjs'), true);
  assert.ok(args.includes('--workers') && args[args.indexOf('--workers') + 1] === '4');
  assert.equal(options.shell, undefined, 'no shell, so nothing in the options is interpreted');

  const again = await call(page, { method: 'POST', path: '/api/jobs', body: { game: 'flamme-rouge', kind: 'tune', options: {} } });
  assert.equal(again.status, 409);

  fake.spawned[0].child.stdout.write('Horrified benchmark: 20 games a cell\n  25 games played\n');
  await until(async () => (await call(page, { path: '/api/jobs' })).json.current.lines.length === 2, 'the job output');
  const running = (await call(page, { path: '/api/jobs' })).json.current;
  assert.equal(running.state, 'running');
  assert.deepEqual(running.lines, ['Horrified benchmark: 20 games a cell', '  25 games played']);

  assert.equal((await call(page, { method: 'POST', path: '/api/jobs/cancel', body: {} })).status, 200);
  assert.equal(fake.spawned[0].child.killed, true);
  await until(async () => (await call(page, { path: '/api/jobs' })).json.current.state === 'cancelled', 'the cancel');
  const next = await call(page, { method: 'POST', path: '/api/jobs', body: { game: 'imperial-assault', kind: 'bench', options: { games: 5 } } });
  assert.equal(next.status, 200, 'a new job can start once the last one ended');
});

test('a finished tuning dry run offers to save its settings into game memory, once', async t => {
  const { page, home, fake } = await openPage(t);
  await call(page, { method: 'POST', path: '/api/jobs', body: { game: 'flamme-rouge', kind: 'tune', options: { pairs: 20 } } });
  const { args, child } = fake.spawned[0];
  const out = args[args.indexOf('--out') + 1];
  const tuned = { runIn: { R: 22, S: 18 }, holdFrom: { R: 7, S: 7 }, placeFirst: 'R', drawFirst: 'R' };
  writeFileSync(out, JSON.stringify({
    tool: 'test/bench/fr-tune.mjs', kept: false, start: { runIn: { R: 14, S: 18 }, holdFrom: { R: 7, S: 7 }, placeFirst: 'R', drawFirst: 'R' }, settings: tuned,
    steps: [{ change: 'runIn.R 14 to 22', wins: 25, races: 40, settings: tuned }], confirmation: { races: 40, wins: 29, firstSeed: 5001, pairs: 20 },
    checks: {}, lines: ['Would keep: run-in from 22 squares out (dry run, nothing written).'],
  }));
  child.stdout.write('Would keep: run-in from 22 squares out (dry run, nothing written).\n');
  child.finish(0);
  await until(async () => (await call(page, { path: '/api/jobs' })).json.current.state === 'finished', 'the finish');
  const done = (await call(page, { path: '/api/jobs' })).json.current;
  assert.equal(done.saveable, 'settings');

  const saved = await call(page, { method: 'POST', path: '/api/jobs/save', body: {} });
  assert.equal(saved.status, 200, saved.text);
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  const loaded = flammeRougeSettingsFrom(memory);
  assert.equal(loaded.source, 'tuned');
  assert.deepEqual(loaded.settings.runIn, { R: 22, S: 18 });
  assert.equal((await call(page, { method: 'POST', path: '/api/jobs/save', body: {} })).status, 409, 'saved once only');
});

test('a Horrified tuning dry run saves with the seats and Monsters it was run with', async t => {
  const { page, home, fake } = await openPage(t);
  await call(page, { method: 'POST', path: '/api/jobs', body: { game: 'horrified', kind: 'tune', options: { games: 30, heroes: '2,3', monsters: 'dracula,creature' } } });
  const { args, child } = fake.spawned[0];
  const out = args[args.indexOf('--out') + 1];
  writeFileSync(out, JSON.stringify({
    tool: 'test/bench/hr-tune.mjs', kept: false, start: { dangerPenalty: 4 }, settings: { dangerPenalty: 6 }, steps: [{ change: 'dangerPenalty 4 to 6' }],
    confirmation: { onlyA: 20, onlyB: 5, winsA: 40, winsB: 25, games: 60, firstSeed: 5001 }, lines: ['Would keep: danger 6 (built in 4) (dry run, nothing written).'],
  }));
  child.stdout.write('Would keep: danger 6 (built in 4) (dry run, nothing written).\n');
  child.finish(0);
  await until(async () => (await call(page, { path: '/api/jobs' })).json.current.state === 'finished', 'the finish');
  const saved = await call(page, { method: 'POST', path: '/api/jobs/save', body: {} });
  assert.equal(saved.status, 200, saved.text);
  const loaded = horrifiedSettingsFrom(GameMemory.open({ home, pack: packFor('horrified', 'Horrified') }));
  assert.equal(loaded.source, 'tuned');
  assert.equal(loaded.settings.dangerPenalty, 6);
});

test('a tuning run that found nothing better offers nothing to save', async t => {
  const { page, fake } = await openPage(t);
  await call(page, { method: 'POST', path: '/api/jobs', body: { game: 'flamme-rouge', kind: 'tune', options: {} } });
  const { child } = fake.spawned[0];
  child.stdout.write('No candidate beat the current settings, so nothing was kept.\n');
  child.finish(0);
  await until(async () => (await call(page, { path: '/api/jobs' })).json.current.state === 'finished', 'the finish');
  assert.equal((await call(page, { path: '/api/jobs' })).json.current.saveable, null);
  assert.equal((await call(page, { method: 'POST', path: '/api/jobs/save', body: {} })).status, 409);
});

test('closing the page stops a running job', async t => {
  const home = folder(t);
  const fake = fakeSpawn();
  const page = await SettingsPage.open({ port: 0, home, env: {}, measure: fakeHardware, listModels: fakeModels, jobs: new JobRunner({ home, spawn: fake.spawn, tmp: home }) });
  await call(page, { method: 'POST', path: '/api/jobs', body: { game: 'imperial-assault', kind: 'bench', options: {} } });
  await page.close();
  assert.equal(fake.spawned[0].child.killed, true);
});
