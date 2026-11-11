import assert from 'node:assert/strict';
import test from 'node:test';
import { horrifiedBoard } from '../src/horrified-data.js';
import { parseLuaTable } from '../src/lua-table.js';

// The views carry no board, so Buddy reads the board, the Villagers' homes and the mats from the game pack's own
// data (tts/horrified/data.lua), with a small reader for Lua table literals.
test('a Lua table literal reads as plain data', () => {
  const source = `-- a comment
  Thing = {
    name = 'Barn', ['North Junction'] = {kind="street", x=-0.77}, list = {1, 2.5, -3, true, false}, nested = {{'a','b'}, {'c','d'}},
    [10800] = {items=3, event='frenzy-and-walk'}, --[[ a long comment ]] escaped = 'it\\'s',
  }`;
  assert.deepEqual(parseLuaTable(source, 'Thing'), {
    name: 'Barn', 'North Junction': { kind: 'street', x: -0.77 }, list: [1, 2.5, -3, true, false], nested: [['a', 'b'], ['c', 'd']],
    10800: { items: 3, event: 'frenzy-and-walk' }, escaped: "it's",
  });
  assert.throws(() => parseLuaTable('Thing = { a = function() end }', 'Thing'), /Lua table/);
  assert.throws(() => parseLuaTable('Other = {}', 'Thing'), /Thing/);
});

test("Horrified's board, homes and mats come from its data", () => {
  const board = horrifiedBoard();
  assert.equal(Object.keys(board.spaces).length, 26);
  assert.equal(board.spaces.Lagoon, 'water');
  assert.equal(board.paths.length, 23);
  assert.ok(board.paths.some(([a, b]) => a === 'Theatre' && b === 'Barn' || a === 'Barn' && b === 'Theatre'));
  assert.equal(board.homes.Maria, 'Camp');
  assert.deepEqual(board.mats.humanityTarget, { frankenstein: 11, bride: 8 });
  assert.deepEqual(board.mats.evidencePlaces, ['Inn', 'Barn', 'Mansion', 'Laboratory', 'Institute']);
  assert.equal(board.mats.boatPath.length, 20);
  assert.deepEqual(board.mats.cureStrengths, [1, 2, 3, 1, 2, 3]);
  assert.deepEqual(board.mats.coffinPlaces, ['Crypt', 'Dungeon', 'Graveyard', 'Cave']);
  assert.equal(board.heroes.mayor.actions, 5);
  assert.equal(horrifiedBoard(), board, 'read once');
});
