import { randomBytes, randomUUID, timingSafeEqual } from 'node:crypto';
import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { homedir } from 'node:os';
import { dirname, join, posix, win32 } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';

// The brain port (docs/desktop-assistants.md). Buddy holds its current question here for a desktop assistant: the
// same lettered question a local model is asked. Two routes answer it: the tool helper (src/brain-mcp.js) through
// the JSON API, and an assistant that can see the screen through the question page. The port listens on 127.0.0.1
// only, every request needs a random token created at start-up, and each question takes one answer.

export const defaultBrainPort = 39997;
const maxWaitMs = 55_000;
const defaultWaitMs = 25_000;
const connectedWithinMs = 60_000;
const maxBodyBytes = 8192;
// A mod-study answer is one long JSON reply (docs/mod-study.md), so its route takes more.
const maxStudyBytes = 512 * 1024;
const maxStudyText = 400_000;

// Where Buddy tells the tool helper its port and token: the user's local app data folder.
export function brainFilePath({ platform = process.platform, env = process.env } = {}) {
  if (env.TTS_BUDDY_BRAIN_FILE) return env.TTS_BUDDY_BRAIN_FILE;
  // TTS_BUDDY_HOME moves Buddy's whole folder, game memory included (src/game-memory.js).
  if (env.TTS_BUDDY_HOME) return (platform === 'win32' ? win32 : posix).join(env.TTS_BUDDY_HOME, 'brain.json');
  if (platform === 'win32') return win32.join(env.LOCALAPPDATA || win32.join(env.USERPROFILE || homedir(), 'AppData', 'Local'), 'TTS Buddy', 'brain.json');
  return posix.join(env.XDG_STATE_HOME || posix.join(env.HOME || homedir(), '.local', 'state'), 'tts-buddy', 'brain.json');
}

export function readConnection(file = brainFilePath()) {
  try {
    const saved = JSON.parse(readFileSync(file, 'utf8'));
    if (typeof saved?.url !== 'string' || typeof saved.token !== 'string' || !Number.isInteger(saved.port)) return null;
    if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(saved.url)) return null;
    return saved;
  } catch {
    return null;
  }
}

const plainLine = (value, max) => String(value ?? '').replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max);

const escapeHtml = value => String(value).replace(/[&<>"']/g, character => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
}[character]));

const letterList = letters => letters.length < 2 ? letters.join('') : letters.slice(0, -1).join(', ') + ' or ' + letters.at(-1);

function assistantError(code, pauseMessage) {
  return Object.assign(Error(pauseMessage), { code, pauseMessage });
}

const seconds = ms => {
  const value = ms / 1000;
  return `${Number.isInteger(value) ? value : Number(value.toFixed(2))} ${value === 1 ? 'second' : 'seconds'}`;
};

// The question page: the question and one large button per letter. It has no scripts at all; it refreshes by
// asking the port again, and the port holds that request until the question changes.
export function questionPage({ question, token, game, notice }) {
  const after = encodeURIComponent(question?.id ?? 'none');
  const refresh = `/?token=${encodeURIComponent(token)}&after=${after}`;
  const body = question
    ? `<h1>Buddy's decision${game ? ' in ' + escapeHtml(game) : ''}</h1>
<p class="hint">Choose one letter. Buddy checks it and makes the move.</p>
<pre class="question">${escapeHtml(question.prompt)}</pre>
<form method="post" action="/answer">
<input type="hidden" name="token" value="${escapeHtml(token)}">
<input type="hidden" name="id" value="${escapeHtml(question.id)}">
<div class="letters">
${question.letters.map(letter => `<button type="submit" name="letter" value="${escapeHtml(letter)}">${escapeHtml(letter)}</button>`).join('\n')}
</div>
</form>`
    : `<h1>Buddy has no decision waiting</h1>
<p class="hint">This page shows Buddy's next decision by itself.${game ? ' Game: ' + escapeHtml(game) + '.' : ''}</p>`;
  return `<!doctype html>
<html lang="en-GB">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="refresh" content="1;url=${escapeHtml(refresh)}">
<title>TTS Buddy: ${question ? 'choose a move' : 'waiting'}</title>
<style>
body { font-family: system-ui, sans-serif; margin: 2rem; background: #fdfdfb; color: #1c1c1c; }
.notice { padding: 0.75rem 1rem; background: #fff3cd; border: 1px solid #c9a227; }
.hint { color: #444; }
.question { white-space: pre-wrap; font-size: 1.15rem; background: #f1f1ec; padding: 1rem; border-radius: 6px; }
.letters { display: flex; flex-wrap: wrap; gap: 1rem; margin-top: 1.5rem; }
button { font-size: 2.5rem; min-width: 6rem; min-height: 6rem; border-radius: 10px; border: 2px solid #1c1c1c; background: #fff; cursor: pointer; }
button:hover, button:focus { background: #e3ecff; }
</style>
</head>
<body>
${notice ? `<p class="notice">${escapeHtml(notice)}</p>\n` : ''}${body}
</body>
</html>
`;
}

const pageHeaders = {
  'content-type': 'text/html; charset=utf-8',
  'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
  'x-frame-options': 'DENY',
  'cache-control': 'no-store',
  'referrer-policy': 'no-referrer',
  'x-content-type-options': 'nosniff',
};

export class BrainPort {
  // Opens the port on 127.0.0.1, falling back to a free port if the usual one is taken, and writes the
  // connection file. onReason receives an assistant's optional one-line public reason.
  static async open({ port = defaultBrainPort, file = brainFilePath(), onReason = () => {}, pageWaitMs = 20_000 } = {}) {
    const brain = new BrainPort({ file, onReason, pageWaitMs });
    await brain.listen(port);
    return brain;
  }

  constructor({ file, onReason, pageWaitMs }) {
    this.file = file;
    this.onReason = onReason;
    this.pageWaitMs = pageWaitMs;
    this.token = randomBytes(32).toString('base64url');
    this.current = null;
    // A chat question for the table chat (docs/table-chat.md, Voices): beside the move question, never replacing it.
    this.chat = null;
    // A mod-study question (docs/mod-study.md): a long prompt that takes one long JSON answer. It is handed out only
    // when no move or chat question is waiting.
    this.study = null;
    this.answered = new Set();
    this.waiters = new Set();
    this.lastSeen = 0;
    this.game = null;
    this.closed = false;
    this.server = createServer((request, response) => {
      this.handle(request, response).catch(() => {
        if (!response.headersSent) this.send(response, 500, { ok: false, error: 'Buddy could not handle that request.' });
      });
    });
  }

  listen(port) {
    const attempt = value => new Promise((resolve, reject) => {
      const failed = error => {
        this.server.off('listening', done);
        reject(error);
      };
      const done = () => {
        this.server.off('error', failed);
        resolve();
      };
      this.server.once('error', failed);
      this.server.once('listening', done);
      this.server.listen(value, '127.0.0.1');
    });
    return attempt(port).catch(error => {
      if (error.code !== 'EADDRINUSE' || port === 0) throw error;
      return attempt(0);
    }).then(() => this.writeConnection());
  }

  get address() {
    return this.server.address();
  }

  get port() {
    return this.address.port;
  }

  get url() {
    return `http://127.0.0.1:${this.port}`;
  }

  get pageUrl() {
    return `${this.url}/?token=${this.token}`;
  }

  writeConnection() {
    mkdirSync(dirname(this.file), { recursive: true });
    const temporary = this.file + '.' + process.pid + '.tmp';
    writeFileSync(temporary, JSON.stringify({
      version: 1, url: this.url, port: this.port, token: this.token, pid: process.pid, startedAt: new Date().toISOString(),
    }, null, 2) + '\n', { encoding: 'utf8', mode: 0o600 });
    renameSync(temporary, this.file);
  }

  setGame(game) {
    this.game = game;
  }

  // An assistant counts as connected while it waits on the port, or for a minute after its last request.
  connected(withinMs = connectedWithinMs) {
    return this.waiters.size > 0 || (this.lastSeen > 0 && Date.now() - this.lastSeen <= withinMs);
  }

  async waitForConnection({ stopped = () => false, everyMs = 500 } = {}) {
    while (!stopped() && !this.closed) {
      if (this.connected()) return true;
      await delay(everyMs);
    }
    return false;
  }

  // Publishes a question and resolves to the assistant's letter. A timeout, an invalid answer or a closed port
  // rejects with a pauseMessage, so the session pauses as it does for an invalid local-model reply.
  ask({ prompt, letters, name }, { timeoutMs = 60_000 } = {}) {
    if (this.closed) return Promise.reject(assistantError('ASSISTANT_CLOSED', 'Buddy paused because its connection for the desktop assistant has closed.'));
    if (!Array.isArray(letters) || !letters.length || !letters.every(letter => /^[A-Z]$/.test(letter))) {
      return Promise.reject(Error('Invalid question'));
    }
    this.end(assistantError('ASSISTANT_REPLACED', 'Buddy paused because a newer decision replaced the one the desktop assistant was answering.'));
    return new Promise((resolve, reject) => {
      const id = randomUUID();
      const timer = setTimeout(() => this.end(assistantError('ASSISTANT_TIMEOUT',
        `Buddy paused because the desktop assistant did not answer within ${seconds(timeoutMs)}. ` +
        'Check that it is still connected, then type resume, or type baseline to carry on with the rules-based player.')), timeoutMs);
      this.current = { id, prompt: String(prompt), letters: [...letters], name: String(name ?? 'buddy_turn'), resolve, reject, timer };
      this.wake();
    });
  }

  // A chat question: resolves to the assistant's line of text. It never touches the move question, the move question
  // is always handed out first, and an unanswered or replaced chat question is dropped without a pause.
  askChat({ prompt }, { timeoutMs = 20_000 } = {}) {
    if (this.closed) return Promise.reject(Object.assign(Error('Chat closed'), { code: 'CHAT_CLOSED' }));
    this.endChat('CHAT_REPLACED');
    return new Promise((resolve, reject) => {
      const id = randomUUID();
      const timer = setTimeout(() => this.endChat('CHAT_TIMEOUT'), timeoutMs);
      this.chat = { id, prompt: String(prompt), resolve, reject, timer };
      this.wake();
    });
  }
  endChat(code) {
    const open = this.chat;
    if (!open) return;
    clearTimeout(open.timer);
    this.chat = null;
    this.remember(open.id);
    open.reject(Object.assign(Error('Chat question dropped'), { code }));
    this.wake();
  }
  answerChat({ id, text }) {
    const open = this.chat;
    if (typeof id !== 'string' || !open || open.id !== id) return [409, 'That chat question is not the one Buddy is waiting for.'];
    const line = plainLine(text, 400);
    if (!line || line.length > 200) return [400, 'Say one or two short sentences, at most 200 characters.'];
    clearTimeout(open.timer);
    this.chat = null;
    this.remember(id);
    open.resolve(line);
    this.wake();
    return [200, null];
  }

  // A mod-study question: resolves to the assistant's reply text, which the study then checks.
  askStudy({ prompt, part = 1, of = 1 }, { timeoutMs = 15 * 60_000 } = {}) {
    if (this.closed) return Promise.reject(Object.assign(Error('Buddy closed its connection for the desktop assistant.'), { code: 'STUDY_CLOSED' }));
    this.endStudy(Object.assign(Error('A newer study question replaced this one.'), { code: 'STUDY_REPLACED' }));
    return new Promise((resolve, reject) => {
      const id = randomUUID();
      const timer = setTimeout(() => this.endStudy(Object.assign(Error(
        `The desktop assistant did not answer the study question within ${seconds(timeoutMs)}.`), { code: 'STUDY_TIMEOUT' })), timeoutMs);
      this.study = { id, prompt: String(prompt), part, of, resolve, reject, timer };
      this.wake();
    });
  }
  endStudy(error) {
    const open = this.study;
    if (!open) return;
    clearTimeout(open.timer);
    this.study = null;
    this.remember(open.id);
    open.reject(error);
    this.wake();
  }
  answerStudy({ id, text }) {
    const open = this.study;
    if (typeof id !== 'string' || !open || open.id !== id) return [409, 'That study question is not the one Buddy is waiting for.'];
    if (typeof text !== 'string' || !text.trim()) return [400, 'Send the study answer as JSON text.'];
    if (text.length > maxStudyText) return [413, 'That study answer is too long.'];
    clearTimeout(open.timer);
    this.study = null;
    this.remember(id);
    open.resolve(text);
    this.wake();
    return [200, null];
  }

  // Ends the open question, if any, with an error (or quietly with none).
  end(error) {
    const open = this.current;
    if (!open) return;
    clearTimeout(open.timer);
    this.current = null;
    this.remember(open.id);
    if (error) open.reject(error);
    this.wake();
  }

  remember(id) {
    this.answered.add(id);
    if (this.answered.size > 500) this.answered.delete(this.answered.values().next().value);
  }

  wake() {
    for (const waiter of [...this.waiters]) waiter();
  }

  // Waits until the question differs from the one given, until ms have passed, or until the asker goes away.
  // With chat, a chat question arriving also ends the wait (the tool helper's long poll; the page shows moves only).
  changed(fromId, ms, response, { chat = false } = {}) {
    if ((this.current?.id ?? 'none') !== fromId || ms <= 0 || (chat && (this.chat || this.study))) return Promise.resolve();
    return new Promise(resolve => {
      const finish = () => {
        clearTimeout(timer);
        this.waiters.delete(check);
        resolve();
      };
      const check = () => {
        if ((this.current?.id ?? 'none') !== fromId || this.closed || (chat && (this.chat || this.study))) finish();
      };
      const timer = setTimeout(finish, ms);
      this.waiters.add(check);
      response?.once('close', finish);
    });
  }

  // Checks one answer. Returns [status, message]; a 200 resolves the question.
  answer({ id, letter, reason }) {
    const open = this.current;
    if (typeof id !== 'string' || !open || open.id !== id) {
      if (typeof id === 'string' && this.answered.has(id)) return [409, 'That question was already answered or has closed. Wait for the next one.'];
      return [409, 'That question is not the one Buddy is waiting for. Wait for the next one.'];
    }
    if (typeof letter !== 'string' || !open.letters.includes(letter)) {
      this.end(assistantError('ASSISTANT_INVALID',
        "Buddy paused because the desktop assistant's answer was not one of the moves on offer. " +
        'Type resume to ask it again, or baseline to carry on with the rules-based player.'));
      return [400, `That letter was not offered. The choices were ${letterList(open.letters)}. Buddy has paused.`];
    }
    clearTimeout(open.timer);
    this.current = null;
    this.remember(id);
    const line = plainLine(reason, 200);
    if (line) this.onReason(line);
    open.resolve(letter);
    this.wake();
    return [200, null];
  }

  authorised(request, url, form) {
    const header = /^Bearer (.+)$/.exec(request.headers.authorization ?? '')?.[1];
    const given = header ?? form?.get('token') ?? url.searchParams.get('token') ?? '';
    const expected = Buffer.from(this.token);
    const actual = Buffer.from(given);
    const ok = actual.length === expected.length && timingSafeEqual(actual, expected);
    if (ok) this.lastSeen = Date.now();
    return ok;
  }

  send(response, status, body, headers = {}) {
    response.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', ...headers });
    response.end(JSON.stringify(body));
  }

  page(response, status, options) {
    response.writeHead(status, pageHeaders);
    response.end(questionPage({ token: this.token, game: this.game, ...options }));
  }

  async readBody(request, limit = maxBodyBytes) {
    let size = 0;
    const chunks = [];
    for await (const chunk of request) {
      size += chunk.length;
      if (size > limit) throw Object.assign(Error('too large'), { status: 413 });
      chunks.push(chunk);
    }
    return Buffer.concat(chunks).toString('utf8');
  }

  async handle(request, response) {
    // Only the loopback address may be named as the host, which stops a web page reaching the port by a
    // site name that points here. A browser's Origin, when sent, must be this port too.
    const hosts = [`127.0.0.1:${this.port}`, `localhost:${this.port}`];
    if (!hosts.includes(request.headers.host ?? '')) return this.send(response, 421, { ok: false, error: 'Wrong host.' });
    const origin = request.headers.origin;
    if (origin && origin !== 'null' && !hosts.map(host => 'http://' + host).includes(origin)) {
      return this.send(response, 403, { ok: false, error: 'Wrong origin.' });
    }
    const url = new URL(request.url, this.url);
    const route = `${request.method} ${url.pathname}`;

    if (route === 'GET /') {
      if (!this.authorised(request, url)) return this.page(response, 403, { question: null, notice: 'Wrong or missing token. Open the address Buddy printed.' });
      await this.changed(url.searchParams.get('after') ?? '', url.searchParams.has('after') ? this.pageWaitMs : 0, response);
      if (response.destroyed) return undefined;
      return this.page(response, 200, { question: this.current });
    }

    if (route === 'POST /answer') {
      let form;
      try {
        form = new URLSearchParams(await this.readBody(request));
      } catch (error) {
        return this.page(response, error.status ?? 400, { question: this.current, notice: 'Buddy could not read that answer.' });
      }
      if (!this.authorised(request, url, form)) return this.page(response, 403, { question: null, notice: 'Wrong or missing token. Open the address Buddy printed.' });
      const id = form.get('id');
      const [status, message] = this.answer({ id, letter: form.get('letter') });
      if (status === 200) {
        response.writeHead(303, { location: `/?token=${encodeURIComponent(this.token)}&after=${encodeURIComponent(id)}`, 'cache-control': 'no-store' });
        return response.end();
      }
      return this.page(response, status, { question: this.current, notice: message });
    }

    if (!url.pathname.startsWith('/api/')) return this.send(response, 404, { ok: false, error: 'Not found.' });
    if (!this.authorised(request, url)) return this.send(response, 403, { ok: false, error: 'Wrong or missing token.' });

    if (route === 'GET /api/status') {
      return this.send(response, 200, { ok: true, game: this.game, waiting: Boolean(this.current), questionId: this.current?.id ?? null, study: Boolean(this.study) });
    }

    if (route === 'GET /api/question') {
      const wait = Math.min(Math.max(Number(url.searchParams.get('wait') ?? defaultWaitMs) || 0, 0), maxWaitMs);
      if (!this.current && !this.chat && !this.study && wait > 0) {
        await this.changed('none', wait, response, { chat: true });
        if (response.destroyed) return undefined;
      }
      const open = this.current;
      if (!open && this.chat) return this.send(response, 200, { waiting: true, kind: 'chat', id: this.chat.id, prompt: this.chat.prompt, game: this.game });
      if (!open && this.study) {
        const { id, prompt, part, of } = this.study;
        return this.send(response, 200, { waiting: true, kind: 'study', id, prompt, part, of, game: this.game });
      }
      return this.send(response, 200, open
        ? { waiting: true, id: open.id, prompt: open.prompt, letters: open.letters, name: open.name, game: this.game }
        : { waiting: false });
    }

    if (route === 'POST /api/answer') {
      let body;
      try {
        body = JSON.parse(await this.readBody(request));
      } catch (error) {
        return this.send(response, error.status ?? 400, { ok: false, error: 'Send JSON with id and letter.' });
      }
      const [status, message] = this.answer({ id: body?.id, letter: body?.letter, reason: body?.reason });
      return status === 200
        ? this.send(response, 200, { ok: true, letter: body.letter })
        : this.send(response, status, { ok: false, error: message });
    }

    if (route === 'POST /api/chat') {
      let body;
      try {
        body = JSON.parse(await this.readBody(request));
      } catch (error) {
        return this.send(response, error.status ?? 400, { ok: false, error: 'Send JSON with id and text.' });
      }
      const [status, message] = this.answerChat({ id: body?.id, text: body?.text });
      return status === 200 ? this.send(response, 200, { ok: true }) : this.send(response, status, { ok: false, error: message });
    }
    if (route === 'POST /api/study') {
      let body;
      try {
        body = JSON.parse(await this.readBody(request, maxStudyBytes));
      } catch (error) {
        return this.send(response, error.status ?? 400, { ok: false, error: error.status === 413 ? 'That study answer is too long.' : 'Send JSON with id and text.' });
      }
      const [status, message] = this.answerStudy({ id: body?.id, text: body?.text });
      return status === 200 ? this.send(response, 200, { ok: true }) : this.send(response, status, { ok: false, error: message });
    }
    return this.send(response, 404, { ok: false, error: 'Not found.' });
  }

  // Closes the port, ends any open question and removes the connection file if it is still this Buddy's.
  close() {
    if (this.closed) return Promise.resolve();
    this.closed = true;
    this.end(assistantError('ASSISTANT_CLOSED', 'Buddy paused because its connection for the desktop assistant has closed.'));
    this.endChat('CHAT_CLOSED');
    this.endStudy(Object.assign(Error('Buddy closed its connection for the desktop assistant.'), { code: 'STUDY_CLOSED' }));
    this.wake();
    if (readConnection(this.file)?.token === this.token) rmSync(this.file, { force: true });
    return new Promise(resolve => {
      this.server.close(() => resolve());
      this.server.closeAllConnections?.();
    });
  }
}
