import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { AgentClient, executeTransport, loadAgentSource } from '../src/agent.js';
import { asciiJson, luaString } from '../src/lua.js';
import { connectedBridge, handledRequest } from './mock-tts.js';

function tempDir(t, prefix) {
  const dir = mkdtempSync(join(tmpdir(), prefix));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}

// Runs each literal through a real Lua interpreter and reads back the bytes it produced.
function luaBytes(t, literals) {
  const dir = tempDir(t, 'tts-buddy-lua-');
  const file = join(dir, 'strings.lua');
  writeFileSync(file, literals.map(literal =>
    `do local s = ${literal}; local out = {} for i = 1, #s do out[#out + 1] = s:byte(i) end print('[' .. table.concat(out, ',') .. ']') end`,
  ).join('\n'));
  const result = spawnSync(process.execPath, ['node_modules/fengari-node-cli/src/lua-cli.js', file], { encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
  return result.stdout.trim().split(/\r?\n/).map(line => JSON.parse(line));
}

test('a Lua string literal carries any ASCII text through the Lua parser unchanged', t => {
  const samples = ['', 'plain', 'quote " and backslash \\ and \\"', 'line\nbreak\rreturn\ttab\0nul\u007f', ']]==] [[ long brackets', '\\0001 digits after an escape'];
  const bytes = luaBytes(t, samples.map(luaString));
  samples.forEach((sample, index) => {
    assert.deepEqual(bytes[index], [...sample].map(char => char.charCodeAt(0)), JSON.stringify(sample));
  });
  for (const literal of samples.map(luaString)) assert.match(literal, /^"[\x20-\x7e]*"$/);
});

test('JSON for Lua is plain ASCII, so non-ASCII text survives either Lua engine', () => {
  const value = { text: 'Café, naïve and 😀', quote: '"\\' };
  const json = asciiJson(value);
  assert.match(json, /^[\x20-\x7e]*$/);
  assert.deepEqual(JSON.parse(json), value);
  assert.throws(() => luaString('café'), /ASCII/);
  assert.throws(() => luaString(42), /string/);
});

test('call adds a call ID, sends it to TTSBuddy.handle and returns the matching reply', async t => {
  const { bridge, tts } = await connectedBridge(t, (message, tts) => {
    const request = handledRequest(message.script);
    tts.send({ messageID: 5, returnValue: JSON.stringify({ ok: true, protocol: 1, callId: request.callId, game: 'flamme-rouge' }) });
  });
  const client = new AgentClient(executeTransport(bridge));
  const reply = await client.call({ op: 'hello' });
  assert.equal(reply.game, 'flamme-rouge');
  const sent = handledRequest(tts.received[0].script);
  assert.equal(sent.op, 'hello');
  assert.equal(sent.protocol, 1);
  assert.match(sent.callId, /^[0-9a-f-]{36}$/);
  assert.equal(reply.callId, sent.callId);
  assert.equal(tts.received[0].guid, '-1');
});

test('a reply that echoes another call ID is ignored and the call times out', async t => {
  const { bridge } = await connectedBridge(t, (message, tts) => {
    tts.send({ messageID: 5, returnValue: JSON.stringify({ ok: true, callId: 'someone-else' }) });
  }, { timeoutMs: 150 });
  await assert.rejects(() => new AgentClient(executeTransport(bridge)).call({ op: 'view' }), /timed out/);
});

test('a late reply to an earlier call is not taken as the answer to the next call', async t => {
  const requests = [];
  const { bridge, tts } = await connectedBridge(t, message => requests.push(handledRequest(message.script)), { timeoutMs: 150 });
  const client = new AgentClient(executeTransport(bridge));
  await assert.rejects(() => client.call({ op: 'view' }), /timed out/);
  const second = client.call({ op: 'view' });
  await new Promise(resolve => setTimeout(resolve, 30));
  await tts.send({ messageID: 5, returnValue: JSON.stringify({ ok: true, callId: requests[0].callId, revision: 1 }) });
  await tts.send({ messageID: 5, returnValue: JSON.stringify({ ok: true, callId: requests[1].callId, revision: 2 }) });
  assert.equal((await second).revision, 2);
});

test('a table script error fails the call, and a reply without ok is unclear', async t => {
  let mode = 'error';
  const { bridge } = await connectedBridge(t, (message, tts) => {
    const request = handledRequest(message.script);
    if (mode === 'error') tts.send({ messageID: 3, guid: '-1', error: "attempt to index a nil value (global 'TTSBuddy')" });
    else tts.send({ messageID: 5, returnValue: JSON.stringify({ callId: request.callId }) });
  });
  const client = new AgentClient(executeTransport(bridge));
  await assert.rejects(() => client.call({ op: 'view' }), /Table script error: .*TTSBuddy/);
  mode = 'no-ok';
  await assert.rejects(() => client.call({ op: 'view' }), /Unclear table reply/);
});

function writeAgent(t, manifest, files = {}) {
  const root = tempDir(t, 'tts-buddy-agent-');
  mkdirSync(join(root, 'tts', 'flamme-rouge'), { recursive: true });
  for (const [path, text] of Object.entries(files)) writeFileSync(join(root, path), text);
  if (manifest !== undefined) writeFileSync(join(root, 'tts', 'flamme-rouge', 'agent-files.json'), JSON.stringify(manifest));
  return root;
}

test('the agent source is the listed files in order, joined with newlines', async t => {
  const files = { 'tts/a.lua': 'A = 1\r\n', 'tts/flamme-rouge/b.lua': 'B = 2' };
  const root = writeAgent(t, ['tts/flamme-rouge/b.lua', 'tts/a.lua'], files);
  assert.equal(await loadAgentSource({ root }), 'B = 2\nA = 1\n');
  const wrapped = writeAgent(t, { files: ['tts/a.lua'] }, files);
  assert.equal(await loadAgentSource({ root: wrapped }), 'A = 1\n');
});

test('a missing or unsafe manifest gives a clear error', async t => {
  await assert.rejects(() => loadAgentSource({ root: writeAgent(t, undefined) }), /agent-files\.json was not found/);
  await assert.rejects(() => loadAgentSource({ root: writeAgent(t, ['../outside.lua']) }), /not a Lua file inside/);
  await assert.rejects(() => loadAgentSource({ root: writeAgent(t, ['C:/Windows/x.lua']) }), /not a Lua file inside/);
  await assert.rejects(() => loadAgentSource({ root: writeAgent(t, []) }), /lists no files/);
  await assert.rejects(() => loadAgentSource({ root: writeAgent(t, ['tts/missing.lua']) }), /tts\/missing\.lua was not found/);
  const broken = writeAgent(t, undefined);
  writeFileSync(join(broken, 'tts', 'flamme-rouge', 'agent-files.json'), '{broken');
  await assert.rejects(() => loadAgentSource({ root: broken }), /could not be read/);
});

test('installing sends the agent source once and waits for its marker', async t => {
  const { bridge, tts } = await connectedBridge(t, (message, tts) => {
    const marker = /\nreturn "(tts-buddy-installed:[0-9a-f-]+)"$/.exec(message.script)?.[1];
    tts.send({ messageID: 5, returnValue: marker ?? 'unexpected' });
  });
  const client = new AgentClient(executeTransport(bridge));
  await client.install('TTSBuddy = TTSBuddy or {}');
  assert.equal(tts.received.length, 1);
  assert.match(tts.received[0].script, /^TTSBuddy = TTSBuddy or \{\}\nreturn "tts-buddy-installed:/);
});
