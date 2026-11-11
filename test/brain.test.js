import assert from 'node:assert/strict';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { request as httpRequest } from 'node:http';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { BrainPort, brainFilePath, readConnection } from '../src/brain.js';

// The brain port (docs/desktop-assistants.md): a localhost-only listener holding Buddy's current question for a
// desktop assistant. Tests use a free port and a temporary connection file; nothing outside this PC is contacted.
async function openBrain(t, options = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-brain-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const file = join(dir, 'brain.json');
  const brain = await BrainPort.open({ port: 0, file, ...options });
  t.after(() => brain.close());
  return { brain, file, dir };
}

const question = { prompt: 'Pick a card for your Rouleur.\nA: 4\nB: 7', letters: ['A', 'B'], name: 'flamme_rouge_turn' };

function call(brain, path, { token = brain.token, method = 'GET', body, headers = {} } = {}) {
  return fetch(brain.url + path, {
    method,
    headers: {
      ...(token && { authorization: 'Bearer ' + token }),
      ...(body && { 'content-type': 'application/json' }),
      ...headers,
    },
    body: body && JSON.stringify(body),
    redirect: 'manual',
  });
}

// A raw request, for headers fetch won't let a caller set (Host and Origin).
function raw(brain, path, { method = 'GET', headers = {}, body } = {}) {
  return new Promise((resolve, reject) => {
    const sent = httpRequest({ host: '127.0.0.1', port: brain.port, path, method, headers }, response => {
      response.resume();
      response.on('end', () => resolve(response.statusCode));
    });
    sent.on('error', reject);
    sent.end(body);
  });
}

async function json(response) {
  return { status: response.status, body: await response.json() };
}

const answer = (brain, id, letter, extra = {}) => call(brain, '/api/answer', { method: 'POST', body: { id, letter, ...extra } }).then(json);
const current = async brain => (await json(await call(brain, '/api/question?wait=0'))).body;

test('the brain port listens on 127.0.0.1 only and falls back to a free port when 39997 is taken', async t => {
  const blocker = createServer();
  await new Promise(resolve => blocker.listen(0, '127.0.0.1', resolve));
  t.after(() => blocker.close());
  const taken = blocker.address().port;
  const { brain } = await openBrain(t, { port: taken });
  assert.notEqual(brain.port, taken);
  assert.equal(brain.address.address, '127.0.0.1');
  assert.equal(brain.url, `http://127.0.0.1:${brain.port}`);
  assert.match(brain.token, /^[A-Za-z0-9_-]{40,}$/, 'a long random token');
});

test('Buddy writes a connection file when the port opens and removes it when it closes', async t => {
  const { brain, file } = await openBrain(t);
  const saved = JSON.parse(readFileSync(file, 'utf8'));
  assert.deepEqual({ url: saved.url, port: saved.port, token: saved.token }, { url: brain.url, port: brain.port, token: brain.token });
  assert.deepEqual(readConnection(file), saved);
  await brain.close();
  assert.equal(existsSync(file), false);
  assert.equal(readConnection(file), null);
});

test('a newer Buddy\'s connection file is left alone when an older one closes', async t => {
  const { brain, file } = await openBrain(t);
  const newer = await BrainPort.open({ port: 0, file });
  t.after(() => newer.close());
  await brain.close();
  assert.equal(readConnection(file).token, newer.token);
});

test('the connection file lives in the user\'s local app data folder', () => {
  assert.equal(brainFilePath({ platform: 'win32', env: { LOCALAPPDATA: 'C:\\Users\\p\\AppData\\Local' } }), 'C:\\Users\\p\\AppData\\Local\\TTS Buddy\\brain.json');
  assert.equal(brainFilePath({ platform: 'linux', env: { HOME: '/home/p' } }), '/home/p/.local/state/tts-buddy/brain.json');
  assert.equal(brainFilePath({ platform: 'win32', env: { TTS_BUDDY_BRAIN_FILE: 'X:\\test\\brain.json' } }), 'X:\\test\\brain.json');
  assert.equal(brainFilePath({ platform: 'win32', env: { TTS_BUDDY_HOME: 'D:\\Buddy', LOCALAPPDATA: 'C:\\x' } }), 'D:\\Buddy\\brain.json', 'the connection file moves with the memory home');
  assert.equal(brainFilePath({ platform: 'linux', env: { TTS_BUDDY_HOME: '/srv/buddy' } }), '/srv/buddy/brain.json');
});

test('every request needs the token, and only the loopback address is accepted as the host', async t => {
  const { brain } = await openBrain(t);
  assert.equal((await call(brain, '/api/status', { token: null })).status, 403);
  assert.equal((await call(brain, '/api/status', { token: 'wrong' })).status, 403);
  assert.equal((await call(brain, '/api/status', { token: brain.token.slice(0, -1) + 'x' })).status, 403);
  assert.equal((await call(brain, '/?token=wrong', { token: null })).status, 403);
  const ok = await json(await call(brain, '/api/status'));
  assert.equal(ok.status, 200);
  assert.equal(ok.body.waiting, false);
  const auth = { authorization: 'Bearer ' + brain.token };
  assert.equal(await raw(brain, '/api/status', { headers: { ...auth, host: 'attacker.example' } }), 421, 'a page on another site name is refused');
  assert.equal(await raw(brain, '/api/status', { headers: { ...auth, host: 'localhost:' + brain.port } }), 200);
  assert.equal(await raw(brain, '/api/answer', { method: 'POST', headers: { ...auth, origin: 'https://attacker.example', 'content-type': 'application/json' }, body: '{}' }), 403);
});

test('one answer per question: only an offered letter, never a stale question or a second answer', async t => {
  const { brain } = await openBrain(t);
  const first = brain.ask(question, { timeoutMs: 5000 });
  const asked = await current(brain);
  assert.deepEqual({ ...asked, id: undefined }, { waiting: true, id: undefined, prompt: question.prompt, letters: ['A', 'B'], name: 'flamme_rouge_turn', game: null });
  assert.equal((await answer(brain, 'not-this-one', 'A')).status, 409);
  assert.equal((await call(brain, '/api/answer', { method: 'POST', token: 'wrong', body: { id: asked.id, letter: 'A' } })).status, 403);
  assert.deepEqual(await answer(brain, asked.id, 'B'), { status: 200, body: { ok: true, letter: 'B' } });
  assert.equal(await first, 'B');
  const again = await answer(brain, asked.id, 'A');
  assert.equal(again.status, 409);
  assert.match(again.body.error, /already answered/);

  const second = assert.rejects(brain.ask(question, { timeoutMs: 5000 }),
    error => error.code === 'ASSISTANT_INVALID' && /not one of the moves on offer/.test(error.pauseMessage));
  const next = await current(brain);
  assert.notEqual(next.id, asked.id);
  const wrong = await answer(brain, next.id, 'C');
  assert.equal(wrong.status, 400);
  assert.match(wrong.body.error, /A or B/);
  await second;
  assert.equal((await answer(brain, next.id, 'A')).status, 409, 'an invalid answer ends that question');
  assert.equal((await current(brain)).waiting, false);
});

test('an unanswered question times out with a reason to pause, and a late answer is refused', async t => {
  const { brain } = await openBrain(t);
  const rejected = assert.rejects(brain.ask(question, { timeoutMs: 60 }), error => error.code === 'ASSISTANT_TIMEOUT' &&
    error.pauseMessage === 'Buddy paused because the desktop assistant did not answer within 0.06 seconds. ' +
      'Check that it is still connected, then type resume, or type baseline to carry on with the rules-based player.');
  const asked = await current(brain);
  await rejected;
  assert.equal((await answer(brain, asked.id, 'A')).status, 409);
});

test('waiting for a question blocks until one is asked, or says nothing is waiting', async t => {
  const { brain } = await openBrain(t);
  const started = Date.now();
  assert.deepEqual((await json(await call(brain, '/api/question?wait=80'))).body, { waiting: false });
  assert.ok(Date.now() - started >= 70);

  const waiting = call(brain, '/api/question?wait=5000').then(json);
  await new Promise(resolve => setTimeout(resolve, 30));
  assert.equal(brain.connected(), true, 'an assistant waiting on the port counts as connected');
  const asked = brain.ask(question, { timeoutMs: 5000 });
  const { body } = await waiting;
  assert.equal(body.waiting, true);
  assert.equal(body.prompt, question.prompt);
  await answer(brain, body.id, 'A');
  assert.equal(await asked, 'A');
});

test('Buddy can tell whether an assistant has connected, and wait for one', async t => {
  const { brain } = await openBrain(t);
  assert.equal(brain.connected(), false);
  let stopped = false;
  const wait = brain.waitForConnection({ stopped: () => stopped, everyMs: 10 });
  await call(brain, '/api/status');
  assert.equal(await wait, true);
  assert.equal(brain.connected(), true);

  const { brain: idle } = await openBrain(t);
  const never = idle.waitForConnection({ stopped: () => stopped, everyMs: 10 });
  stopped = true;
  assert.equal(await never, false);
});

test('the public reason is passed on as one plain line', async t => {
  const reasons = [];
  const { brain } = await openBrain(t, { onReason: reason => reasons.push(reason) });
  const pending = brain.ask(question, { timeoutMs: 5000 });
  await answer(brain, (await current(brain)).id, 'A', { reason: 'Saving the sprint\ncard\u0007 for later.' + ' x'.repeat(200) });
  await pending;
  assert.equal(reasons.length, 1);
  assert.match(reasons[0], /^Saving the sprint card for later\. x/);
  assert.ok(reasons[0].length <= 200);
});

test('the question page shows the question and one large button per letter, escaped, with no scripts', async t => {
  const { brain } = await openBrain(t);
  brain.setGame('Flamme Rouge');
  const tricky = { prompt: 'Pick <script>alert("x")</script> & go', letters: ['A', 'B', 'C'], name: 'flamme_rouge_turn' };
  const pending = brain.ask(tricky, { timeoutMs: 5000 });
  const response = await call(brain, `/?token=${brain.token}`, { token: null });
  assert.equal(response.status, 200);
  assert.match(response.headers.get('content-type'), /^text\/html; charset=utf-8/);
  assert.match(response.headers.get('content-security-policy'), /default-src 'none'/);
  assert.doesNotMatch(response.headers.get('content-security-policy'), /script-src/);
  const page = await response.text();
  assert.doesNotMatch(page, /<script/i);
  assert.match(page, /Pick &lt;script&gt;alert\(&quot;x&quot;\)&lt;\/script&gt; &amp; go/);
  assert.deepEqual([...page.matchAll(/<button[^>]*name="letter" value="([A-Z])"/g)].map(match => match[1]), ['A', 'B', 'C']);
  assert.match(page, /<meta http-equiv="refresh"/);
  assert.match(page, /Flamme Rouge/);

  const id = /name="id" value="([^"]+)"/.exec(page)[1];
  const form = new URLSearchParams({ token: brain.token, id, letter: 'C' });
  const clicked = await fetch(brain.url + '/answer', {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' }, body: form.toString(), redirect: 'manual',
  });
  assert.equal(clicked.status, 303);
  assert.equal(await pending, 'C');
  const after = await (await call(brain, clicked.headers.get('location'), { token: null })).text();
  assert.match(after, /Buddy has no decision waiting/);
  assert.doesNotMatch(after, /name="letter"/);
});

test('the page refreshes when the question changes and not before', async t => {
  const { brain } = await openBrain(t, { pageWaitMs: 3000 });
  const blank = await (await call(brain, `/?token=${brain.token}`, { token: null })).text();
  const next = /http-equiv="refresh" content="1;url=([^"]+)"/.exec(blank)[1].replaceAll('&amp;', '&');
  const started = Date.now();
  const refreshed = call(brain, next, { token: null }).then(response => response.text());
  await new Promise(resolve => setTimeout(resolve, 60));
  const pending = brain.ask(question, { timeoutMs: 5000 });
  const page = await refreshed;
  assert.ok(Date.now() - started < 2000, 'the held refresh returned as soon as the question arrived');
  assert.match(page, /Pick a card for your Rouleur/);
  brain.close();
  await assert.rejects(pending, error => error.code === 'ASSISTANT_CLOSED');
});
