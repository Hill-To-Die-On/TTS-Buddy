import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { BrainPort } from '../src/brain.js';
import { startHelperProcess } from './mcp-client.js';

// The tool helper (docs/desktop-assistants.md), tested against a scripted client speaking the protocol. Buddy's
// brain port runs in this test process on a free port, with a temporary connection file.
function tempFile(t) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-mcp-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return join(dir, 'brain.json');
}

async function withBrain(t, options = {}) {
  const file = tempFile(t);
  const brain = await BrainPort.open({ port: 0, file, ...options });
  t.after(() => brain.close());
  const client = startHelperProcess(t, { file });
  await client.initialize();
  return { brain, client, file };
}

const question = { prompt: 'Pick a card for your Rouleur.\nA: 4\nB: 7', letters: ['A', 'B'], name: 'flamme_rouge_turn' };
const text = result => result.content.map(part => part.text).join('\n');

test('the helper speaks the protocol: initialize, ping, tools/list, notifications and errors', async t => {
  const client = startHelperProcess(t, { file: tempFile(t) });
  const init = await client.request('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'x', version: '1' } });
  assert.equal(init.jsonrpc, '2.0');
  assert.equal(init.result.protocolVersion, '2025-06-18');
  assert.deepEqual(init.result.capabilities, { tools: {} });
  assert.equal(init.result.serverInfo.name, 'tts-buddy');
  assert.match(init.result.instructions, /wait_for_decision/);
  const older = await client.request('initialize', { protocolVersion: '2024-11-05', capabilities: {}, clientInfo: { name: 'x', version: '1' } });
  assert.equal(older.result.protocolVersion, '2024-11-05');
  const unknown = await client.request('initialize', { protocolVersion: '1999-01-01', capabilities: {}, clientInfo: { name: 'x', version: '1' } });
  assert.equal(unknown.result.protocolVersion, '2025-06-18');

  client.notify('notifications/initialized');
  assert.deepEqual((await client.request('ping', undefined, 'p1')), { jsonrpc: '2.0', id: 'p1', result: {} });
  assert.deepEqual(client.unsolicited, [], 'a notification gets no reply');

  const listed = (await client.request('tools/list')).result.tools;
  assert.deepEqual(listed.map(tool => tool.name), ['wait_for_decision', 'choose_move', 'say_in_chat', 'answer_study', 'get_status']);
  for (const tool of listed) {
    assert.equal(tool.inputSchema.type, 'object');
    assert.doesNotMatch(tool.description, /\u2014/);
  }
  const [wait, choose] = listed;
  assert.match(wait.description, /Buddy's own cards/);
  assert.match(wait.description, /only answer with choose_move and one of the offered letters/);
  assert.match(wait.description, /Never try to control Tabletop Simulator/);
  assert.match(choose.description, /Only a letter listed in that question is accepted/);
  assert.match(choose.description, /never mention Buddy's cards/);
  assert.deepEqual(choose.inputSchema.required, ['question_id', 'letter']);

  assert.equal((await client.request('no/such/method')).error.code, -32601);
  assert.equal((await client.request('tools/call', { name: 'no_such_tool', arguments: {} })).error.code, -32602);
  client.raw('{not json');
  await new Promise(resolve => setTimeout(resolve, 100));
  assert.equal(client.unsolicited.at(-1).error.code, -32700);
  assert.equal(client.unsolicited.at(-1).id, null);
});

test('without Buddy running the tools say so plainly', async t => {
  const client = startHelperProcess(t, { file: tempFile(t) });
  await client.initialize();
  for (const name of ['wait_for_decision', 'get_status']) {
    const result = await client.tool(name, { timeout_seconds: 1 });
    assert.match(text(result), /^Buddy isn't running, or isn't ready for a desktop assistant\. Start Buddy with --assistant/);
  }
  const chosen = await client.tool('choose_move', { question_id: 'x', letter: 'A' });
  assert.equal(chosen.isError, true);
});

test('a scripted assistant waits for a decision, chooses a letter with a reason, and cannot answer twice', async t => {
  const reasons = [];
  const { brain, client } = await withBrain(t, { onReason: reason => reasons.push(reason) });
  brain.setGame('Flamme Rouge');
  const answered = brain.ask(question, { timeoutMs: 10_000 });
  const waited = await client.tool('wait_for_decision', { timeout_seconds: 5 });
  assert.equal(waited.isError, false);
  const { questionId, letters, prompt } = waited.structuredContent;
  assert.deepEqual(letters, ['A', 'B']);
  assert.equal(prompt, question.prompt);
  assert.match(text(waited), /Buddy is waiting for a decision in Flamme Rouge\./);
  assert.match(text(waited), /Pick a card for your Rouleur\.\nA: 4\nB: 7/);
  assert.match(text(waited), new RegExp(`choose_move with question_id "${questionId}" and one letter: A or B\\.`));

  const chosen = await client.tool('choose_move', { question_id: questionId, letter: 'B', reason: 'Saving energy for the climb.' });
  assert.deepEqual({ isError: chosen.isError, text: text(chosen) }, { isError: false, text: 'Buddy took B. Call wait_for_decision for the next decision.' });
  assert.equal(await answered, 'B');
  assert.deepEqual(reasons, ['Saving energy for the climb.']);

  const twice = await client.tool('choose_move', { question_id: questionId, letter: 'A' });
  assert.equal(twice.isError, true);
  assert.match(text(twice), /already answered/);
});

test('a letter that was not offered is refused, and Buddy pauses', async t => {
  const { brain, client } = await withBrain(t);
  const answered = assert.rejects(brain.ask(question, { timeoutMs: 10_000 }), error => error.code === 'ASSISTANT_INVALID');
  const { questionId } = (await client.tool('wait_for_decision', { timeout_seconds: 5 })).structuredContent;
  const wrong = await client.tool('choose_move', { question_id: questionId, letter: 'C' });
  assert.equal(wrong.isError, true);
  assert.match(text(wrong), /That letter was not offered\. The choices were A or B\./);
  await answered;
  const missing = await client.tool('choose_move', { question_id: questionId });
  assert.equal(missing.isError, true);
  assert.match(text(missing), /letter/);
});

test('waiting says nothing is waiting once the time is up, and status reports what Buddy is doing', async t => {
  const { brain, client } = await withBrain(t);
  const started = Date.now();
  const idle = await client.tool('wait_for_decision', { timeout_seconds: 1 });
  assert.ok(Date.now() - started >= 900);
  assert.deepEqual(idle.structuredContent, { waiting: false });
  assert.equal(text(idle), 'Buddy has no decision waiting yet. Call wait_for_decision again to keep playing.');

  brain.setGame('Signal Run');
  assert.equal(text(await client.tool('get_status')), 'Buddy is running and playing Signal Run. No decision is waiting.');
  const pending = brain.ask(question, { timeoutMs: 10_000 });
  const status = await client.tool('get_status');
  assert.match(text(status), /^Buddy is running and playing Signal Run\. A decision is waiting: call wait_for_decision to see it\.$/);
  brain.close();
  await assert.rejects(pending);
});

test('the helper ends by itself when its client closes standard input', async t => {
  const client = startHelperProcess(t, { file: tempFile(t) });
  await client.initialize();
  assert.equal(await client.end(), 0);
});
