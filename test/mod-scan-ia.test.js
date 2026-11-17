import assert from 'node:assert/strict';
import test from 'node:test';
import { findCachedSave, scanSave } from '../src/mod-study/scan.js';

// The scan set against the hand-made feature map of Imperial Assault 3D (docs/notes/imperial-assault-mod-features.md).
// It reads the real cached save from this PC's Tabletop Simulator mods folder, so it is skipped where the mod has
// never been downloaded. Only names, GUIDs and labels are checked: the mod's code is never copied into Git.
const workshopId = '1595192931';
const file = findCachedSave(workshopId);

test('the Imperial Assault 3D scan finds what the hand-made feature map lists', { skip: file ? false : 'Imperial Assault 3D is not in this PC\'s mods folder' }, () => {
  const index = scanSave({ file, workshopId });
  const global = index.scripts.find(script => script.id === 'global');
  const fn = name => global.functions.find(f => f.name === name);

  // A1 and A3: the expansions menu on 78932d, its eight toggles only 5 units tall, Done, the help steps and Done1.
  const menu = index.scripts.find(script => script.owners.some(owner => owner.guid === '78932d'));
  assert.ok(menu, 'the Menu script');
  assert.equal(menu.owners.find(owner => owner.guid === '78932d').nickname, 'Menu');
  const toggles = menu.buttons.find(button => button.click === 'Menu…Press');
  assert.ok(toggles && toggles.height === 5 && toggles.tiny && toggles.clickDynamic, 'the expansion toggles are tiny, height 5');
  const help = menu.buttons.find(button => button.click === 'Help…Press');
  assert.ok(help && help.height === 5 && help.tiny, 'the help steps are tiny, height 5');
  for (const click of ['Done', 'Done1']) {
    const done = menu.buttons.find(button => button.click === click);
    assert.ok(done && done.label === 'Done' && !done.tiny, `${click} is a Done button`);
  }
  // Done destroys b0f1b4 and calls Global's Start; Done1 shuffles and destroys the Menu.
  assert.ok(menu.calls.some(call => call.fn === 'Done' && call.kind === 'Global.call' && call.name === 'Start'));
  assert.ok(menu.calls.some(call => call.fn === 'Done' && call.kind === 'destruct'));
  assert.ok(menu.calls.some(call => call.fn === 'Done1' && call.kind === 'shuffle'));
  assert.ok(menu.calls.some(call => call.fn === 'Done1' && call.kind === 'destruct'));

  // A2: Start takes every object out of the bags, and Sort places them.
  assert.ok(fn('Start') && fn('Sort'));
  assert.ok(global.calls.some(call => call.fn === 'Start' && call.kind === 'takeObject'));

  // A10 and B1: the grey Spawn and LoadMap buttons made when a card leaves a container.
  assert.ok(global.events.some(event => event.name === 'onObjectLeaveContainer'));
  for (const click of ['Spawn', 'LoadMap']) {
    assert.ok(global.buttons.some(button => button.click === click && button.fn === 'onObjectLeaveContainer'), `${click} button`);
    assert.ok(fn(click), `${click} function`);
  }
  // The hero sheet's buttons, made by Spawn.
  for (const click of ['Attack', 'Defense', 'Hero_Flip', 'Health_Left', 'Health_Right', 'Strain_Left', 'Strain_Right']) {
    assert.ok(global.buttons.some(button => button.click === click), `${click} button`);
  }

  // clearmap is a global function behind a button in the global UI.
  assert.ok(fn('clearmap'));
  const ui = index.xml.find(entry => entry.owner === 'global');
  const onClick = new Set(ui.handlers.flatMap(entry => Object.values(entry.handlers)));
  for (const handler of ['clearmap', 'toggleAT', 'ThreatAdd', 'ThreatSub', 'EndofRound', 'ClearDice']) assert.ok(onClick.has(handler), handler);

  // Finding 4: onChat, and finding 3: the silent setters.
  assert.ok(global.events.some(event => event.name === 'onChat'));
  for (const setter of ['setThreat', 'setRound', 'setThreatLevel', 'setCredits', 'setXP']) assert.ok(fn(setter), setter);

  // Finding 5 and the clickers: Spawn refuses only White, the threat clickers want Black.
  const check = (fnName, op, colour) => global.colourChecks.some(c => c.fn === fnName && c.op === op && c.colour === colour);
  assert.ok(check('Spawn', '~=', 'White'), 'Spawn checks for White');
  for (const clicker of ['ThreatAdd', 'ThreatSub', 'ThreatLevelAdd', 'EndofRound']) assert.ok(check(clicker, '==', 'Black'), `${clicker} wants Black`);

  // The index stays small and holds no code.
  const text = JSON.stringify(index);
  assert.ok(text.length < 200_000, `index is ${text.length} characters`);
  for (const code of ['getObjectFromGUID(', 'printToAll(', 'string.len(']) assert.ok(!text.includes(code), `no code: ${code}`);
});
