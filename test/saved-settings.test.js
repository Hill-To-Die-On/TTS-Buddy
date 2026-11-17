import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { createStatus, readStatus, redact, statusPath } from '../src/buddy-status.js';
import { defaultFlammeRougeSettings } from '../src/flamme-rouge.js';
import { GameMemory } from '../src/game-memory.js';
import { builtInPack, packFor } from '../src/game-packs.js';
import { defaultHorrifiedSettings } from '../src/horrified.js';
import { flammeRougeSettingsFrom, horrifiedSettingsFrom, saveEditedSettings } from '../src/learnings.js';
import { listLocalModels, selectLocalPlayer } from '../src/local-models.js';
import { GB } from '../src/resources.js';
import { checkGameDefaults, gameStartOptions, horrifiedMonsters, seatColours } from '../src/saved-defaults.js';
import { checkPlayer, playerChoice, readSettings, saveSetting, writeSettings } from '../src/settings.js';

const folder = t => {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-saved-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
};

// Saved player choice ------------------------------------------------------------------------------------------

test('no saved player choice means Buddy chooses in its usual order', () => {
  assert.deepEqual(playerChoice({}), { order: null, model: null, assistantWhenShort: true });
  assert.deepEqual(playerChoice({ player: { primary: 'auto', fallbacks: ['rules'] } }).order, null);
});

test('a saved player choice becomes an order that ends at the rules-based player', () => {
  const model = { provider: 'LM Studio', name: 'qwen3-4b-instruct-2507' };
  assert.deepEqual(playerChoice({ player: { primary: 'model', model, fallbacks: ['assistant', 'rules', 'local'] } }),
    { order: ['model', 'assistant', 'rules'], model, assistantWhenShort: true });
  assert.deepEqual(playerChoice({ player: { primary: 'assistant', fallbacks: ['local'] } }).order, ['assistant', 'local']);
  assert.deepEqual(playerChoice({ player: { primary: 'rules', fallbacks: ['assistant'] } }).order, ['rules']);
  assert.equal(playerChoice({ assistantWhenShort: false }).assistantWhenShort, false);
});

test('a saved player choice that is not valid is ignored rather than stopping Buddy', () => {
  assert.equal(playerChoice({ player: { primary: 'model' } }).order, null, 'a model choice needs a model');
  assert.equal(playerChoice({ player: { primary: 'wizard' } }).order, null);
  assert.equal(playerChoice({ player: 'rules' }).order, null);
});

test('checkPlayer refuses what the page should never send', () => {
  assert.throws(() => checkPlayer({ primary: 'model', model: { provider: 'Ollama', name: '' } }), /model/i);
  assert.throws(() => checkPlayer({ primary: 'model', model: { provider: 'Elsewhere', name: 'x' } }), /provider/i);
  assert.throws(() => checkPlayer({ primary: 'local', fallbacks: ['assistant', 'assistant'] }), /once/i);
  assert.throws(() => checkPlayer({ primary: 'local', fallbacks: ['local'] }), /fallback/i);
  assert.throws(() => checkPlayer({ primary: 'local', fallbacks: ['model'] }), /fallback/i);
  assert.deepEqual(checkPlayer({ primary: 'rules', fallbacks: ['local'] }), { primary: 'rules', model: null, fallbacks: [] });
});

test('writeSettings keeps settings it does not change, and saveSetting still works', t => {
  const home = folder(t);
  saveSetting(home, 'mayUnloadModels', true);
  writeFileSync(join(home, 'settings.json'), JSON.stringify({ ...readSettings(home), somethingNewer: 3 }));
  writeSettings(home, { assistantWhenShort: false });
  assert.deepEqual(readSettings(home), { mayUnloadModels: true, somethingNewer: 3, assistantWhenShort: false });
});

// Per-game defaults ----------------------------------------------------------------------------------------------

test('checkGameDefaults keeps only the options a game has, and checks them with the start-up parsers', () => {
  assert.deepEqual(checkGameDefaults('horrified', { chat: 'quiet', taunts: false, seats: ' red=person, blue=buddy ', monsters: 'Dracula,creature', guided: true }),
    { chat: 'quiet', taunts: false, seats: 'Red=person,Blue=buddy', monsters: 'dracula,creature', guided: true });
  assert.deepEqual(checkGameDefaults('flamme-rouge', { chat: 'auto', taunts: true }), { taunts: true });
  assert.deepEqual(checkGameDefaults('imperial-assault', { heroes: 'blue=fenn', campaign: 'friday-group', seats: 'Blue=buddy' }),
    { heroes: 'Blue=fenn', campaign: 'friday-group', seats: 'Blue=buddy' });
  assert.throws(() => checkGameDefaults('flamme-rouge', { seats: 'Red=person' }), /Flamme Rouge/);
  assert.throws(() => checkGameDefaults('horrified', { monsters: 'godzilla' }), /godzilla/);
  assert.throws(() => checkGameDefaults('horrified', { seats: 'Mauve=person' }), /colour/);
  assert.throws(() => checkGameDefaults('imperial-assault', { campaign: 'Friday Group' }), /play group/);
  assert.throws(() => checkGameDefaults('horrified', { chat: 'loud' }), /chat/);
  assert.throws(() => checkGameDefaults('chess', {}), /game/);
});

test('saved game defaults apply only where no flag was given', () => {
  const settings = { games: { horrified: { chat: 'off', taunts: false, seats: 'Red=person,Blue=buddy', monsters: 'dracula,mummy', guided: true } } };
  const lines = [];
  const chatOptions = { mode: null, taunts: true };
  const base = { seats: { assign: {}, players: {} }, monsters: undefined, heroes: undefined, guided: false, campaignGroup: undefined };
  const out = gameStartOptions({ game: 'horrified', argv: ['--local'], settings, base, chatOptions, log: line => lines.push(line) });
  assert.deepEqual(out.seats.assign, { Red: 'person', Blue: 'buddy' });
  assert.deepEqual(out.monsters, ['dracula', 'mummy']);
  assert.equal(out.guided, true);
  assert.deepEqual(chatOptions, { mode: 'off', taunts: false });

  // Flags win.
  const flagged = { mode: 'on', taunts: true };
  const fromFlags = { ...base, seats: { assign: { Green: 'buddy' }, players: {} }, monsters: ['creature', 'wolfman'] };
  const won = gameStartOptions({
    game: 'horrified', argv: ['--chat', 'on', '--seats', 'Green=buddy', '--monsters', 'creature,wolfman'], settings, base: fromFlags, chatOptions: flagged,
  });
  assert.deepEqual(won.seats.assign, { Green: 'buddy' });
  assert.deepEqual(won.monsters, ['creature', 'wolfman']);
  assert.equal(flagged.mode, 'on');
  assert.equal(flagged.taunts, false, 'only --no-taunts can be given at start-up, so the saved taunts setting applies');

  // Another game gets its own defaults, not Horrified's.
  const other = { mode: null, taunts: true };
  const fr = gameStartOptions({ game: 'flamme-rouge', argv: [], settings, base, chatOptions: other });
  assert.deepEqual(fr.seats.assign, {});
  assert.equal(fr.monsters, undefined);
  assert.deepEqual(other, { mode: null, taunts: true });
  assert.deepEqual(lines, []);
});

test('a saved default that no longer parses is reported once and skipped', () => {
  const lines = [];
  const out = gameStartOptions({
    game: 'imperial-assault', argv: [], settings: { games: { 'imperial-assault': { heroes: 'Blue=nobody', campaign: 'weekend' } } },
    base: { seats: { assign: {}, players: {} } }, chatOptions: { mode: null, taunts: true }, log: line => lines.push(line),
  });
  assert.equal(out.heroes, undefined);
  assert.equal(out.campaignGroup, 'weekend');
  assert.equal(lines.length, 1);
  assert.match(lines[0], /saved heroes for Imperial Assault/);
});

test('the seat colours and Monsters are the ones start-up knows', () => {
  assert.ok(seatColours.includes('Black') && seatColours.includes('Yellow'));
  assert.deepEqual(horrifiedMonsters, ['dracula', 'mummy', 'frankenstein', 'creature', 'wolfman', 'invisibleman']);
});

// Buddy's status file -------------------------------------------------------------------------------------------

test('redact hides tokens in log lines', () => {
  assert.equal(redact('Ask it to open http://127.0.0.1:39997/?token=abcDEF_123-xyz now'), 'Ask it to open http://127.0.0.1:39997/?token=(hidden) now');
  assert.equal(redact('Authorization: Bearer s3cret.value'), 'Authorization: Bearer (hidden)');
});

test('the status file keeps the recent lines, redacted, and says when Buddy stopped', async t => {
  const home = folder(t);
  const file = statusPath(home);
  const status = createStatus({ file, delayMs: 0, maxLines: 3 });
  const seen = [];
  const log = status.wrap(line => seen.push(line));
  status.set({ state: 'looking' });
  for (const line of ['one', 'two', 'page: /?token=SECRETSECRET', 'four']) log(line);
  status.set({ state: 'attached', game: 'Horrified', seats: { Red: 'person' } });
  status.flush();
  assert.deepEqual(seen, ['one', 'two', 'page: /?token=SECRETSECRET', 'four'], 'the console still gets the whole line');
  const now = readStatus(file);
  assert.equal(now.running, true);
  assert.equal(now.game, 'Horrified');
  assert.deepEqual(now.lines, ['two', 'page: /?token=(hidden)', 'four']);
  assert.ok(!readFileSync(file, 'utf8').includes('SECRET'));
  status.close();
  assert.equal(readStatus(file).running, false);
  assert.equal(readStatus(file).state, 'stopped');
});

test('a status file left by a Buddy that is no longer running says so', t => {
  const home = folder(t);
  writeFileSync(statusPath(home), JSON.stringify({ schema: 1, pid: 999999, state: 'attached', game: 'Horrified', lines: [] }));
  assert.equal(readStatus(statusPath(home), { alive: () => false }).running, false);
  assert.deepEqual(readStatus(join(home, 'missing.json')), { running: false, state: 'never', lines: [] });
});

// Tuned settings edited by hand --------------------------------------------------------------------------------

test('settings edited on the settings page load as edited, and reset brings back the built-in ones', t => {
  const home = folder(t);
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  const edited = { ...defaultFlammeRougeSettings, runIn: { R: 20, S: 24 } };
  saveEditedSettings(memory, 'flamme-rouge', edited);
  const loaded = flammeRougeSettingsFrom(memory);
  assert.equal(loaded.source, 'edited');
  assert.deepEqual(loaded.settings.runIn, { R: 20, S: 24 });
  assert.match(loaded.line, /set by hand/);
  assert.equal(memory.part('settings').trust, 'drafted');
  assert.equal(memory.forgetPart('settings'), true);
  assert.equal(flammeRougeSettingsFrom(memory).source, 'built-in');
  assert.equal(memory.forgetPart('settings'), false);

  const horrified = GameMemory.open({ home, pack: packFor('horrified', 'Horrified') });
  saveEditedSettings(horrified, 'horrified', { ...defaultHorrifiedSettings, dangerPenalty: 6 });
  assert.equal(horrifiedSettingsFrom(horrified).source, 'edited');
  assert.equal(horrifiedSettingsFrom(horrified).settings.dangerPenalty, 6);
  assert.throws(() => saveEditedSettings(horrified, 'horrified', { ...defaultHorrifiedSettings, distanceDecay: 3 }), /settings/);
});

test('forgetPart never removes the history or a built-in part', t => {
  const home = folder(t);
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  memory.appendHistory({ game: 'flamme-rouge' });
  assert.throws(() => memory.forgetPart('history'), /history/);
  assert.throws(() => memory.forgetPart(memory.pack.parts[0].id), /built/);
});

// Local models ---------------------------------------------------------------------------------------------------

const ollama = 'http://127.0.0.1:11434';
const lmStudio = 'http://127.0.0.1:1234';
const unsloth = 'http://127.0.0.1:8888';
function mockServers(t, routes) {
  const requests = [];
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    requests.push(url);
    if (url === unsloth + '/v1/models') assert.fail('Unsloth /v1/models must never be requested');
    if (!routes[url]) throw new TypeError('fetch failed');
    return Response.json(await routes[url](options.body && JSON.parse(options.body), options));
  });
  return requests;
}

test('listLocalModels lists what each provider has, never asking Unsloth Studio for /v1/models', async t => {
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [{ name: 'qwen3:4b', size: 2.5 * GB, details: { family: 'qwen3' } }, { name: 'nomic-embed-text', size: 1, details: {} }] }),
    [ollama + '/api/ps']: () => ({ models: [{ name: 'qwen3:4b', size: 3 * GB }] }),
    [lmStudio + '/api/v1/models']: () => ({ models: [
      { key: 'qwen3.5-27b', type: 'llm', format: 'gguf', size_bytes: 13 * GB, loaded_instances: [] },
      { key: 'text-embedding', type: 'embedding', format: 'gguf', size_bytes: 1, loaded_instances: [] },
    ] }),
    [unsloth + '/api/inference/loaded-models']: () => ({ data: [{ id: 'unsloth/model-GGUF' }] }),
  });
  const { models, problems } = await listLocalModels();
  assert.deepEqual(models.map(({ provider, name, loaded }) => [provider, name, loaded]), [
    ['Ollama', 'qwen3:4b', true], ['LM Studio', 'qwen3.5-27b', false], ['Unsloth Studio', 'unsloth/model-GGUF', true],
  ]);
  assert.deepEqual(problems, []);
  assert.ok(requests.includes(unsloth + '/api/inference/loaded-models'));
});

test('listLocalModels says which providers did not answer', async t => {
  mockServers(t, {});
  const { models, problems } = await listLocalModels();
  assert.deepEqual(models, []);
  assert.equal(problems.length, 3);
});

test('selectLocalPlayer can be held to one saved model, or told to skip it', async t => {
  const tried = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [
      { name: 'qwen3:4b-instruct-2507-q4_K_M', size: 2.5 * GB, details: { family: 'qwen3' } },
      { name: 'llama3.2:3b', size: 2 * GB, details: { family: 'llama' } },
    ] }),
    [ollama + '/api/generate']: body => {
      tried.push(body.model);
      return { response: '{"choice":"A"}' };
    },
  });
  const roomy = { graphics: { name: 'Card', totalBytes: 24 * GB, usedBytes: 2 * GB, freeBytes: 22 * GB, utilization: 1 }, system: { totalBytes: 64 * GB, freeBytes: 40 * GB } };
  const only = await selectLocalPlayer({ hardware: roomy, only: { provider: 'Ollama', name: 'llama3.2:3b' }, sampleTurns: [], confirmDownload: assert.fail });
  assert.equal(only.label, 'Ollama llama3.2:3b');
  const skipped = await selectLocalPlayer({ hardware: roomy, skip: [{ provider: 'Ollama', name: 'qwen3:4b-instruct-2507-q4_K_M' }], sampleTurns: [], confirmDownload: assert.fail });
  assert.equal(skipped.label, 'Ollama llama3.2:3b');
  const missing = await selectLocalPlayer({ hardware: roomy, only: { provider: 'LM Studio', name: 'nothing' }, sampleTurns: [], confirmDownload: assert.fail, report: () => {} });
  assert.ok(!missing?.choose, 'a saved model that is not there is not swapped for another');
});
