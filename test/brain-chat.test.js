import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { BrainPort } from '../src/brain.js';

// The brain port's chat question (docs/table-chat.md, Voices): asked beside the move question, never replacing it;
// a move question is always handed out first; a chat question that isn't answered in time is dropped quietly.
async function openBrain(t) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-brain-chat-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const brain = await BrainPort.open({ port: 0, file: join(dir, 'brain.json') });
  t.after(() => brain.close());
  return brain;
}
const call = (brain, path, { method = 'GET', body } = {}) => fetch(brain.url + path, {
  method, headers: { authorization: 'Bearer ' + brain.token, ...(body && { 'content-type': 'application/json' }) }, body: body && JSON.stringify(body),
});
const move = { prompt: 'Choose.\nA: move\nB: wait', letters: ['A', 'B'], name: 'horrified_turn' };

test('a chat question waits beside a move question, and the move question is handed out first', async t => {
  const brain = await openBrain(t);
  const decided = brain.ask(move, { timeoutMs: 5000 });
  const said = brain.askChat({ prompt: 'Say hello to Green.' }, { timeoutMs: 5000 });
  let asked = await (await call(brain, '/api/question?wait=0')).json();
  assert.equal(asked.kind ?? 'decision', 'decision');
  assert.deepEqual(asked.letters, ['A', 'B']);
  assert.equal((await call(brain, '/api/answer', { method: 'POST', body: { id: asked.id, letter: 'A' } })).status, 200);
  assert.equal(await decided, 'A', 'the chat question never replaced the move question');
  asked = await (await call(brain, '/api/question?wait=0')).json();
  assert.equal(asked.kind, 'chat');
  assert.match(asked.prompt, /Say hello to Green/);
  const reply = await call(brain, '/api/chat', { method: 'POST', body: { id: asked.id, text: 'Evening, Green!' } });
  assert.equal(reply.status, 200);
  assert.equal(await said, 'Evening, Green!');
  assert.equal((await call(brain, '/api/chat', { method: 'POST', body: { id: asked.id, text: 'again' } })).status, 409, 'one answer each');
});

test('an unanswered chat question is dropped without pausing anything, and a newer one replaces it', async t => {
  const brain = await openBrain(t);
  const first = brain.askChat({ prompt: 'one' }, { timeoutMs: 5000 });
  const second = brain.askChat({ prompt: 'two' }, { timeoutMs: 40 });
  await assert.rejects(first, error => error.code === 'CHAT_REPLACED' && !error.pauseMessage);
  await assert.rejects(second, error => error.code === 'CHAT_TIMEOUT' && !error.pauseMessage);
  const asked = await (await call(brain, '/api/question?wait=0')).json();
  assert.equal(asked.waiting, false);
  assert.equal((await call(brain, '/api/chat', { method: 'POST', body: { id: 'nope', text: 'hi' } })).status, 409);
  const bad = brain.askChat({ prompt: 'three' }, { timeoutMs: 5000 });
  const open = await (await call(brain, '/api/question?wait=0')).json();
  assert.equal((await call(brain, '/api/chat', { method: 'POST', body: { id: open.id, text: '' } })).status, 400);
  assert.equal((await call(brain, '/api/chat', { method: 'POST', body: { id: open.id, text: 'x'.repeat(400) } })).status, 400);
  assert.equal((await call(brain, '/api/chat', { method: 'POST', body: { id: open.id, text: 'Fine.' } })).status, 200);
  assert.equal(await bad, 'Fine.');
});

test('the chat route needs the token like every other route', async t => {
  const brain = await openBrain(t);
  const response = await fetch(brain.url + '/api/chat', { method: 'POST', headers: { 'content-type': 'application/json' }, body: '{}' });
  assert.equal(response.status, 403);
});

test('the tool helper hands out a chat question and say_in_chat answers it', async t => {
  const { createHelper, tools } = await import('../src/brain-mcp.js');
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-brain-chat-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const file = join(dir, 'brain.json');
  const brain = await BrainPort.open({ port: 0, file });
  t.after(() => brain.close());
  assert.ok(tools.some(tool => tool.name === 'say_in_chat'));
  const written = [];
  const handle = createHelper({ file, write: message => written.push(message) });
  const callTool = async (name, args = {}) => {
    await handle(JSON.stringify({ jsonrpc: '2.0', id: written.length + 1, method: 'tools/call', params: { name, arguments: args } }));
    return written.at(-1).result;
  };
  const said = brain.askChat({ prompt: 'Green asks: how are you doing?' }, { timeoutMs: 5000 });
  const waited = await callTool('wait_for_decision', { timeout_seconds: 1 });
  const text = waited.content[0].text;
  assert.match(text, /chat/i);
  assert.match(text, /say_in_chat/);
  assert.equal(waited.structuredContent.kind, 'chat');
  const answer = await callTool('say_in_chat', { question_id: waited.structuredContent.questionId, text: 'Holding up, thanks.' });
  assert.equal(answer.isError, false);
  assert.equal(await said, 'Holding up, thanks.');
  const late = await callTool('say_in_chat', { question_id: waited.structuredContent.questionId, text: 'again' });
  assert.equal(late.isError, true);
});
