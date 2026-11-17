import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough, Writable } from 'node:stream';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { runBuddy } from '../src/app.js';
import { readStatus } from '../src/buddy-status.js';
import { Bridge } from '../src/bridge.js';
import { FakeFlammeRouge, tableHandler } from './fake-flamme-rouge.js';
import { mockTts } from './mock-tts.js';

async function until(predicate, what, timeoutMs = 8000) {
  const end = Date.now() + timeoutMs;
  while (!predicate()) {
    if (Date.now() > end) throw Error('Timed out waiting for ' + what);
    await sleep(5);
  }
}

// Buddy on a fake Flamme Rouge table, with settings.json written first (as the settings page writes it).
async function launch(t, { settings, argv = ['--local'], ...options } = {}) {
  const tts = await mockTts(t, tableHandler(new FakeFlammeRouge()));
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 300 });
  tts.callbackPort = () => bridge.server.address().port;
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-saved-app-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  if (settings) writeFileSync(join(dir, 'settings.json'), JSON.stringify(settings));
  const stdin = new PassThrough();
  t.after(() => stdin.write('stop\n'));
  const lines = [];
  const selectCalls = [];
  const run = runBuddy({
    argv, env: {}, stdin, stdout: new Writable({ write: (_chunk, _encoding, done) => done() }),
    log: line => lines.push(String(line)), error: line => lines.push(String(line)), bridge,
    loadSource: async () => 'TTSBuddy = TTSBuddy or {}', pollMs: 5, recheckMs: 5, memoryHome: dir, oldHistoryFile: join(dir, 'old.jsonl'),
    selectPlayer: async options => { selectCalls.push(options); return undefined; },
    measure: async () => ({ graphics: null, problem: 'test' }),
    brainPort: 0, brainFile: join(dir, 'brain.json'), assistantWaitMs: 20, listLoaded: async () => [],
    ...options,
  });
  return { stdin, lines, run, selectCalls, dir };
}

const joined = lines => lines.some(line => /Buddy joined Flamme Rouge/.test(line));

test('a saved choice of the rules-based player is used without --baseline', async t => {
  const { stdin, lines, run, selectCalls } = await launch(t, { settings: { player: { primary: 'rules' } } });
  await until(() => joined(lines), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes('Buddy will use the rules-based player for its moves because your saved settings choose it.'), lines.join('\n'));
  assert.equal(selectCalls.length, 0);
});

test('a flag given at start-up wins over the saved player choice', async t => {
  const { stdin, lines, run } = await launch(t, { argv: ['--local', '--baseline'], settings: { player: { primary: 'assistant' } } });
  await until(() => joined(lines), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes('Buddy will use the rules-based player for its moves because you started it with --baseline.'), lines.join('\n'));
});

test('a saved model is tried alone first, then the saved fallbacks in order', async t => {
  const model = { provider: 'LM Studio', name: 'qwen3.5-27b' };
  const { stdin, lines, run, selectCalls } = await launch(t, { settings: { player: { primary: 'model', model, fallbacks: ['assistant', 'local', 'rules'] } } });
  await until(() => joined(lines), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(selectCalls.length, 2);
  assert.deepEqual(selectCalls[0].only, model);
  assert.deepEqual(selectCalls[1].skip, [model]);
  const text = lines.join('\n');
  assert.match(text, /Buddy could not use LM Studio qwen3\.5-27b/);
  assert.match(text, /No desktop assistant connected within/);
  assert.ok(text.indexOf('No desktop assistant connected') < text.lastIndexOf('Looking for local models'), 'the assistant is tried before other local models');
  assert.match(text, /Buddy will use the rules-based player for its moves because your saved settings choose it next\./);
});

test('without the rules-based player in the saved order, Buddy still ends with it', async t => {
  const { stdin, lines, run } = await launch(t, { settings: { player: { primary: 'local' } } });
  await until(() => joined(lines), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.match(lines.join('\n'), /none of the players in your saved settings could be used/);
});

test('Buddy keeps a status file for the settings page while it runs', async t => {
  const statusFile = join(mkdtempSync(join(tmpdir(), 'tts-buddy-status-')), 'status.json');
  t.after(() => rmSync(join(statusFile, '..'), { recursive: true, force: true }));
  const { stdin, lines, run } = await launch(t, { argv: ['--local', '--baseline'], statusFile });
  await until(() => joined(lines), 'the join');
  await until(() => readStatus(statusFile).lines.some(line => /Buddy joined Flamme Rouge/.test(line)), 'the status');
  const status = readStatus(statusFile);
  assert.equal(status.running, true);
  assert.equal(status.state, 'attached');
  assert.equal(status.game, 'Flamme Rouge');
  assert.equal(status.player, 'deterministic');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(readStatus(statusFile).running, false);
  assert.equal(readStatus(statusFile).state, 'stopped');
});
