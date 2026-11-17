import assert from 'node:assert/strict';
import test from 'node:test';
import { notebookTabs, scanSaveData } from '../src/mod-study/scan.js';
import { checkFeatures, checkFlow, checkNotebook, flowPrompt, parseJsonAnswer, studyChunks, studySections, writeStudy } from '../src/mod-study/study.js';

// The model-written study (docs/mod-study.md, How Buddy makes it, step 2): prompts built from the scan and the
// script sections it points at, in chunks that fit the model, and replies checked against a fixed shape.

const globalScript = [
  'function onChat(message, player) helper() end',
  'function helper() return 1 end',
  'function Spawn(card, playerColor)',
  "  if playerColor == 'White' then return end",
  '  helper()',
  'end',
  'function unused() return 2 end',
  'function clearmap() end',
].join('\n');
const menuScript = [
  "function onload() self.createButton({label = 'Done', click_function = 'Done', width = 500, height = 50}) end",
  "function Done() Global.call('Spawn', {}) self.destruct() end",
].join('\n');
const save = {
  SaveName: 'Fixture', LuaScript: globalScript, XmlUI: '<Button onClick="clearmap">Clear</Button>',
  ObjectStates: [{ GUID: '78932d', Name: 'Custom_Tile', Nickname: 'Menu', LuaScript: menuScript }],
};
const index = scanSaveData(save, { workshopId: '42' });

const feature = (name, extra = {}) => ({
  name, control: 'Done button on the Menu', colour: 'any', does: 'Lays out the chosen expansions.', reads: 'The ticked boxes.',
  writes: 'Destroys the expansion bags.', call: "menu.call('Done')", traps: ['Cannot be undone without a reload.'], decision: 'wrap',
  why: 'Buddy checks the decks landed.', ...extra,
});
const step = (n, extra = {}) => ({
  step: n, who: 'Black', control: 'Done on the Menu', modDoes: 'Lays out the cards.', tableAfter: 'Decks at their places.',
  byHand: 'Nothing.', oddities: ['The toggles are 5 units tall.'], ...extra,
});
const check = (n, afterStep) => ({ n, afterStep, tableHas: 'The Story Cards deck at its place.', modHasDone: 'Destroyed the bags.', buddyPressed: 'Done.' });

test('the sections are the functions behind controls and handlers, with what they call, never the rest', () => {
  const sections = studySections({ index, save });
  const titles = sections.map(section => section.title);
  assert.ok(titles.some(title => /global.*onChat/i.test(title)));
  assert.ok(titles.some(title => /global.*Spawn/i.test(title)));
  assert.ok(titles.some(title => /global.*clearmap/i.test(title)));
  // helper is called by onChat and Spawn, so it is there too; unused is not.
  assert.ok(titles.some(title => /helper/.test(title)));
  assert.ok(!titles.some(title => /unused/.test(title)));
  // A small object script goes in whole.
  assert.ok(sections.some(section => /Menu \(78932d\)/.test(section.title) && section.text.includes('function Done()')));
});

test('chunks keep within the budget, and each says which part it is and what shape to return', () => {
  const chunks = studyChunks({ index, save, budget: 1500 });
  assert.ok(chunks.length >= 2, `${chunks.length} chunks`);
  for (const [at, chunk] of chunks.entries()) {
    assert.ok(chunk.prompt.length <= 1500 + 2000, `chunk ${at} is ${chunk.prompt.length}`);
    assert.match(chunk.prompt, new RegExp(`part ${at + 1} of ${chunks.length}`));
    assert.match(chunk.prompt, /"features"/);
    assert.match(chunk.prompt, /use.*wrap.*own/s);
    assert.match(chunk.prompt, /own words/);
  }
  const all = chunks.map(chunk => chunk.prompt).join('\n');
  assert.ok(all.includes('function Spawn('));
  assert.ok(!all.includes('function unused('));
});

test('the play-flow prompt gives the feature map and the scan digest, and asks for the flow and checklist', () => {
  const prompt = flowPrompt({ index, features: [feature('Done')] });
  assert.match(prompt, /"playFlow"/);
  assert.match(prompt, /"checklist"/);
  assert.match(prompt, /Done/);
  assert.match(prompt, /second game/i);
  assert.ok(!prompt.includes('function '), 'no code in the flow prompt');
});

test('answers are read as JSON, with or without a code fence', () => {
  assert.deepEqual(parseJsonAnswer('{"a":1}'), { a: 1 });
  assert.deepEqual(parseJsonAnswer('Here you are:\n```json\n{"a": [1, 2]}\n```\nDone.'), { a: [1, 2] });
  assert.throws(() => parseJsonAnswer('no json here'), /JSON/);
});

test('the feature map is checked against its shape', () => {
  assert.deepEqual(checkFeatures({ features: [feature('Done')] }).features[0].decision, 'wrap');
  assert.throws(() => checkFeatures({}), /features/);
  assert.throws(() => checkFeatures({ features: [feature('Done', { decision: 'maybe' })] }), /decision/);
  assert.throws(() => checkFeatures({ features: [feature('')] }), /name/);
  assert.throws(() => checkFeatures({ features: [feature('Done', { does: 'x'.repeat(2000) })] }), /does/);
  assert.throws(() => checkFeatures({ features: [feature('Done', { traps: 'one' })] }), /traps/);
  // Extra fields are dropped, and control characters are taken out.
  const kept = checkFeatures({ features: [{ ...feature('Done\u0007'), secret: 'x' }] }).features[0];
  assert.equal(kept.name, 'Done');
  assert.equal(kept.secret, undefined);
});

test('the play flow and checklist are checked: steps in order, and each check after a real step', () => {
  const good = checkFlow({ playFlow: [step(1), step(2)], checklist: [check(1, 1), check(2, 2)] });
  assert.equal(good.playFlow.length, 2);
  assert.throws(() => checkFlow({ playFlow: [step(1), step(3)], checklist: [] }), /step/);
  assert.throws(() => checkFlow({ playFlow: [step(1)], checklist: [check(1, 4)] }), /afterStep/);
  assert.throws(() => checkFlow({ playFlow: [], checklist: [] }), /playFlow/);
});

test('the study asks each chunk for features, then once for the flow, and re-asks once after a bad reply', async () => {
  const asked = [];
  let bad = 1;
  const ask = async (prompt, { part, of, stage }) => {
    asked.push({ part, of, stage });
    if (stage === 'features') {
      if (bad-- > 0) return 'not json';
      return JSON.stringify({ features: [feature(`Feature ${part}`), feature('Done')] });
    }
    assert.match(prompt, /Feature 1/);
    return JSON.stringify({ playFlow: [step(1)], checklist: [check(1, 1)] });
  };
  const study = await writeStudy({ index, save, ask, budget: 2500, model: { kind: 'assistant', label: 'desktop assistant' }, now: () => new Date('2026-11-17T10:00:00Z') });
  const chunks = studyChunks({ index, save, budget: 2500 }).length;
  assert.equal(asked.filter(entry => entry.stage === 'features').length, chunks + 1);
  assert.equal(asked.at(-1).stage, 'flow');
  // The same feature from two chunks is kept once.
  assert.equal(study.features.filter(f => f.name === 'Done').length, 1);
  assert.equal(study.workshopId, '42');
  assert.equal(study.writtenAt, '2026-11-17T10:00:00.000Z');
  assert.deepEqual(study.model, { kind: 'assistant', label: 'desktop assistant' });
  assert.equal(study.playFlow.length, 1);
  assert.equal(study.checklist.length, 1);
});

test('a study that keeps getting bad replies stops with a plain reason', async () => {
  const ask = async () => '{"features": "none"}';
  await assert.rejects(writeStudy({ index, save, ask, budget: 50_000, model: { kind: 'local', label: 'x' } }), /features/);
});

// The mod's Notebook (TabStates): the author's guidance. Public tabs go to every question; a colour-private tab only to
// its own question, whose answer is kept for that colour alone.
const notebookSave = {
  ...save,
  TabStates: {
    0: { title: 'How to play', body: 'Press Done once, then wait for the board to settle.', color: 'Grey' },
    1: { title: 'GM only', body: 'Keep the agenda decks face down in your hand zone.', color: 'Black' },
  },
};
const notebookIndex = scanSaveData(notebookSave, { workshopId: '42' });
const note = (tab, extra = {}) => ({ tab, says: 'Press Done once.', scripts: 'agrees', changesPlay: true, how: 'Buddy presses Done once and waits.', ...extra });

test('public Notebook text goes to the questions, and a private tab never does', () => {
  const chunks = studyChunks({ index: notebookIndex, save: notebookSave, budget: 60_000 });
  assert.match(chunks[0].prompt, /Press Done once, then wait/);
  const flow = flowPrompt({ index: notebookIndex, features: [feature('Done')], notebook: notebookTabs(notebookSave).filter(tab => !tab.private) });
  assert.match(flow, /Press Done once, then wait/);
  assert.match(flow, /"notebook"/);
  for (const prompt of [...chunks.map(chunk => chunk.prompt), flow]) assert.doesNotMatch(prompt, /agenda decks face down/);
});

test('the Notebook guidance is checked, and a private tab is studied on its own and kept for its colour', async () => {
  assert.equal(checkNotebook({ notebook: [note('How to play')] }).notebook[0].scripts, 'agrees');
  assert.throws(() => checkNotebook({ notebook: [note('How to play', { scripts: 'maybe' })] }), /scripts/);
  assert.throws(() => checkNotebook({ notebook: [note('How to play', { changesPlay: 'yes' })] }), /changesPlay/);
  const asked = [];
  const ask = async (prompt, meta) => {
    asked.push({ ...meta, prompt });
    if (meta.stage === 'features') return JSON.stringify({ features: [feature('Done')] });
    if (meta.stage === 'flow') return JSON.stringify({ playFlow: [step(1)], checklist: [check(1, 1)], notebook: [note('How to play')] });
    return JSON.stringify({ notebook: [note('GM only', { says: 'Agendas stay hidden.', scripts: 'not in scripts' })] });
  };
  const study = await writeStudy({ index: notebookIndex, save: notebookSave, ask, budget: 60_000, model: { kind: 'session', label: 'x' } });
  assert.deepEqual(study.notebook.map(entry => entry.tab), ['How to play']);
  assert.deepEqual(Object.keys(study.privateNotes), ['Black']);
  assert.equal(study.privateNotes.Black[0].scripts, 'not in scripts');
  const privateQuestion = asked.find(entry => entry.stage === 'private');
  assert.equal(privateQuestion.colour, 'Black');
  assert.match(privateQuestion.prompt, /agenda decks face down/);
  assert.match(privateQuestion.prompt, /only to the Black seat/);
  for (const entry of asked.filter(entry => entry.stage !== 'private')) assert.doesNotMatch(entry.prompt, /agenda decks face down/);
});
