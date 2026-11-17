import assert from 'node:assert/strict';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { JobRunner } from '../src/ui-jobs.js';
import { SettingsPage } from '../src/ui-server.js';
import { openTableMemory, saveTableInteraction } from '../src/mod-study/memory.js';

// The settings page's read-only "What Buddy knows about this table" (docs/mod-study.md, Where it's used).
async function openPage(t) {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-ui-study-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const page = await SettingsPage.open({
    port: 0, home, env: {}, measure: async () => ({ graphics: null }), listModels: async () => ({ models: [], problems: [] }),
    statusFile: join(home, 'status.json'), jobs: new JobRunner({ home, spawn: () => { throw Error('no jobs here'); }, tmp: home }),
  });
  t.after(() => page.close());
  const call = async path => {
    const response = await fetch(page.url + path, { headers: { authorization: `Bearer ${page.token}` } });
    return { status: response.status, json: await response.json() };
  };
  return { page, home, call };
}

const scan = workshopId => ({
  schema: 1, kind: 'mod-scan', workshopId, saveName: workshopId === '1595192931' ? 'Imperial Assault 3D' : 'Some Mod', scannedAt: '2026-11-17T09:00:00.000Z',
  source: { file: 'x.json', bytes: 10, sha256: 'aaaa' }, objects: { total: 3, scripted: 1, withXml: 0 },
  summary: { scripts: 103, scriptedObjects: 150, functions: 411, buttons: 71, tinyButtons: 2, colourChecks: 23, events: 123, xmlElements: 2473, xmlHandlers: 911, calls: {} },
  scripts: [{ id: 'global', owners: [], functions: [{ name: 'secretHelper', line: 1, endLine: 2 }], buttons: [], colourChecks: [], calls: [], events: [] }], xml: [],
});

test('each game shows what Buddy knows about its tables, and other studied mods are listed too, read-only', async t => {
  const { home, call } = await openPage(t);
  const before = await call('/api/games');
  assert.deepEqual(before.json.games.find(game => game.id === 'imperial-assault').tables, []);
  assert.ok(!existsSync(join(home, 'games', 'imperial-assault')), 'looking creates nothing');

  saveTableInteraction(openTableMemory({ home, workshopId: '1595192931' }), { scan: scan('1595192931'), missing: 'Scanned only.' });
  saveTableInteraction(openTableMemory({ home, workshopId: '42', saveName: 'Some Mod' }), { scan: scan('42'), missing: 'Scanned only.' });

  const { json } = await call('/api/games');
  const ia = json.games.find(game => game.id === 'imperial-assault');
  assert.equal(ia.tables.length, 1);
  assert.equal(ia.tables[0].workshopId, '1595192931');
  assert.equal(ia.tables[0].trust, 'drafted');
  assert.equal(ia.tables[0].scan.tinyButtons, 2);
  assert.match(ia.tables[0].line, /^Study: /);
  assert.ok(!JSON.stringify(json).includes('secretHelper'), 'the page gets a summary, not the scan');

  const { json: tables } = await call('/api/tables');
  assert.deepEqual(tables.tables.map(table => [table.game, table.workshopId]), [['imperial-assault', '1595192931'], ['workshop-42', '42']]);
});

test('the page script shows the table section and the study line, and offers no button that changes it', () => {
  const script = readFileSync(new URL('../src/ui/ui.js', import.meta.url), 'utf8');
  assert.match(script, /What Buddy knows about this table/);
  assert.match(script, /status\.study/);
  const section = script.slice(script.indexOf('function tableBox'), script.indexOf('function tableBox') + 2500);
  assert.ok(section.length > 100);
  assert.doesNotMatch(section, /api\([^)]*,\s*\{/, 'no change is sent from the table section');
});
