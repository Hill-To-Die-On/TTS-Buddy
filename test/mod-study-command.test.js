import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { Readable } from 'node:stream';
import test from 'node:test';
import { readConnection } from '../src/brain.js';
import { readTableInteraction } from '../src/mod-study/memory.js';
import { runStudyCommand } from '../src/mod-study/command.js';
import { billionsOf, budgetFor, chooseLocalStudyModel } from '../src/mod-study/route.js';

// start-buddy.cmd --study <Workshop ID>, --study-show and --study-forget (docs/mod-study.md). Every test uses a
// temporary memory home, a fixture save and a brain port on a free port; nothing outside this PC is contacted.
function setUp(t) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-study-command-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const mods = join(dir, 'Mods');
  mkdirSync(join(mods, 'Workshop'), { recursive: true });
  const save = {
    SaveName: 'Fixture Mod', LuaScript: "function onChat(m, p) end\nfunction Spawn(card, playerColor) if playerColor == 'White' then return end end",
    ObjectStates: [{ GUID: '78932d', Name: 'Custom_Tile', Nickname: 'Menu', LuaScript: "function onload() self.createButton({label = 'Done', click_function = 'Done', width = 500, height = 50}) end\nfunction Done() self.destruct() end" }],
  };
  writeFileSync(join(mods, 'Workshop', '42.json'), JSON.stringify(save));
  const lines = [];
  const errors = [];
  const base = {
    home: join(dir, 'home'), folders: [mods], brainFile: join(dir, 'brain.json'), brainPort: 0, log: line => lines.push(line), error: line => errors.push(line),
    listModels: async () => [], ttsRunning: async () => false, waitMs: 200, now: () => new Date('2026-11-17T12:00:00Z'),
  };
  return { dir, mods, lines, errors, base };
}
const typed = text => Readable.from([text]);
const answers = {
  features: JSON.stringify({ features: [{ name: 'Done', control: 'Done on the Menu', colour: 'any', does: 'Destroys the Menu.', decision: 'wrap', traps: ['Cannot be undone.'] }] }),
  flow: JSON.stringify({ playFlow: [{ step: 1, who: 'Black', control: 'Done', modDoes: 'Destroys the Menu.', oddities: [] }], checklist: [{ n: 1, afterStep: 1, tableHas: 'No Menu.' }] }),
};

// A desktop assistant that answers every study question it is given, through the brain port's API.
function fakeAssistant(brainFile, { stop }) {
  return (async () => {
    let connection = null;
    while (!stop.done && !(connection = readConnection(brainFile))) await new Promise(resolve => setTimeout(resolve, 20));
    while (!stop.done) {
      const headers = { authorization: 'Bearer ' + connection.token };
      let asked;
      try {
        asked = await (await fetch(connection.url + '/api/question?wait=500', { headers })).json();
      } catch {
        return;
      }
      if (!asked.waiting || asked.kind !== 'study') continue;
      const text = asked.prompt.includes('"playFlow"') ? answers.flow : answers.features;
      await fetch(connection.url + '/api/study', { method: 'POST', headers: { ...headers, 'content-type': 'application/json' }, body: JSON.stringify({ id: asked.id, text }) });
    }
  })();
}

test('--study with --scan-only keeps the scan in the game memory and says what is missing', async t => {
  const { base, lines, errors } = setUp(t);
  const code = await runStudyCommand({ ...base, argv: ['--local', '--study', '42', '--scan-only'] });
  assert.equal(code, 0, errors.join('\n'));
  const entry = readTableInteraction({ home: base.home, workshopId: '42' });
  assert.equal(entry.game, 'workshop-42');
  assert.equal(entry.trust, 'drafted');
  assert.equal(entry.study, null);
  assert.match(lines.join('\n'), /Fixture Mod/);
  assert.match(lines.join('\n'), /2 scripts/);
  assert.match(lines.join('\n'), /--scan-only/);
});

test('--study asks a connected desktop assistant and keeps its checked study', async t => {
  const { base, lines, errors } = setUp(t);
  const stop = { done: false };
  const assistant = fakeAssistant(base.brainFile, { stop });
  t.after(async () => { stop.done = true; await assistant; });
  const code = await runStudyCommand({ ...base, waitMs: 5000, argv: ['--study', '42'] });
  assert.equal(code, 0, errors.join('\n'));
  const entry = readTableInteraction({ home: base.home, workshopId: '42' });
  assert.equal(entry.study.model.kind, 'assistant');
  assert.equal(entry.study.features[0].name, 'Done');
  assert.equal(entry.study.playFlow.length, 1);
  assert.match(lines.join('\n'), /desktop assistant/);
  assert.match(lines.join('\n'), /drafted/);
  assert.equal(readConnection(base.brainFile), null, 'the brain port closes when the study ends');
});

test('with no assistant and no strong local model, the scan is kept and Buddy says why there is no study', async t => {
  const { base, lines } = setUp(t);
  const code = await runStudyCommand({ ...base, listModels: async () => [{ provider: 'Ollama', name: 'qwen3:4b', size: 2.5e9, context: 32768 }], argv: ['--study', '42'] });
  assert.equal(code, 0);
  const entry = readTableInteraction({ home: base.home, workshopId: '42' });
  assert.equal(entry.study, null);
  assert.match(entry.missing, /desktop assistant/);
  assert.match(entry.missing, /too small/);
  assert.match(lines.join('\n'), /no model-written study/i);
});

test('a strong local model that is already loaded writes the study when no assistant answers and TTS is closed', async t => {
  const { base, errors } = setUp(t);
  const calls = [];
  const fetchImpl = async (url, options) => {
    calls.push(url);
    const body = JSON.parse(options.body);
    const prompt = body.messages[0].content;
    return { ok: true, json: async () => ({ choices: [{ message: { content: prompt.includes('"playFlow"') ? answers.flow : answers.features } }] }) };
  };
  const model = { provider: 'LM Studio', name: 'qwen3.5-27b', size: 17e9, context: 32768 };
  const code = await runStudyCommand({ ...base, fetchImpl, listModels: async () => [model], argv: ['--study', '42', '--study-with', 'local'] });
  assert.equal(code, 0, errors.join('\n'));
  assert.ok(calls.every(url => url.startsWith('http://127.0.0.1:1234/')));
  const entry = readTableInteraction({ home: base.home, workshopId: '42' });
  assert.equal(entry.study.model.kind, 'local');
  assert.match(entry.study.model.label, /qwen3\.5-27b/);

  // With Tabletop Simulator running, the local model is left alone.
  const second = setUp(t);
  await runStudyCommand({ ...second.base, fetchImpl, ttsRunning: async () => true, listModels: async () => [model], argv: ['--study', '42', '--study-with', 'local'] });
  assert.match(readTableInteraction({ home: second.base.home, workshopId: '42' }).missing, /Tabletop Simulator is running/);
});

test('the study will not take over the brain port of a Buddy that is already running', async t => {
  const { base, lines } = setUp(t);
  writeFileSync(base.brainFile, JSON.stringify({ version: 1, url: 'http://127.0.0.1:39997', port: 39997, token: 'x', pid: process.pid }));
  await runStudyCommand({ ...base, argv: ['--study', '42', '--study-with', 'assistant'] });
  assert.match(readTableInteraction({ home: base.home, workshopId: '42' }).missing, /already running/);
  assert.match(lines.join('\n'), /already running/);
});

test('--study-show prints what Buddy knows, and --study-forget asks for a typed yes', async t => {
  const { base, lines } = setUp(t);
  assert.equal(await runStudyCommand({ ...base, argv: ['--study-show', '42'] }), 0);
  assert.match(lines.join('\n'), /nothing about the table/i);
  await runStudyCommand({ ...base, argv: ['--study', '42', '--scan-only'] });
  lines.length = 0;
  await runStudyCommand({ ...base, argv: ['--study-show', '42'] });
  assert.match(lines.join('\n'), /Workshop 42/);
  assert.match(lines.join('\n'), /--study-forget 42/);

  await runStudyCommand({ ...base, stdin: typed('no\n'), argv: ['--study-forget', '42'] });
  assert.ok(readTableInteraction({ home: base.home, workshopId: '42' }), 'anything but yes changes nothing');
  await runStudyCommand({ ...base, stdin: typed('yes\n'), argv: ['--study-forget', '42'] });
  assert.equal(readTableInteraction({ home: base.home, workshopId: '42' }), null);
});

test('a bad Workshop ID or a save that is not cached is a plain error', async t => {
  const { base, errors } = setUp(t);
  assert.equal(await runStudyCommand({ ...base, argv: ['--study'] }), 1);
  assert.match(errors.join('\n'), /Workshop ID/);
  assert.equal(await runStudyCommand({ ...base, argv: ['--study', '../x'] }), 1);
  assert.equal(await runStudyCommand({ ...base, argv: ['--study', '43'] }), 1);
  assert.match(errors.at(-1), /cached save/);
  assert.match(errors.at(-1), /--study-file/);
});

test('a path to a save can be given instead of finding it', async t => {
  const { base, mods } = setUp(t);
  const code = await runStudyCommand({ ...base, folders: [], argv: ['--study', '42', '--study-file', join(mods, 'Workshop', '42.json'), '--scan-only'] });
  assert.equal(code, 0);
  assert.ok(readTableInteraction({ home: base.home, workshopId: '42' }));
});

test('local models are judged by their size in billions and their context', () => {
  assert.equal(billionsOf('qwen3.5-27b'), 27);
  assert.equal(billionsOf('qwen3-coder-30b-a3b-instruct'), 30);
  assert.equal(billionsOf('openai/gpt-oss-20b'), 20);
  assert.equal(billionsOf('qwen3:4b-instruct-2507-q4_K_M'), 4);
  assert.equal(billionsOf('llama'), null);
  assert.ok(budgetFor(32768) > 60_000 - 1);
  assert.equal(chooseLocalStudyModel([{ provider: 'Ollama', name: 'qwen3:4b', size: 2e9, context: 32768 }]).model, null);
  assert.match(chooseLocalStudyModel([{ provider: 'LM Studio', name: 'qwen3.5-27b', size: 17e9, context: 4096 }]).reason, /context/);
  assert.equal(chooseLocalStudyModel([
    { provider: 'LM Studio', name: 'gpt-oss-20b', size: 12e9, context: 32768 }, { provider: 'LM Studio', name: 'qwen3.5-27b', size: 17e9, context: 32768 },
  ]).model.name, 'qwen3.5-27b');
});
