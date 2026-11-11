// The built-in game packs (docs/game-memory.md): Signal Run and Flamme Rouge, described where their files already
// are in the repository. Every part was written by hand and is covered by tests, so each is marked reviewed.
// The dates are when each part was first added.
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));

// A fingerprint of a Workshop table: the object GUIDs Buddy's profile relies on, counted and hashed in order.
// The agent's hello checks each of them on the live table.
export function profileFingerprint(source) {
  const guids = [...new Set([...source.matchAll(/'([0-9a-f]{6})'/g)].map(match => match[1]))].sort();
  return { method: 'profile GUIDs', guids: guids.length, sha256: createHash('sha256').update(guids.join(',')).digest('hex').slice(0, 16) };
}

function readProfile(path) {
  try {
    return profileFingerprint(readFileSync(root + path, 'utf8'));
  } catch {
    return null;
  }
}

export const builtInPacks = {
  'signal-run': {
    game: 'signal-run',
    title: 'Signal Run',
    workshopId: null,
    // Buddy's own table, told apart by its script rather than its objects.
    fingerprint: { method: 'table script', checks: ['Rules.play', 'Rules.preview', 'onExternalMessage', 'playHuman'] },
    parts: [
      { id: 'profile', kind: 'profile', title: 'Table profile', paths: ['tts/Signal Run.json', 'tts/table.lua'], createdAt: '2026-11-09',
        basis: "Buddy's own table, built from its source by npm run build." },
      { id: 'rules', kind: 'rules', title: 'Rules', paths: ['docs/signal-run.md', 'tts/rules.lua'], createdAt: '2026-11-09',
        basis: 'A rule sheet and rules logic written by hand.' },
      { id: 'rules-tests', kind: 'rules-tests', title: 'Rules tests', paths: ['test/rules.lua'], createdAt: '2026-11-09',
        basis: 'Positions with known outcomes, run by npm test.' },
      { id: 'lessons', kind: 'lessons', title: 'Lessons', paths: ['tts/signal-run-tutorial.lua'], createdAt: '2026-11-10',
        basis: 'Tutorial steps written by hand and covered by test/tutorial.lua.' },
    ],
  },
  'flamme-rouge': {
    game: 'flamme-rouge',
    title: 'Flamme Rouge',
    workshopId: '1203556563',
    get fingerprint() { return readProfile('tts/flamme-rouge/profile.lua'); },
    parts: [
      { id: 'profile', kind: 'profile', title: 'Table profile', paths: ['tts/flamme-rouge/profile.lua', 'tts/flamme-rouge/workshop-table.lua'],
        createdAt: '2026-11-10', basis: "Measured by hand from the Workshop table's cached save, and checked by hello on the live table." },
      { id: 'rules', kind: 'rules', title: 'Rules', paths: ['tts/flamme-rouge/rules.lua'], createdAt: '2026-11-10',
        basis: 'Rules logic written by hand in our own words.' },
      { id: 'rules-tests', kind: 'rules-tests', title: 'Rules tests', paths: ['test/flamme-rouge.lua'], createdAt: '2026-11-10',
        basis: 'Positions with known outcomes on original fixture tracks, run by npm test.' },
      { id: 'lessons', kind: 'lessons', title: 'Lessons', paths: ['tts/flamme-rouge/tutorial.lua'], createdAt: '2026-11-10',
        basis: 'Tutorial steps written by hand and covered by test/tutorial.lua.' },
    ],
  },
};

// Learned packs: games Buddy learned with its tools and a person's checking (docs/horrified.md). Their parts are in
// the repository too, but start at drafted and only move up as they are tested and played.
export const learnedPacks = {
  horrified: {
    game: 'horrified',
    title: 'Horrified',
    workshopId: '3455832020',
    get fingerprint() { return readProfile('tts/horrified/profile.lua'); },
    parts: [
      { id: 'profile', kind: 'profile', title: 'Table profile', source: 'learned', trust: 'drafted', paths: ['tts/horrified/profile.lua'],
        createdAt: '2026-11-11', basis: 'Drafted from a survey of the unpacked Universal Monsters table; not yet checked in a played game.' },
      { id: 'data', kind: 'data', title: 'Cards and board', source: 'learned', trust: 'drafted', paths: ['tts/horrified/data.lua'],
        createdAt: '2026-11-11', basis: "Monster and Perk cards, the board and the mats, read from the mod's cached images. 29 of 39 Item kinds are still unknown." },
      { id: 'rules', kind: 'rules', title: 'Rules', source: 'learned', trust: 'drafted', paths: ['tts/horrified/rule-sheet.md', 'tts/horrified/rules.lua'],
        createdAt: '2026-11-11', basis: "A rule sheet in Buddy's own words, and rules logic for 1 to 5 Heroes written test-first from it." },
      { id: 'rules-tests', kind: 'rules-tests', title: 'Rules tests', source: 'learned', trust: 'drafted',
        paths: ['tts/horrified/rules-coverage.md', 'test/horrified-rules.lua', 'test/horrified.lua'],
        createdAt: '2026-11-11', basis: 'The 40 rules on the coverage list and 20 seeded whole games, run by npm test.' },
    ],
  },
};

export const knownPacks = { ...builtInPacks, ...learnedPacks };

export function builtInPack(game) {
  const pack = builtInPacks[game];
  return pack ? { ...pack, fingerprint: pack.fingerprint } : null;
}

// A game's pack, built in or learned, or for a game with neither, an empty one holding only what Buddy learns.
export function packFor(game, title = game) {
  const pack = knownPacks[game];
  return pack ? { ...pack, fingerprint: pack.fingerprint } : { game, title, workshopId: null, fingerprint: null, parts: [] };
}
