import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { runBuddy } from '../src/app.js';
import { createStatus, readStatus } from '../src/buddy-status.js';

// start-buddy.cmd --study needs no table: it goes straight to the study command, before anything else starts.
test('start-buddy --study-show answers at once, with no table and no player chosen', async t => {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-study-app-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const lines = [];
  const code = await runBuddy({ argv: ['--local', '--study-show', '1595192931'], memoryHome: home, log: line => lines.push(line), error: line => lines.push(line) });
  assert.equal(code, 0);
  assert.match(lines.join('\n'), /knows nothing about the table of Workshop 1595192931/);
});

test('the status file carries the study line for the settings page', t => {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-study-status-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const file = join(home, 'status.json');
  const status = createStatus({ file, delayMs: 0 });
  status.set({ state: 'attached', game: 'Imperial Assault', study: 'Study: scanned 17 November 2026; 40 features (10 use, 20 wrap, 10 own), 12 steps, drafted.' });
  assert.match(readStatus(file).study, /^Study: scanned/);
  status.close();
});
