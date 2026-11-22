import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { GameMemory } from '../src/game-memory.js';
import { packFor } from '../src/game-packs.js';
import { forgetGroupLearnings, groupLearnings, tendencyStore } from '../src/learnings.js';
import {
  adjustEstimate, emptyTendencies, learnGame, moveEstimate, publicFact, tendencyDigest, tendencyGames, tendencySettings,
} from '../src/tendencies.js';

// Tendencies (strategy S6, docs/strategy.md section 5): small counters with decay about how a play group plays, learned
// from public facts only, bounded when they move an estimate, and kept per play group, per game and per side.

const game = 'imperial-assault';
function openMemory(t) {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-tendencies-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const open = () => GameMemory.open({ home, pack: packFor(game, 'Imperial Assault') });
  return { home, memory: open(), open };
}
// One game's public facts about the Rebels, as IAReads gives them: progress and fights, rests and splits.
const rebelGame = (n = 1) => {
  const facts = [];
  for (let round = 1; round <= 6; round++) {
    for (let i = 0; i < n; i++) facts.push({ kind: 'progress', side: 'rebel', round });
    facts.push({ kind: 'fight', side: 'rebel', round });
    facts.push({ kind: 'apart', side: 'rebel', round, figure: 'jyn' }, { kind: 'together', side: 'rebel', round, figure: 'gaarkhan' });
  }
  facts.push({ kind: 'rest', side: 'rebel', round: 4, figure: 'gaarkhan' });
  return facts;
};

test('the stated bound: a tendency never moves an estimate by more than its bound, whatever it has seen', () => {
  for (const lean of [-1e9, -1, -0.4, 0, 0.25, 1, 3, 1e9, NaN, Infinity, -Infinity]) {
    for (const bound of [0, 0.05, 0.2, 0.5, 2, -1, NaN]) {
      for (const estimate of [0, 0.5, 1, 12, -4, 1000]) {
        const moved = moveEstimate(estimate, lean, bound);
        const cap = Math.min(Math.max(Number.isFinite(bound) ? bound : 0, 0), tendencySettings.maxBound);
        assert.ok(Number.isFinite(moved), `a number back for ${lean}, ${bound}, ${estimate}`);
        assert.ok(Math.abs(moved - estimate) <= cap * Math.abs(estimate) + 1e-12, `lean ${lean}, bound ${bound}: ${estimate} to ${moved}`);
      }
    }
  }
  assert.equal(moveEstimate(0.5, 1, 0.2), 0.6);
  assert.equal(moveEstimate(0.5, -1, 0.2), 0.4);
  // learned for many games, all one way: still only the bound
  let state = null;
  for (let i = 0; i < 40; i++) state = learnGame(state, { game, side: 'imperial', facts: rebelGame(5) });
  const digest = tendencyDigest(state);
  assert.ok(digest.tendencies.objective.lean > 0.5, 'objective first, learned');
  assert.equal(digest.tendencies.objective.use, true);
  const moved = adjustEstimate(digest, 'objective', 0.5);
  assert.ok(moved > 0.5 && moved <= 0.5 * (1 + digest.tendencies.objective.bound) + 1e-12, `moved to ${moved}`);
  assert.equal(digest.tendencies.objective.bound, tendencyGames[game].tendencies.objective.bound, 'the stated bound');
  assert.ok(digest.tendencies.objective.bound <= tendencySettings.maxBound);
});

test('a tendency is drafted until it has seen enough, and moves nothing until then', () => {
  const state = learnGame(null, { game, side: 'imperial', facts: [{ kind: 'progress', side: 'rebel', round: 1 }, { kind: 'progress', side: 'rebel', round: 2 }] });
  const digest = tendencyDigest(state);
  assert.equal(digest.tendencies.objective.seen, 2);
  assert.equal(digest.tendencies.objective.use, false);
  assert.equal(adjustEstimate(digest, 'objective', 0.5), 0.5);
  assert.equal(adjustEstimate(digest, 'no-such-thing', 0.5), 0.5);
  assert.equal(digest.side, 'imperial');
  assert.equal(digest.game, game);
});

test('counts decay, so recent games count most, and one long game counts no more than a set amount', () => {
  let state = null;
  for (let i = 0; i < 6; i++) state = learnGame(state, { game, side: 'imperial', facts: rebelGame(1) });
  const fightsFirst = Array.from({ length: 6 }, (_, i) => ({ kind: 'fight', side: 'rebel', round: i + 1 }));
  const before = tendencyDigest(state).tendencies.objective.lean;
  const after = tendencyDigest(learnGame(state, { game, side: 'imperial', facts: fightsFirst })).tendencies.objective.lean;
  assert.ok(after < before, 'a game of fighting moves the lean down');
  const long = learnGame(null, { game, side: 'imperial', facts: rebelGame(200) });
  assert.ok(long.tendencies.objective.yes + long.tendencies.objective.no <= tendencySettings.perGame + 1e-9, 'one game adds at most perGame');
  assert.equal(long.games, 1);
});

test('nothing is learned from a hidden field: two games differing only in hidden fields give the same learned state', () => {
  const plain = rebelGame(2);
  // The same game, with hidden information everywhere it could hide: secret fields on facts, facts marked hidden or
  // private, facts of kinds no public record has, facts about the learner's own side, and secrets on the record.
  const secret = [
    ...plain.map((fact, i) => ({ ...fact, hand: ['agenda card'], plan: { goal: 'core' }, reserved: ['royalGuard'], hidden: i % 2 ? undefined : false, secret: undefined, events: ['an event'] })),
    { kind: 'progress', side: 'rebel', round: 3, hidden: true },
    { kind: 'progress', side: 'rebel', round: 3, private: true },
    { kind: 'reserve', side: 'rebel', round: 3 },
    { kind: 'plan', side: 'rebel', round: 3, goal: 'destroy:data-core' },
    { kind: 'fight', side: 'imperial', round: 3 },
    { kind: 'progress', side: 'rebel', round: 'three' },
    null, 'progress', 7,
  ];
  const a = learnGame(null, { game, side: 'imperial', facts: plain });
  const b = learnGame(null, { game, side: 'imperial', facts: secret, hidden: { reserved: ['eweb'] }, plan: { id: 'focus' }, hand: ['x'] });
  assert.deepEqual(b, a);
  // and on top of earlier learning, the same again
  const earlier = learnGame(null, { game, side: 'imperial', facts: rebelGame(1) });
  assert.deepEqual(learnGame(earlier, { game, side: 'imperial', facts: secret }), learnGame(earlier, { game, side: 'imperial', facts: plain }));
  // what a public fact keeps
  assert.deepEqual(publicFact({ kind: 'progress', side: 'rebel', round: 2, figure: 'jyn', hand: ['x'] }), { kind: 'progress', side: 'rebel', round: 2 });
  assert.equal(publicFact({ kind: 'progress', side: 'rebel', round: 2, hidden: true }), null);
  assert.equal(publicFact({ kind: 'progress', side: 'rebel', round: 2, private: true }), null);
});

test('only known games and sides are learned', () => {
  assert.throws(() => learnGame(null, { game: 'chess', side: 'white', facts: [] }), /tendencies/);
  assert.throws(() => learnGame(null, { game, side: 'neutral', facts: [] }), /side/);
  assert.deepEqual(emptyTendencies(game, 'rebel').tendencies.objective, { yes: 0, no: 0 });
});

test('learnings are kept per play group: another group starts empty, and the group\'s survive a restart', t => {
  const { memory, open } = openMemory(t);
  const friday = tendencyStore(memory, { group: 'friday-group', side: 'imperial' });
  const sunday = tendencyStore(memory, { group: 'sunday', side: 'imperial' });
  for (let i = 0; i < 3; i++) friday.learn({ facts: rebelGame(2) });
  assert.equal(friday.load().games, 3);
  assert.equal(sunday.load().games, 0, 'another group knows nothing of Friday\'s');
  const again = tendencyStore(open(), { group: 'friday-group', side: 'imperial' });
  assert.deepEqual(again.load(), friday.load(), 'kept across a restart');
  const part = open().part('tendencies-imperial');
  assert.deepEqual([part.source, part.trust, part.kind], ['learned', 'drafted', 'tendencies']);
  assert.ok(part.basis.includes('public'), part.basis);
  assert.deepEqual(groupLearnings(open()).map(g => [g.group, g.side, g.games]), [['friday-group', 'imperial', 3]]);
  assert.throws(() => tendencyStore(memory, { group: 'Not A Group', side: 'imperial' }), /play group/);
});

test('learnings are cleared per play group: both sides\' for that group, nobody else\'s', t => {
  const { memory, open } = openMemory(t);
  const stores = [];
  for (const group of ['friday-group', 'sunday']) {
    for (const side of ['rebel', 'imperial']) {
      const store = tendencyStore(memory, { group, side });
      store.learn({ facts: side === 'imperial' ? rebelGame(1) : [{ kind: 'fight', side: 'imperial', round: 1 }] });
      stores.push(store);
    }
  }
  assert.deepEqual(forgetGroupLearnings(memory, 'friday-group').sort(), ['imperial', 'rebel']);
  const reopened = open();
  for (const side of ['rebel', 'imperial']) {
    assert.equal(tendencyStore(reopened, { group: 'friday-group', side }).load().games, 0, `Friday's ${side} learnings cleared`);
    assert.equal(tendencyStore(reopened, { group: 'sunday', side }).load().games, 1, `Sunday's ${side} learnings kept`);
  }
  assert.deepEqual(forgetGroupLearnings(reopened, 'nobody'), []);
  // resetting the game's learnings clears every group's tendencies with the rest
  reopened.reset();
  assert.equal(tendencyStore(open(), { group: 'sunday', side: 'rebel' }).load().games, 0);
});

test('separation 7: a seat\'s loader opens only its own side\'s tendencies file (a path check and a paired test)', t => {
  const { memory, home } = openMemory(t);
  const rebel = tendencyStore(memory, { group: 'friday-group', side: 'rebel' });
  const imperial = tendencyStore(memory, { group: 'friday-group', side: 'imperial' });
  // the path check: each store is bound to one file, named by its side, and no call takes a side
  assert.equal(rebel.file, join(home, 'games', game, 'tendencies-rebel.json'));
  assert.equal(imperial.file, join(home, 'games', game, 'tendencies-imperial.json'));
  for (const call of ['load', 'digest', 'learn', 'clear']) assert.ok(typeof rebel[call] === 'function');
  assert.ok(Object.isFrozen(rebel), 'a store cannot be pointed at another side');
  assert.throws(() => tendencyStore(memory, { group: 'friday-group', side: 'neutral' }), /side/);
  // while the Rebel seat loads and learns, any read of the Empire's file raises
  imperial.learn({ facts: rebelGame(3) });
  const read = memory.read.bind(memory);
  memory.read = id => {
    if (id === 'tendencies-imperial') throw Error('read the Empire\'s tendencies');
    return read(id);
  };
  const imperialBytes = readFileSync(imperial.file, 'utf8');
  rebel.learn({ facts: [{ kind: 'fight', side: 'imperial', round: 1 }] });
  rebel.digest();
  assert.equal(readFileSync(imperial.file, 'utf8'), imperialBytes, 'the Rebel seat never writes the Empire\'s file');
  memory.read = read;
  // the paired test: two homes that differ only in the Empire's file give the Rebel seat the same tendencies
  const other = openMemory(t);
  const otherRebel = tendencyStore(other.memory, { group: 'friday-group', side: 'rebel' });
  otherRebel.learn({ facts: [{ kind: 'fight', side: 'imperial', round: 1 }] });
  tendencyStore(other.memory, { group: 'friday-group', side: 'imperial' }).learn({ facts: [{ kind: 'fight', side: 'rebel', round: 1 }] });
  assert.notDeepEqual(tendencyStore(other.memory, { group: 'friday-group', side: 'imperial' }).load(), imperial.load(), 'the Empire\'s files differ');
  assert.deepEqual(otherRebel.digest(), rebel.digest(), 'the Rebel seat\'s tendencies are the same');
  // a file in the wrong side's name is not taken for this side's
  mkdirSync(join(home, 'games', game), { recursive: true });
  writeFileSync(rebel.file, JSON.stringify({ schema: 1, game, side: 'imperial', groups: { 'friday-group': imperial.load() } }));
  assert.equal(rebel.load().games, 0, 'a file holding the other side\'s tendencies is not read as this side\'s');
});

test('a digest for the table holds the lean, what was seen and the bound, and only for this side', t => {
  const { memory } = openMemory(t);
  const store = tendencyStore(memory, { group: 'friday-group', side: 'imperial' });
  for (let i = 0; i < 4; i++) store.learn({ facts: rebelGame(2) });
  const digest = store.digest();
  assert.equal(digest.schema, 1);
  assert.equal(digest.side, 'imperial');
  assert.deepEqual(Object.keys(digest.tendencies).sort(), ['objective', 'rests', 'splits']);
  for (const t of Object.values(digest.tendencies)) {
    assert.ok(t.lean >= -1 && t.lean <= 1 && t.seen >= 0 && t.bound <= tendencySettings.maxBound);
    assert.equal(typeof t.use, 'boolean');
  }
  assert.ok(!JSON.stringify(digest).includes('friday'), 'the play group\'s name stays on this PC');
});
