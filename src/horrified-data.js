// What the Horrified views don't carry but every player can see on the board and mats: the spaces and paths, each
// Villager's home, and the mats' targets. Read once from the game pack's own data (tts/horrified/data.lua).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { parseLuaTable } from './lua-table.js';

const file = fileURLToPath(new URL('../tts/horrified/data.lua', import.meta.url));
let board = null;

export function horrifiedBoard() {
  if (board) return board;
  const data = parseLuaTable(readFileSync(file, 'utf8'), 'HorrifiedData');
  const spaces = Object.fromEntries(Object.entries(data.board.spaces).map(([space, info]) => [space, info.kind]));
  const heroes = Object.fromEntries(Object.entries(data.heroes).filter(([, info]) => info && typeof info === 'object').map(([hero, info]) => [hero, info]));
  board = Object.freeze({
    spaces,
    paths: data.board.paths.map(([a, b]) => [a, b]),
    waterPaths: (data.board.waterPaths ?? []).map(([a, b]) => [a, b]),
    homes: { ...data.villagers },
    heroes,
    mats: {
      humanityTarget: { frankenstein: data.monsters.frankenstein.target, bride: data.monsters.bride.target },
      evidencePlaces: [...data.evidence],
      boatPath: [...data.boatPath],
      cureStrengths: [...data.cureSpots],
      coffinPlaces: [...data.monsters.dracula.coffins],
    },
  });
  return board;
}
