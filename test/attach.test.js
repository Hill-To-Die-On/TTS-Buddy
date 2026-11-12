import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { AgentClient } from '../src/agent.js';
import { probeScript, Recogniser, recognitionMessage, waitForSupportedTable } from '../src/attach.js';
import { fakeBridge, helloAgent } from './fake-table.js';

const nonce = '0b9a1c3e-1111-4222-8333-444455556666';
const matched = { agent: 'fr-agent 1', game: 'flamme-rouge', table: { matched: true, problems: [] } };
const signalRunSnapshot = {
  protocol: 1, matchId: '', revision: 0, phase: 'setup', activeSeat: 'human', scores: { human: 0, buddy: 0 },
  hand: {}, legalActions: {}, previews: {}, status: 'paused',
};

// Loads the given Lua into a real interpreter, then runs the probe in the same globals.
function probeIn(t, setup) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-probe-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const probe = join(dir, 'probe.lua').replaceAll('\\', '/');
  const runner = join(dir, 'runner.lua');
  writeFileSync(probe, probeScript(nonce));
  writeFileSync(runner, `${setup}\nio.write(dofile('${probe}'))\n`);
  const result = spawnSync(process.execPath, ['node_modules/fengari-node-cli/src/lua-cli.js', runner], { encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
  return result.stdout;
}

test('the probe recognises the real Signal Run Global script', t => {
  assert.equal(probeIn(t, "dofile('tts/Global.lua')"), `tts-buddy-probe:${nonce}:signal-run`);
});

test('the probe reports a Workshop table, and Buddy\'s agent once it is loaded', t => {
  assert.equal(probeIn(t, 'function onLoad() end'), `tts-buddy-probe:${nonce}:other`);
  const flammeRouge = "dofile('tts/tutorial.lua') dofile('tts/flamme-rouge/rules.lua') dofile('tts/flamme-rouge/tutorial.lua')";
  assert.equal(probeIn(t, flammeRouge), `tts-buddy-probe:${nonce}:other`);
  assert.equal(probeIn(t, `${flammeRouge} TTSBuddy = {handle = function() end}`), `tts-buddy-probe:${nonce}:agent`);
  assert.equal(probeIn(t, 'Rules = {} function onExternalMessage() end'), `tts-buddy-probe:${nonce}:other`, 'one marker alone is not Signal Run');
});

const recogniser = (bridge, loadSource = async () => 'TTSBuddy = {}') => new Recogniser({ bridge, loadSource });

test('Signal Run is recognised without installing anything', async () => {
  const bridge = fakeBridge({ table: 'signal-run' });
  assert.deepEqual(await recogniser(bridge).recognise(), { game: 'signal-run' });
  assert.deepEqual(bridge.log.map(entry => entry.kind), ['probe']);
});

test('Signal Run is still found through inspect when the execute probe gets no answer', async () => {
  const bridge = fakeBridge({ table: 'signal-run', probeFails: true, signalRunSnapshot });
  assert.deepEqual(await recogniser(bridge).recognise(), { game: 'signal-run' });
  assert.deepEqual(bridge.log.map(entry => entry.kind), ['probe', 'custom']);
  assert.equal(bridge.log[1].message.type, 'inspect');
});

test('a Flamme Rouge table gets the agent once, then hello', async () => {
  const bridge = fakeBridge({ agent: helloAgent(matched) });
  const result = await recogniser(bridge, async () => 'FR = 1').recognise();
  assert.equal(result.game, 'flamme-rouge');
  assert.equal(result.hello.agent, 'fr-agent 1');
  assert.deepEqual(bridge.log.map(entry => entry.kind), ['probe', 'install', 'call']);
  assert.equal(bridge.log[1].source, 'FR = 1');
  assert.equal(bridge.log[2].request.op, 'hello');
});

test('on a table no agent knows, each agent is tried once, and the last stays for later checks', async () => {
  const bridge = fakeBridge({ table: 'agent', agent: helloAgent({ ...matched, game: 'unknown', table: { matched: false, problems: [] } }) });
  const checks = recogniser(bridge);
  assert.equal((await checks.recognise()).reason, 'unsupported');
  assert.equal((await checks.recognise()).reason, 'unsupported');
  assert.equal(bridge.installs, 3, "one install for each agent Buddy has");
  assert.equal((await checks.recognise()).reason, "unsupported");
  assert.equal(bridge.installs, 3, "no reinstall while the table stays the same");
});

test('an unknown table and a mismatched Flamme Rouge table are reported, with no actions', async () => {
  const unknown = fakeBridge({ agent: helloAgent({ agent: 'a', game: 'unknown', table: { matched: false, problems: [] } }) });
  const result = await recogniser(unknown).recognise();
  assert.deepEqual(result, { game: 'unknown', reason: 'unsupported' });
  assert.match(recognitionMessage(result), /isn't one Buddy can play yet/);

  const problems = ['Track tile U is missing', 'x'.repeat(500)];
  const mismatched = fakeBridge({ agent: helloAgent({ agent: 'a', game: 'flamme-rouge', table: { matched: false, problems } }) });
  const mismatch = await recogniser(mismatched).recognise();
  assert.equal(mismatch.reason, 'mismatch');
  assert.equal(mismatch.problems[0], 'Track tile U is missing');
  assert.ok(mismatch.problems[1].length <= 200);
  assert.match(recognitionMessage(mismatch), /Track tile U is missing/);
  for (const bridge of [unknown, mismatched]) {
    assert.ok(bridge.log.every(entry => entry.kind !== 'call' || entry.request.op === 'hello'));
  }
});

test('a missing agent manifest is a clear message, not a crash', async () => {
  const bridge = fakeBridge({ agent: helloAgent(matched) });
  const result = await recogniser(bridge, async () => { throw Error("Buddy's table agent is missing: tts/flamme-rouge/agent-files.json was not found."); }).recognise();
  assert.equal(result.reason, 'agent-missing');
  assert.match(recognitionMessage(result), /agent-files\.json was not found/);
  assert.equal(bridge.installs, 0);
});

test('no Tabletop Simulator is reported as waiting for the game', async () => {
  const result = await recogniser(fakeBridge({ unreachable: true })).recognise();
  assert.equal(result.reason, 'unreachable');
  assert.match(recognitionMessage(result), /Tabletop Simulator/);
});

test('an invalid hello reply is treated as an unknown table', async () => {
  const bridge = fakeBridge({ agent: helloAgent({ agent: 7, game: 'flamme-rouge', table: { matched: 'yes' } }) });
  assert.equal((await recogniser(bridge).recognise()).reason, 'agent-failed');
});

test('Buddy waits on an unknown table, saying so once, until a supported table is loaded', async () => {
  const results = [
    { game: 'unknown', reason: 'unsupported' },
    { game: 'unknown', reason: 'unsupported' },
    { game: 'unknown', reason: 'unreachable' },
    { game: 'flamme-rouge', hello: matched },
  ];
  const lines = [];
  let sleeps = 0;
  const found = await waitForSupportedTable({
    recogniser: { recognise: async () => results.shift() },
    log: line => lines.push(line),
    sleep: async () => { sleeps++; },
    stopped: () => false,
  });
  assert.equal(found.game, 'flamme-rouge');
  assert.equal(sleeps, 3);
  assert.equal(lines.length, 2, lines.join('\n'));
  assert.ok(lines.every(line => !/\u2014/.test(line)), 'no em dashes in user text');
});

test('waiting stops when the player types stop', async () => {
  let stop = false;
  const found = await waitForSupportedTable({
    recogniser: { recognise: async () => { stop = true; return { game: 'unknown', reason: 'unsupported' }; } },
    log: () => {},
    sleep: async () => {},
    stopped: () => stop,
  });
  assert.equal(found, null);
});

test('an agent that fails to load is reported with the Lua error text', async () => {
  const bridge = fakeBridge({ agent: helloAgent(matched), installError: 'chunk_9:(40,2): unexpected symbol near end' });
  const result = await new Recogniser({ bridge, loadSource: async () => 'broken', errorGraceMs: 5 }).recognise();
  assert.equal(result.reason, 'agent-failed');
  assert.match(recognitionMessage(result), /could not start its helper.*unexpected symbol near end/);
});

// Horrified (docs/multi-seat.md): its own agent, tried after Flamme Rouge's, played on protocol version 2.
test('a Horrified table gets its own agent after the Flamme Rouge one says no, and is played on version 2', async () => {
  const sources = [];
  const bridge = fakeBridge({ agent: { handle: request => request.op === 'hello'
    ? (sources.at(-1) === 'HR' ? { ok: true, protocol: request.protocol, agent: 'hr-agent 1', game: 'horrified', protocols: [1, 2], table: { matched: true, problems: {} } }
      : { ok: true, protocol: 1, agent: 'fr-agent 1', game: 'unknown', table: { matched: false, problems: [] } })
    : { ok: false, error: 'unexpected' } } });
  const result = await recogniser(bridge, async manifest => {
    sources.push(manifest === 'tts/horrified/agent-files.json' ? 'HR' : 'FR');
    return sources.at(-1);
  }).recognise();
  assert.deepEqual(sources, ['FR', 'HR'], 'Flamme Rouge first, then Horrified');
  assert.equal(result.game, 'horrified');
  assert.equal(result.protocol, 2);
  assert.deepEqual(result.hello.protocols, [1, 2]);
});

test("a Horrified helper that can't speak version 2, or isn't there yet, is reported without breaking Flamme Rouge", async () => {
  const old = fakeBridge({ agent: helloAgent({ agent: 'hr 0', game: 'horrified', protocols: [1], table: { matched: true, problems: [] } }) });
  const result = await recogniser(old).recognise();
  assert.equal(result.reason, 'agent-failed');
  assert.match(recognitionMessage(result), /its Horrified helper does not speak protocol version 2/);

  const fr = fakeBridge({ agent: helloAgent(matched) });
  const flamme = await recogniser(fr, async manifest => {
    if (manifest === 'tts/horrified/agent-files.json') throw Error('missing');
    return 'FR';
  }).recognise();
  assert.equal(flamme.game, 'flamme-rouge');
  assert.equal(flamme.protocol, 1);

  const mismatched = fakeBridge({ agent: helloAgent({ agent: 'hr 1', game: 'horrified', protocols: [2], table: { matched: false, problems: ['No hero figures found'] } }) });
  const mismatch = await recogniser(mismatched).recognise();
  assert.equal(mismatch.reason, 'mismatch');
  assert.match(recognitionMessage(mismatch), /^This looks like Horrified, but the table isn't set up the way Buddy expects: No hero figures found\./);
});

test('an Imperial Assault table gets its own agent after Flamme Rouge and Horrified say no, and is played on version 2', async () => {
  const sources = [];
  const names = { 'tts/imperial-assault/agent-files.json': 'IA', 'tts/horrified/agent-files.json': 'HR' };
  const bridge = fakeBridge({ agent: { handle: request => request.op === 'hello'
    ? (sources.at(-1) === 'IA' ? { ok: true, protocol: request.protocol, agent: 'imperial-assault-agent/1', game: 'imperial-assault', protocols: [2], table: { matched: true, problems: {} } }
      : { ok: true, protocol: 1, agent: 'other', game: 'unknown', table: { matched: false, problems: [] } })
    : { ok: false, error: 'unexpected' } } });
  const result = await recogniser(bridge, async manifest => {
    sources.push(names[manifest] ?? 'FR');
    return sources.at(-1);
  }).recognise();
  assert.deepEqual(sources, ['FR', 'HR', 'IA']);
  assert.equal(result.game, 'imperial-assault');
  assert.equal(result.protocol, 2);
  const mismatched = fakeBridge({ agent: helloAgent({ agent: 'ia 1', game: 'imperial-assault', protocols: [2], table: { matched: false, problems: ['The dice tray (b7da53) is not on the table.'] } }) });
  const mismatch = await recogniser(mismatched).recognise();
  assert.match(recognitionMessage(mismatch), /^This looks like Imperial Assault, but the table isn't set up the way Buddy expects: The dice tray/);
  assert.match(recognitionMessage({ reason: 'unsupported' }), /Imperial Assault 3D/);
});

test('every request carries the protocol version its game uses', async () => {
  const sent = [];
  const client = new AgentClient({ exchange: async (callId, json) => { sent.push(JSON.parse(json)); return JSON.stringify({ ok: true, callId }); } });
  await client.call({ op: 'view' });
  client.protocol = 2;
  await client.call({ op: 'public' });
  await client.call({ op: 'hello' }, { protocol: 1 });
  assert.deepEqual(sent.map(request => [request.op, request.protocol]), [['view', 1], ['public', 2], ['hello', 1]]);
});
