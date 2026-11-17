import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { BrainPort } from '../src/brain.js';
import { startHelperProcess } from './mcp-client.js';

// A mod-study question on the brain port (docs/mod-study.md, docs/desktop-assistants.md): a long prompt that takes
// one long JSON answer, beside the move and chat questions and never in their way.
async function openBrain(t) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-study-brain-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const file = join(dir, 'brain.json');
  const brain = await BrainPort.open({ port: 0, file });
  t.after(() => brain.close());
  return { brain, file };
}

const call = (brain, path, { method = 'GET', body } = {}) => fetch(brain.url + path, {
  method, headers: { authorization: 'Bearer ' + brain.token, ...(body !== undefined && { 'content-type': 'application/json' }) },
  body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
}).then(async response => ({ status: response.status, body: await response.json() }));

test('a study question is handed out with its part, and takes one long answer', async t => {
  const { brain } = await openBrain(t);
  const asked = brain.askStudy({ prompt: 'Study part 1 of 2', part: 1, of: 2 }, { timeoutMs: 5000 });
  const { body: question } = await call(brain, '/api/question?wait=0');
  assert.equal(question.waiting, true);
  assert.equal(question.kind, 'study');
  assert.equal(question.part, 1);
  assert.equal(question.of, 2);
  assert.equal(question.prompt, 'Study part 1 of 2');
  const long = JSON.stringify({ features: Array.from({ length: 200 }, (_, n) => ({ name: `Feature ${n}`, does: 'x'.repeat(300), decision: 'use' })) });
  assert.ok(long.length > 60_000);
  const sent = await call(brain, '/api/study', { method: 'POST', body: { id: question.id, text: long } });
  assert.equal(sent.status, 200);
  assert.equal(await asked, long);
  // Each question takes one answer.
  const again = await call(brain, '/api/study', { method: 'POST', body: { id: question.id, text: '{}' } });
  assert.equal(again.status, 409);
});

test('a move question comes before a study question, and a study answer can never answer a move', async t => {
  const { brain } = await openBrain(t);
  const study = brain.askStudy({ prompt: 'Study', part: 1, of: 1 }, { timeoutMs: 5000 });
  const move = brain.ask({ prompt: 'Pick', letters: ['A', 'B'] }, { timeoutMs: 5000 });
  const { body: first } = await call(brain, '/api/question?wait=0');
  assert.deepEqual(first.letters, ['A', 'B']);
  assert.equal((await call(brain, '/api/study', { method: 'POST', body: { id: first.id, text: '{}' } })).status, 409);
  await call(brain, '/api/answer', { method: 'POST', body: { id: first.id, letter: 'B' } });
  assert.equal(await move, 'B');
  const { body: second } = await call(brain, '/api/question?wait=0');
  assert.equal(second.kind, 'study');
  await call(brain, '/api/study', { method: 'POST', body: { id: second.id, text: '{"ok":true}' } });
  assert.equal(await study, '{"ok":true}');
});

test('a study question waits for an assistant, times out plainly, and an empty or huge answer is refused', async t => {
  const { brain } = await openBrain(t);
  const waiting = call(brain, '/api/question?wait=5000');
  const asked = brain.askStudy({ prompt: 'Study', part: 1, of: 1 }, { timeoutMs: 5000 });
  const { body: question } = await waiting;
  assert.equal(question.kind, 'study');
  assert.equal((await call(brain, '/api/study', { method: 'POST', body: { id: question.id, text: '' } })).status, 400);
  const huge = await fetch(brain.url + '/api/study', {
    method: 'POST', headers: { authorization: 'Bearer ' + brain.token, 'content-type': 'application/json' },
    body: JSON.stringify({ id: question.id, text: 'x'.repeat(600_000) }),
  });
  assert.equal(huge.status, 413);
  await call(brain, '/api/study', { method: 'POST', body: { id: question.id, text: '{"done":1}' } });
  assert.equal(await asked, '{"done":1}');

  const late = brain.askStudy({ prompt: 'Study', part: 1, of: 1 }, { timeoutMs: 50 });
  await assert.rejects(late, error => error.code === 'STUDY_TIMEOUT' && /did not answer/.test(error.message));
});

test('the tool helper hands out a study question and sends back the answer with answer_study', async t => {
  const { brain, file } = await openBrain(t);
  const client = startHelperProcess(t, { file });
  await client.initialize();
  const listed = (await client.request('tools/list')).result.tools.map(tool => tool.name);
  assert.ok(listed.includes('answer_study'));
  const asked = brain.askStudy({ prompt: 'Study the Menu script.', part: 2, of: 3 }, { timeoutMs: 10_000 });
  const waited = (await client.request('tools/call', { name: 'wait_for_decision', arguments: { timeout_seconds: 5 } })).result;
  const shown = waited.content.map(part => part.text).join('\n');
  assert.match(shown, /Study the Menu script\./);
  assert.match(shown, /part 2 of 3/);
  assert.match(shown, /answer_study/);
  const id = waited.structuredContent.questionId;
  const sent = (await client.request('tools/call', { name: 'answer_study', arguments: { question_id: id, json: '{"features":[]}' } })).result;
  assert.equal(sent.isError, false);
  assert.equal(await asked, '{"features":[]}');
});
