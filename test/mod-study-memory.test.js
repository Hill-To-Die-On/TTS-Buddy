import assert from 'node:assert/strict';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { GameMemory } from '../src/game-memory.js';
import { packFor } from '../src/game-packs.js';
import {
  checklistOf, describeTableInteraction, featureFor, flowOf, forgetTableInteraction, gameForWorkshop, guidanceFor, loadTableInteraction, notebookFor,
  readTableInteraction, saveTableInteraction, studyLine, tableInteractionView,
} from '../src/mod-study/memory.js';

// The table interaction part of a game's memory (docs/mod-study.md, docs/game-memory.md): the scan and the study,
// drafted, with its source and date, one part per Workshop ID in the game's folder.
function tempHome(t) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-study-memory-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}
const at = iso => () => new Date(iso);
const scan = (extra = {}) => ({
  schema: 1, kind: 'mod-scan', workshopId: '1595192931', saveName: 'Imperial Assault 3D', scannedAt: '2026-11-17T09:00:00.000Z',
  source: { file: 'x.json', bytes: 10, sha256: 'aaaa' }, objects: { total: 3, scripted: 1, withXml: 0 },
  summary: { scripts: 2, scriptedObjects: 1, functions: 4, buttons: 3, tinyButtons: 1, colourChecks: 1, events: 1, xmlElements: 0, xmlHandlers: 0, calls: {} },
  scripts: [], xml: [], ...extra,
});
const study = {
  schema: 1, workshopId: '1595192931', writtenAt: '2026-11-17T10:00:00.000Z', model: { kind: 'assistant', label: 'desktop assistant' }, chunks: 2,
  features: [
    { name: 'Expansions menu Done', control: 'Done on the Menu', colour: 'any', does: 'Lays out the cards.', reads: '', writes: '', call: '', traps: [], decision: 'wrap', why: '' },
    { name: 'Spawn', control: 'Grey card button', colour: 'not White', does: 'Spawns figures.', reads: '', writes: '', call: '', traps: [], decision: 'use', why: '' },
  ],
  playFlow: [{ step: 1, who: 'Black', control: 'Done', modDoes: 'Lays out.', tableAfter: 'Decks out.', byHand: '', oddities: ['Tiny toggles'] }],
  checklist: [{ n: 1, afterStep: 1, tableHas: 'Story deck at its place.', modHasDone: 'Destroyed the bags.', buddyPressed: 'Done.' }],
};

test('a Workshop ID belongs to a known game, or to a game of its own', () => {
  assert.deepEqual(gameForWorkshop('1595192931'), { game: 'imperial-assault', title: 'Imperial Assault' });
  assert.deepEqual(gameForWorkshop('3455832020'), { game: 'horrified', title: 'Horrified' });
  assert.deepEqual(gameForWorkshop('1203556563'), { game: 'flamme-rouge', title: 'Flamme Rouge' });
  assert.deepEqual(gameForWorkshop('42', { saveName: 'Some Mod' }), { game: 'workshop-42', title: 'Some Mod' });
  assert.deepEqual(gameForWorkshop('42'), { game: 'workshop-42', title: 'Workshop 42' });
});

test('the scan and the study are kept as one drafted part per Workshop ID, beside the profile and rule sheet', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack: packFor('imperial-assault', 'Imperial Assault'), now: at('2026-11-17T11:00:00Z') });
  const part = saveTableInteraction(memory, { scan: scan(), study });
  assert.equal(part.id, 'table-1595192931');
  assert.equal(part.kind, 'table-interaction');
  assert.equal(part.trust, 'drafted');
  assert.equal(part.source, 'learned');
  assert.match(part.title, /Table interaction/);
  assert.match(part.basis, /cached save/);
  assert.match(part.basis, /desktop assistant/);
  assert.ok(existsSync(join(memory.folder, 'table-1595192931.json')));

  // Read back from a fresh open, and through the read-only helper.
  const again = GameMemory.open({ home, pack: packFor('imperial-assault', 'Imperial Assault') });
  const loaded = loadTableInteraction(again, '1595192931');
  assert.equal(loaded.trust, 'drafted');
  assert.equal(loaded.study.features.length, 2);
  assert.equal(readTableInteraction({ home, workshopId: '1595192931' }).scan.saveName, 'Imperial Assault 3D');
  assert.equal(readTableInteraction({ home, workshopId: '999' }), null);
  assert.ok(!existsSync(join(home, 'games', 'workshop-999')), 'reading never creates a folder');

  // The helpers the table agents use.
  assert.equal(featureFor(loaded, 'spawn').decision, 'use');
  assert.equal(featureFor(loaded, 'nothing'), null);
  assert.equal(flowOf(loaded).length, 1);
  assert.equal(checklistOf(loaded)[0].buddyPressed, 'Done.');
});

test('a scan with no study says what is missing, and a re-scan of the same save keeps the study', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack: packFor('imperial-assault', 'Imperial Assault') });
  saveTableInteraction(memory, { scan: scan(), study: null, missing: 'No desktop assistant connected and no strong local model is loaded.' });
  let loaded = loadTableInteraction(memory, '1595192931');
  assert.equal(loaded.study, null);
  assert.match(loaded.missing, /desktop assistant/);
  assert.match(loaded.part.basis, /No study yet/);

  saveTableInteraction(memory, { scan: scan(), study });
  saveTableInteraction(memory, { scan: scan({ scannedAt: '2026-11-18T09:00:00.000Z' }), keepStudy: true });
  loaded = loadTableInteraction(memory, '1595192931');
  assert.equal(loaded.study.features.length, 2, 'same save, so the study stays');

  saveTableInteraction(memory, { scan: scan({ source: { file: 'x.json', bytes: 11, sha256: 'bbbb' } }), keepStudy: true });
  loaded = loadTableInteraction(memory, '1595192931');
  assert.equal(loaded.study, null, 'the save changed, so the old study no longer applies');
  assert.match(loaded.missing, /changed/);
});

test('the table interaction is shown, forgotten on its own, and cleared by a reset like the other learned parts', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack: packFor('imperial-assault', 'Imperial Assault') });
  saveTableInteraction(memory, { scan: scan(), study });
  const loaded = loadTableInteraction(memory, '1595192931');
  const lines = describeTableInteraction(loaded).join('\n');
  assert.match(lines, /Imperial Assault 3D/);
  assert.match(lines, /drafted/);
  assert.match(lines, /2 features/);
  assert.match(lines, /1 use, 1 wrap, 0 own/);
  assert.match(lines, /1 tiny/);
  assert.match(studyLine(loaded), /^Study: /);
  const view = tableInteractionView(loaded);
  assert.equal(view.workshopId, '1595192931');
  assert.equal(view.trust, 'drafted');
  assert.deepEqual(view.decisions, { use: 1, wrap: 1, own: 0 });
  assert.equal(view.steps.length, 1);
  assert.ok(!JSON.stringify(view).includes('"owners"') && !JSON.stringify(view).includes('"functions"'), 'the page gets a summary, not the whole scan');

  assert.ok(memory.learnedParts().some(part => part.id === 'table-1595192931'), 'a reset removes it');
  assert.equal(forgetTableInteraction(memory, '1595192931'), true);
  assert.equal(loadTableInteraction(memory, '1595192931'), null);
  assert.equal(forgetTableInteraction(memory, '1595192931'), false);
  const file = readFileSync(join(memory.folder, 'index.json'), 'utf8');
  assert.ok(!file.includes('table-1595192931'));
});

test('a damaged study file is reported as unreadable, not trusted', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack: packFor('imperial-assault', 'Imperial Assault') });
  memory.save({ id: 'table-1595192931', kind: 'table-interaction', title: 'Table interaction (Workshop 1595192931)', trust: 'drafted', basis: 'x', data: { schema: 99 } });
  assert.equal(loadTableInteraction(memory, '1595192931'), null);
});

test('the Notebook is kept on the PC, and a colour-private tab reaches only its own seat', t => {
  const home = tempHome(t);
  const memory = GameMemory.open({ home, pack: packFor('imperial-assault', 'Imperial Assault') });
  const notebook = [
    { title: 'Notes', colour: 'Grey', private: false, body: 'Spawn heroes as their seat colour.' },
    { title: 'GM only', colour: 'Black', private: true, body: 'Agendas stay face down.' },
  ];
  const withNotes = {
    ...study,
    notebook: [{ tab: 'Notes', says: 'Spawn as the seat colour.', scripts: 'agrees', changesPlay: true, how: 'Buddy spawns each hero as its seat.' }],
    privateNotes: { Black: [{ tab: 'GM only', says: 'Agendas stay hidden.', scripts: 'not in scripts', changesPlay: true, how: 'Buddy keeps agendas in its hand zone.' }] },
  };
  saveTableInteraction(memory, { scan: scan(), study: withNotes, notebook });
  const entry = loadTableInteraction(memory, '1595192931');
  assert.deepEqual(notebookFor(entry, 'Black').map(tab => tab.title), ['Notes', 'GM only']);
  assert.deepEqual(notebookFor(entry, 'Red').map(tab => tab.title), ['Notes']);
  assert.deepEqual(notebookFor(entry, null).map(tab => tab.title), ['Notes']);
  assert.deepEqual(guidanceFor(entry, 'Black').map(note => note.tab), ['Notes', 'GM only']);
  assert.deepEqual(guidanceFor(entry, 'Blue').map(note => note.tab), ['Notes']);
  // What everyone may see (the page, the Buddy window, a Rebel view) never carries a private tab's words.
  const shown = JSON.stringify(tableInteractionView(entry)) + describeTableInteraction(entry).join('\n') + studyLine(entry);
  assert.ok(!shown.includes('Agendas stay'), 'a private tab leaked');
  assert.ok(!shown.includes('GM only'), 'a private tab title leaked');
  assert.match(describeTableInteraction(entry).join('\n'), /1 private tab/);
  // A re-scan of the same save keeps the notebook with the study.
  saveTableInteraction(memory, { scan: scan(), keepStudy: true, notebook });
  assert.equal(loadTableInteraction(memory, '1595192931').study.privateNotes.Black.length, 1);
});
