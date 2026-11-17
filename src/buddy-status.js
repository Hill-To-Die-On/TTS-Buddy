// What a running Buddy tells the settings page (docs/settings-page.md, Status): whether it is running, whether it is
// attached to a table, which game and seats, and its recent console lines. start-buddy.cmd's Buddy writes it to
// status.json beside settings.json; the page only reads it. Lines are redacted before they are written, so the
// question page's token never reaches the file. Writes are atomic and at most a few a second.
import { mkdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { writeFileAtomic } from './game-memory.js';

export const statusPath = home => join(home, 'status.json');
export const statusSchema = 1;

// Hides tokens and keys in a console line: a token= value in an address, and a bearer header.
export const redact = line => String(line)
  .replace(/(token=)[^\s&"'<>]+/gi, '$1(hidden)')
  .replace(/(Bearer\s+)\S+/gi, '$1(hidden)');

const plain = line => redact(line).replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, '').slice(0, 400);

export function createStatus({ file, pid = process.pid, now = () => new Date(), maxLines = 80, delayMs = 250 }) {
  const state = { schema: statusSchema, pid, startedAt: now().toISOString(), updatedAt: null, state: 'starting', game: null, seats: null, player: null, study: null, lines: [] };
  let timer = null;
  let closed = false;
  const write = () => {
    timer = null;
    state.updatedAt = now().toISOString();
    try {
      mkdirSync(dirname(file), { recursive: true });
      writeFileAtomic(file, JSON.stringify(state, null, 1) + '\n');
    } catch {}
  };
  const soon = () => {
    if (closed) return;
    if (delayMs <= 0) return write();
    timer ??= setTimeout(write, delayMs);
    timer.unref?.();
  };
  return {
    // A console function that also keeps the line, redacted. The console still gets the whole line.
    wrap: fn => (...args) => {
      for (const part of String(args[0] ?? '').split('\n')) state.lines.push(plain(part));
      if (state.lines.length > maxLines) state.lines.splice(0, state.lines.length - maxLines);
      soon();
      return fn(...args);
    },
    set(patch) {
      Object.assign(state, patch);
      soon();
    },
    flush() {
      if (timer) clearTimeout(timer);
      write();
    },
    close() {
      if (closed) return;
      if (timer) clearTimeout(timer);
      state.state = 'stopped';
      write();
      closed = true;
    },
  };
}

const isAlive = pid => {
  try {
    process.kill(pid, 0);
    return true;
  } catch (failure) {
    return failure?.code === 'EPERM';
  }
};

// The last status, with running true only while the Buddy that wrote it is still running and has not stopped.
export function readStatus(file, { alive = isAlive } = {}) {
  let saved;
  try {
    saved = JSON.parse(readFileSync(file, 'utf8'));
  } catch {
    return { running: false, state: 'never', lines: [] };
  }
  if (!saved || typeof saved !== 'object' || saved.schema !== statusSchema) return { running: false, state: 'never', lines: [] };
  const running = Number.isInteger(saved.pid) && saved.state !== 'stopped' && alive(saved.pid);
  return {
    running,
    state: running || saved.state === 'stopped' ? String(saved.state) : 'ended',
    game: typeof saved.game === 'string' ? saved.game : null,
    seats: saved.seats && typeof saved.seats === 'object' ? saved.seats : null,
    player: typeof saved.player === 'string' ? saved.player : null,
    study: typeof saved.study === 'string' ? plain(saved.study) : null,
    startedAt: saved.startedAt ?? null,
    updatedAt: saved.updatedAt ?? null,
    lines: Array.isArray(saved.lines) ? saved.lines.map(plain) : [],
  };
}
