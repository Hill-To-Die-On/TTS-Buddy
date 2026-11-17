import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { findCachedSave, lexLua, modsFolders, notebookTabs, scanLua, scanSave, scanSaveData, scanXml } from '../src/mod-study/scan.js';

// The deterministic mod scan (docs/mod-study.md, How Buddy makes it, step 1). Lua is read with a small lexer, not a
// full parser, so these tests aim at the places a plain pattern search goes wrong: strings, comments and long strings.

test('the lexer skips comments and keeps strings whole, including long strings and escaped quotes', () => {
  const source = [
    "-- self.createButton({click_function = 'Commented'})",
    '--[[ function Hidden() end ]]',
    '--[==[ a long comment with ]] inside ]==]',
    "local a = 'it\\'s -- not a comment'",
    'local b = "say \\"hi\\""',
    'local c = [[ function NotReal() end ]]',
    'local d = [=[ with ]] inside ]=]',
    'function Real() end',
  ].join('\n');
  const tokens = lexLua(source);
  const strings = tokens.filter(token => token.type === 'string').map(token => token.value);
  assert.deepEqual(strings, ["it's -- not a comment", 'say "hi"', ' function NotReal() end ', ' with ]] inside ']);
  const names = tokens.filter(token => token.type === 'name').map(token => token.value);
  assert.ok(names.includes('Real'));
  for (const hidden of ['Commented', 'Hidden', 'NotReal', 'createButton']) assert.ok(!names.includes(hidden), hidden);
  assert.equal(tokens.find(token => token.value === 'Real').line, 8);
});

test('global functions are listed with their lines, and local ones are not', () => {
  const scan = scanLua([
    'function onLoad() end',
    'local function helper() end',
    'function Board.reset(x)',
    '  if x then',
    '    for i = 1, 3 do',
    '      while false do end',
    '    end',
    '  elseif y then',
    '  else',
    '  end',
    'end',
    "for i = 1, 8 do _G['Menu' .. i .. 'Press'] = function(o, c) end end",
    'Later = function() end',
    'function obj:method() end',
    'repeat local z = 1 until true',
    'function last() end',
  ].join('\n'));
  const named = scan.functions.map(f => [f.name, f.line, f.endLine]);
  assert.deepEqual(named, [
    ['onLoad', 1, 1], ['Board.reset', 3, 11], ['Menu…Press', 12, 12], ['Later', 13, 13], ['obj:method', 14, 14], ['last', 16, 16],
  ]);
  assert.equal(scan.functions.find(f => f.name === 'Menu…Press').dynamic, true);
  assert.ok(!scan.functions.some(f => f.name === 'helper'));
});

test('buttons are found inline and through a table variable, with labels, sizes and the tiny flag', () => {
  const scan = scanLua([
    'function Menus()',
    '  for i = 1, 8 do',
    '    local params = {',
    "      label = '[X] ' .. names[i], click_function = 'Menu' .. i .. 'Press', width = 1000, height=5, function_owner = self",
    '    }',
    '    params.index = i',
    '    params.position = {0, 0.2, i}',
    '    self.createButton(params)',
    '  end',
    "  self.createButton({label = 'Use which?', click_function = 'Null', width = 0, height = 0, function_owner = self})",
    "  self.createButton({label = 'Done', click_function = 'Done', width = 500, height = 50, color = {0, 0, 0}, function_owner = self})",
    "  -- self.createButton({label = 'Ghost', click_function = 'Ghost'})",
    "  local label = \"self.createButton({click_function = 'InString'})\"",
    'end',
    'function toggle(object)',
    "  object.editButton({index = 0, label = '[ ] Bespin'})",
    'end',
    'function sized(object)',
    '  local w, h = 0',
    '  w = 300',
    '  h = 20',
    "  object.createButton({label = '-', click_function = 'Health_Left', width = h, height = h})",
    "  object.createButton({label = 'Health', click_function = 'HighLight', width = w, height = h * 2})",
    'end',
    'function spawnCard(card)',
    "  card.createButton({ click_function = 'Spawn', function_owner = Global, label = card.getName(), width = 900, height = 300 })",
    'end',
  ].join('\n'));
  const buttons = scan.buttons.map(b => ({ call: b.call, label: b.label, click: b.click, width: b.width, height: b.height, tiny: b.tiny, labelOnly: b.labelOnly, fn: b.fn, owner: b.functionOwner }));
  assert.deepEqual(buttons, [
    { call: 'createButton', label: '[X] …', click: 'Menu…Press', width: 1000, height: 5, tiny: true, labelOnly: false, fn: 'Menus', owner: 'self' },
    { call: 'createButton', label: 'Use which?', click: 'Null', width: 0, height: 0, tiny: false, labelOnly: true, fn: 'Menus', owner: 'self' },
    { call: 'createButton', label: 'Done', click: 'Done', width: 500, height: 50, tiny: false, labelOnly: false, fn: 'Menus', owner: 'self' },
    { call: 'editButton', label: '[ ] Bespin', click: null, width: null, height: null, tiny: false, labelOnly: false, fn: 'toggle', owner: null },
    { call: 'createButton', label: '-', click: 'Health_Left', width: 20, height: 20, tiny: true, labelOnly: false, fn: 'sized', owner: null },
    { call: 'createButton', label: 'Health', click: 'HighLight', width: 300, height: null, tiny: false, labelOnly: false, fn: 'sized', owner: null },
    { call: 'createButton', label: '…', click: 'Spawn', width: 900, height: 300, tiny: false, labelOnly: false, fn: 'spawnCard', owner: 'Global' },
  ]);
  assert.equal(scan.buttons[0].clickDynamic, true);
  assert.equal(scan.buttons[0].labelDynamic, true);
  assert.equal(scan.buttons[0].line, 8);
});

test('a button table stored for later is still listed', () => {
  const scan = scanLua([
    'local defs = {',
    "  { label = 'Roll', click_function = 'rollDice', width = 40, height = 400 },",
    '}',
    'function onLoad() for _, d in ipairs(defs) do self.createButton(d) end end',
  ].join('\n'));
  assert.deepEqual(scan.buttons.map(b => [b.call, b.label, b.click, b.tiny]), [['table', 'Roll', 'rollDice', true]]);
});

test('player colour checks are found either way round, and other comparisons are not', () => {
  const scan = scanLua([
    "function Spawn(card, playerColor) if playerColor == 'White' then return end end",
    "function onClick(player) if player.color ~= 'Black' then return end end",
    "function check(c) if 'Red' == c.color then end end",
    "function named(o) if o.getName() == 'Black' then end end",
    "function words() print('playerColor == \\'Blue\\'') end",
  ].join('\n'));
  assert.deepEqual(scan.colourChecks.map(c => [c.subject, c.op, c.colour, c.fn]), [
    ['playerColor', '==', 'White', 'Spawn'], ['player.color', '~=', 'Black', 'onClick'], ['c.color', '==', 'Red', 'check'],
  ]);
});

test('event handlers and the calls Buddy cares about are listed, with what each call names', () => {
  const scan = scanLua([
    'function onload() end',
    'function onChat(message, player) end',
    'function onObjectEnterScriptingZone(zone, obj) end',
    'function onObjectLeaveContainer(bag, obj) end',
    'function notAnEvent() end',
    'function work(obj, bag)',
    '  obj.destruct()',
    '  destroyObject(obj)',
    '  bag.shuffle()',
    '  bag.takeObject({index = 0})',
    '  obj.setPositionSmooth({0, 1, 0})',
    "  Global.call('Start', {})",
    "  obj.call('onClickEx', {id = 'sub'})",
    "  local text = 'obj.destruct()'",
    'end',
  ].join('\n'));
  assert.deepEqual(scan.events.map(e => e.name), ['onload', 'onChat', 'onObjectEnterScriptingZone', 'onObjectLeaveContainer']);
  assert.deepEqual(scan.calls.map(c => [c.kind, c.name ?? null, c.fn, c.line]), [
    ['destruct', null, 'work', 7], ['destroy', null, 'work', 8], ['shuffle', null, 'work', 9], ['takeObject', null, 'work', 10],
    ['setPositionSmooth', null, 'work', 11], ['Global.call', 'Start', 'work', 12], ['object.call', 'onClickEx', 'work', 13],
  ]);
});

test('XML UI elements with handlers are listed, and comments are ignored', () => {
  const elements = scanXml([
    '<!-- <Button onClick="Ghost">Ghost</Button> -->',
    '<Panel id="bar">',
    '  <Button id="clear" onClick="clearmap" tooltip="Clear the map">Clear</Button>',
    "  <Toggle id='t1' onValueChanged='Global/toggleAT' />",
    '  <Text id="label">No handler</Text>',
    '  <Button id="d1" onClick="removeDie(D1)" /><Button id="d2" onClick="removeDie(D2)" />',
    '</Panel>',
  ].join('\n'));
  assert.deepEqual(elements.handlers.map(e => [e.tag, e.id, e.handlers]), [
    ['Button', 'clear', { onClick: 'clearmap' }], ['Toggle', 't1', { onValueChanged: 'Global/toggleAT' }], ['Button', 'd1', { onClick: 'removeDie(D1)' }],
  ]);
  // Repeated elements are one entry with a count.
  assert.deepEqual(elements.handlers.map(e => [e.count, e.ids]), [[1, ['clear']], [1, ['t1']], [2, ['d1', 'd2']]]);
  assert.deepEqual(elements.tags, { Panel: 1, Button: 3, Toggle: 1, Text: 1 });
});

test('a whole save is scanned once per distinct script, with every owner, and no code is copied', t => {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-scan-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const tokenScript = "function onLoad() self.createButton({label = 'HP', click_function = 'hit', width = 30, height = 30}) end\nfunction hit() end";
  const save = {
    SaveName: 'Fixture Table', Date: '11/8/2026 8:30:00 PM', EpochTime: 1794000000,
    LuaScript: "function onChat(m, p) end\nfunction Start(list) for _, b in ipairs(list) do b.takeObject({}) end end",
    XmlUI: '<Button onClick="clearmap">Clear</Button>',
    ObjectStates: [
      { GUID: '78932d', Name: 'Custom_Tile', Nickname: 'Menu', LuaScript: "function onload() self.createButton({label = 'Done', click_function = 'Done', width = 500, height = 50}) end\nfunction Done() Global.call('Start', {}) self.destruct() end" },
      { GUID: 'aaaaaa', Name: 'Bag', Nickname: 'Tokens', LuaScript: '', ContainedObjects: [
        { GUID: 'bbbbbb', Name: 'Figurine', Nickname: 'Trooper', LuaScript: tokenScript },
        { GUID: 'cccccc', Name: 'Figurine', Nickname: 'Officer', LuaScript: tokenScript, XmlUI: '<Button onClick="hit" id="h">x</Button>' },
      ] },
      { GUID: 'dddddd', Name: 'Card', Nickname: 'Plain', States: { 2: { GUID: 'eeeeee', Name: 'Card', Nickname: 'Other side', LuaScript: 'function flip() end' } } },
    ],
  };
  const file = join(dir, '42.json');
  writeFileSync(file, JSON.stringify(save));
  const index = scanSave({ file, workshopId: '42', now: () => new Date('2026-11-17T09:00:00Z') });
  assert.equal(index.schema, 1);
  assert.equal(index.workshopId, '42');
  assert.equal(index.saveName, 'Fixture Table');
  assert.equal(index.scannedAt, '2026-11-17T09:00:00.000Z');
  assert.equal(index.objects.total, 6);
  assert.equal(index.objects.scripted, 4);
  // The token script is held once with both owners.
  const token = index.scripts.find(s => s.owners.some(o => o.guid === 'bbbbbb'));
  assert.deepEqual(token.owners.map(o => [o.guid, o.nickname, o.inside]), [['bbbbbb', 'Trooper', 'aaaaaa'], ['cccccc', 'Officer', 'aaaaaa']]);
  assert.deepEqual(token.buttons.map(b => [b.click, b.tiny]), [['hit', true]]);
  const state = index.scripts.find(s => s.owners.some(o => o.guid === 'eeeeee'));
  assert.equal(state.owners[0].state, 2);
  const global = index.scripts.find(s => s.id === 'global');
  assert.deepEqual(global.functions.map(f => f.name), ['onChat', 'Start']);
  assert.deepEqual(global.events.map(e => e.name), ['onChat']);
  assert.deepEqual(index.xml.find(x => x.owner === 'global').handlers.map(h => h.handlers.onClick), ['clearmap']);
  assert.deepEqual(index.xml.find(x => x.owner === 'cccccc').handlers.map(h => h.handlers.onClick), ['hit']);
  const menu = index.scripts.find(s => s.owners.some(o => o.guid === '78932d'));
  assert.deepEqual(menu.calls.map(c => [c.kind, c.name ?? null]), [['Global.call', 'Start'], ['destruct', null]]);
  assert.ok(index.summary.tinyButtons >= 1);
  // Names and short labels only: no script text reaches the index.
  const text = JSON.stringify(index);
  assert.ok(!text.includes('ipairs'), 'code was copied into the index');
  assert.ok(!text.includes('self.destruct'), 'code was copied into the index');
});

test('the cached save is found in the TTS mods folders, or taken from a path', t => {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-mods-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const documents = join(dir, 'Docs');
  const workshop = join(documents, 'My Games', 'Tabletop Simulator', 'Mods', 'Workshop');
  mkdirSync(workshop, { recursive: true });
  writeFileSync(join(workshop, '42.json'), '{}');
  const folders = modsFolders({ platform: 'win32', env: { USERPROFILE: join(dir, 'nobody') }, documents: () => documents });
  assert.ok(folders.includes(join(documents, 'My Games', 'Tabletop Simulator', 'Mods')));
  assert.equal(findCachedSave('42', { folders }), join(workshop, '42.json'));
  assert.equal(findCachedSave('43', { folders }), null);
  assert.deepEqual(modsFolders({ env: { TTS_BUDDY_TTS_MODS: 'D:\\Mods' }, platform: 'win32', documents: () => null })[0], 'D:\\Mods');
  assert.throws(() => findCachedSave('../x', { folders }), /Workshop ID/);
});

test('the Notebook is listed by tab title, colour and length, with private tabs marked, and no text in the index', () => {
  const save = {
    SaveName: 'Notes', LuaScript: '', ObjectStates: [],
    TabStates: {
      0: { title: 'How to play', body: 'Press Setup once, then wait for the board.', color: 'Grey', id: 0 },
      1: { title: 'GM notes', body: 'The secret agenda goes face down.', color: 'Black', id: 1 },
      2: { title: 'Empty', body: '', color: 'Red', id: 2 },
    },
  };
  const index = scanSaveData(save, { workshopId: '7' });
  assert.deepEqual(index.notebook, [
    { title: 'How to play', colour: 'Grey', length: 42, private: false },
    { title: 'GM notes', colour: 'Black', length: 33, private: true },
    { title: 'Empty', colour: 'Red', length: 0, private: true },
  ]);
  assert.equal(index.summary.notebookTabs, 2);
  assert.ok(!JSON.stringify(index).includes('face down'));
  assert.deepEqual(notebookTabs(save).map(tab => [tab.title, tab.private, tab.body.length]), [['How to play', false, 42], ['GM notes', true, 33]]);
});

test('XML UI built in a Lua string counts as UI, so its handlers reach the study', () => {
  const save = {
    SaveName: 'Lua UI', LuaScript: 'function playerChosen(player, value, id) end', ObjectStates: [{
      GUID: '7975c9', Name: 'Bag', Nickname: 'Token Shuffle Bag',
      LuaScript: [
        'local menu = [[',
        '<Panel id="chooser">',
        '  <Button id="Purple" onClick="Global/playerChosen" text="The Investigator" />',
        '  <Button id="Blue" onClick="Global/playerChosen" text="The Fortune Teller" />',
        '</Panel>]]',
        "function show() UI.setXml(menu) end",
        "local plain = 'a < b and onClick is just words'",
      ].join('\n'),
    }],
  };
  const index = scanSaveData(save, { workshopId: '9' });
  const fromLua = index.xml.find(entry => entry.owner === '7975c9');
  assert.ok(fromLua, 'XML in a Lua string is listed');
  assert.equal(fromLua.inLua, true);
  assert.deepEqual(fromLua.handlers.map(h => [h.handlers.onClick, h.count]), [['Global/playerChosen', 2]]);
  assert.equal(index.xml.length, 1, 'a string with no element is not UI');
});
