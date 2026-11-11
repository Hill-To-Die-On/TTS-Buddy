// Item bags for the Horrified benchmark. The real bag is the mod's 60 tokens (tts/horrified/profile.lua): 20 of each
// colour, each at its printed place. Only ten kinds have known strengths (tts/horrified/data.lua, from the
// rulebook's pictures); the other 29 get plausible ones, spread over 1 to 6 like the known ten, the same every run.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { parseLuaTable } from '../../src/lua-table.js';

const read = (file, name) => parseLuaTable(readFileSync(fileURLToPath(new URL(`../../${file}`, import.meta.url)), 'utf8'), name);
const PLAUSIBLE = [2, 3, 4, 1, 5, 2, 3, 6, 4, 3];

export function rulebookBag() {
  const profile = read('tts/horrified/profile.lua', 'HorrifiedProfile');
  const data = read('tts/horrified/data.lua', 'HorrifiedData');
  const tokens = Object.entries(profile.itemTokens).filter(([key]) => /^\d+$/.test(key)).sort((a, b) => a[0] - b[0]).map(([, token]) => token);
  const unknownKinds = [...new Set(tokens.map(token => token.name))].filter(name => !data.items[name]?.strength).sort();
  const guessed = Object.fromEntries(unknownKinds.map((name, i) => [name, PLAUSIBLE[i % PLAUSIBLE.length]]));
  return tokens.map(token => ({
    name: token.name, colour: token.colour, place: token.place,
    strength: data.items[token.name]?.strength ?? guessed[token.name],
  }));
}

// The strengths a bag's Items have, as counts, for the record.
export function strengthsOf(bag) {
  const out = {};
  for (const item of bag) out[item.strength] = (out[item.strength] ?? 0) + 1;
  return out;
}
