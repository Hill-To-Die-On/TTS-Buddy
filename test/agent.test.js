import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { AgentClient, agentBundle, executeTransport, loadAgentSource } from '../src/agent.js';
import { asciiJson, luaString } from '../src/lua.js';
import { connectedBridge, handledRequest, missingAgentReply } from './mock-tts.js';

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

// Runs Buddy's call script in a real Lua interpreter, with the given TTSBuddy setup and a small JSON.encode.
function runCallScript(t, script, setup) {
  const dir = tempDir(t, 'tts-buddy-call-');
  const file = join(dir, 'call.lua').replaceAll('\\', '/');
  const runner = join(dir, 'runner.lua');
  writeFileSync(file, script);
  const encoder = [
    'JSON = {encode = function(value)',
    '  local keys = {} for key in pairs(value) do keys[#keys + 1] = key end table.sort(keys)',
    '  local parts = {}',
    '  for _, key in ipairs(keys) do',
    '    local item = value[key]',
    "    parts[#parts + 1] = string.format('%q', key) .. ':' .. (type(item) == 'string' and string.format('%q', item) or tostring(item))",
    '  end',
    "  return '{' .. table.concat(parts, ',') .. '}'",
    'end}',
  ].join('\n');
  writeFileSync(runner, `${encoder}\n${setup}\nio.write(dofile('${file}'))\n`);
  const result = spawnSync(process.execPath, ['node_modules/fengari-node-cli/src/lua-cli.js', runner], { encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
  return JSON.parse(result.stdout);
}

// Captures the script executeTransport sends for one call.
async function callScript(request) {
  let script;
  const transport = executeTransport({ execute: async sent => { script = sent; throw Error('captured'); } });
  await assert.rejects(() => new AgentClient(transport).call(request));
  return script;
}

test('the call script hands TTSBuddy.handle the request and returns its reply in real Lua', async t => {
  const script = await callScript({ op: 'view' });
  const reply = runCallScript(t, script, "TTSBuddy = {handle = function(text) return '{\"ok\":true,\"echo\":' .. string.format('%q', text) .. '}' end}");
  const sent = JSON.parse(reply.echo);
  assert.equal(sent.op, 'view');
  assert.equal(sent.protocol, 1);
  assert.deepEqual(handledRequest(script), sent);
});

test('the call script turns a Lua error into a JSON reply that keeps the call ID', async t => {
  const script = await callScript({ op: 'view' });
  const { callId } = handledRequest(script);
  const failed = runCallScript(t, script, "TTSBuddy = {handle = function() error('boom') end}");
  assert.equal(failed.ok, false);
  assert.equal(failed.luaError, true);
  assert.equal(failed.callId, callId);
  assert.match(failed.error, /boom/);
  const empty = runCallScript(t, script, 'TTSBuddy = {handle = function() end}');
  assert.equal(empty.luaError, true);
  assert.match(empty.error, /returned no text/);
});

test('the call script reports a missing agent instead of raising an error', async t => {
  const script = await callScript({ op: 'view' });
  const { callId } = handledRequest(script);
  for (const setup of ['', 'TTSBuddy = {}', 'TTSBuddy = 7']) {
    const reply = runCallScript(t, script, setup);
    assert.deepEqual(reply, { ok: false, callId, agentMissing: true, error: "Buddy's table agent is not loaded" }, setup);
  }
  assert.equal(missingAgentReply(script), JSON.stringify({ ok: false, callId, agentMissing: true, error: "Buddy's table agent is not loaded" }));
});

test('call adds a call ID, sends it to TTSBuddy.handle and returns the matching reply', async t => {
  const { bridge, tts } = await connectedBridge(t, (message, tts) => {
    const request = handledRequest(message.script);
    tts.reply(message, JSON.stringify({ ok: true, protocol: 1, callId: request.callId, game: 'flamme-rouge' }));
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
  assert.ok(Number.isSafeInteger(tts.received[0].returnID));
});

test('a reply that echoes another call ID is refused as unclear', async t => {
  const { bridge } = await connectedBridge(t, (message, tts) => {
    tts.reply(message, JSON.stringify({ ok: true, callId: 'someone-else' }));
  });
  await assert.rejects(() => new AgentClient(executeTransport(bridge)).call({ op: 'view' }), /Unclear table reply/);
});

test('a late reply to an earlier call is not taken as the answer to the next call', async t => {
  const messages = [];
  const { bridge, tts } = await connectedBridge(t, message => messages.push(message), { timeoutMs: 150 });
  const client = new AgentClient(executeTransport(bridge));
  await assert.rejects(() => client.call({ op: 'view' }), /timed out/);
  const second = client.call({ op: 'view' });
  await new Promise(resolve => setTimeout(resolve, 30));
  const [first, next] = messages.map(message => ({ message, request: handledRequest(message.script) }));
  await tts.reply(first.message, JSON.stringify({ ok: true, callId: first.request.callId, revision: 1 }));
  await tts.reply(next.message, JSON.stringify({ ok: true, callId: next.request.callId, revision: 2 }));
  assert.equal((await second).revision, 2);
});

test('a Lua error, a missing agent and a reply without ok all fail the call clearly', async t => {
  let mode;
  const { bridge } = await connectedBridge(t, (message, tts) => {
    const { callId } = handledRequest(message.script);
    if (mode === 'lua') return tts.reply(message, JSON.stringify({ ok: false, callId, luaError: true, error: 'chunk_4:(12,3): boom' }));
    if (mode === 'missing') return tts.reply(message, missingAgentReply(message.script));
    if (mode === 'raised') return tts.fail(message, 'raised outside the pcall');
    return tts.reply(message, JSON.stringify({ callId }));
  });
  const client = new AgentClient(executeTransport(bridge));
  mode = 'lua';
  await assert.rejects(() => client.call({ op: 'view' }), /Table script error: chunk_4:\(12,3\): boom/);
  mode = 'missing';
  await assert.rejects(() => client.call({ op: 'view' }), error => error.agentMissing === true && /not loaded/.test(error.message));
  mode = 'raised';
  await assert.rejects(() => client.call({ op: 'view' }), /Table script error/);
  mode = 'no-ok';
  await assert.rejects(() => client.call({ op: 'view' }), /Unclear table reply/);
});

test('an agent reply of ok false is returned to the caller as it is', async t => {
  const { bridge } = await connectedBridge(t, (message, tts) => {
    const { callId } = handledRequest(message.script);
    tts.reply(message, JSON.stringify({ ok: false, callId, error: 'Unknown op' }));
  });
  const reply = await new AgentClient(executeTransport(bridge)).call({ op: 'dance' });
  assert.equal(reply.ok, false);
  assert.equal(reply.error, 'Unknown op');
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

// Lua allows 200 locals in one chunk's main function; a big agent (Imperial Assault's) passes that when its files are
// joined, so its manifest asks for each file in a block of its own.
test('a scoped manifest puts each file in a do block of its own', async t => {
  const files = { 'tts/a.lua': 'local x = 1\r\nA = x\r\n', 'tts/flamme-rouge/b.lua': 'B = 2' };
  const root = writeAgent(t, { scoped: true, files: ['tts/a.lua', 'tts/flamme-rouge/b.lua'] }, files);
  assert.equal(await loadAgentSource({ root }), 'do\nlocal x = 1\nA = x\n\nend\ndo\nB = 2\nend');
  assert.equal(agentBundle(['local y = 2'], true), 'do\nlocal y = 2\nend');
  assert.equal(agentBundle(['A = 1', 'B = 2'], false), 'A = 1\nB = 2');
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
    tts.reply(message, marker ?? 'unexpected');
  });
  const client = new AgentClient(executeTransport(bridge));
  await client.install('TTSBuddy = TTSBuddy or {}');
  assert.equal(tts.received.length, 1);
  assert.match(tts.received[0].script, /^TTSBuddy = TTSBuddy or \{\}\nreturn "tts-buddy-installed:/);
});

test('an agent that fails to load fails the install at once', async t => {
  const { bridge } = await connectedBridge(t, (message, tts) => tts.fail(message, 'chunk_9:(40,2): unexpected symbol'), { timeoutMs: 400 });
  const started = Date.now();
  await assert.rejects(() => new AgentClient(executeTransport(bridge)).install('this is not Lua'), /Table script error/);
  assert.ok(Date.now() - started < 2000);
});
