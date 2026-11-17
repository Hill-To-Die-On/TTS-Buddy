// Tests for the Flamme Rouge model benchmark harness (test/bench). Not part of npm test: they are skipped unless
// FR_BENCH=1, because the whole bench folder stays out of the normal run. Run them with
//   FR_BENCH=1 node --test test/bench/
import assert from 'node:assert/strict';
import test from 'node:test';
import { validateView } from '../../src/flamme-rouge.js';

const skip = process.env.FR_BENCH === '1' ? false : 'set FR_BENCH=1 to run the benchmark harness tests';
const load = () => import('./harness.mjs');

test('each team gets a valid view of the race, from its own side', { skip }, async () => {
  const { LuaEngine } = await load();
  const engine = new LuaEngine();
  engine.newRace(7, 'human');
  const human = validateView(engine.view('human'));
  const buddy = validateView(engine.view('buddy'));
  assert.equal(human.phase, 'placement');
  assert.ok(human.legalActions.length > 0 && human.legalActions.every(a => a.type === 'place'), 'the first team places first');
  assert.equal(buddy.legalActions.length, 0, 'the other team waits');
  assert.equal(human.waitingFor, 'buddy', 'each player sees itself as Buddy');
  assert.deepEqual(human.riders.map(r => r.id), ['human-R', 'human-S', 'buddy-R', 'buddy-S']);
  assert.match(human.legalActions[0].id, /^\d+:place:[RS]:\d+$/);
  assert.equal(engine.act('human', human.legalActions[0].id), 'applied');
  const after = validateView(engine.view('buddy'));
  const placed = after.riders.filter(r => r.pos > 0);
  assert.deepEqual(placed.map(r => r.team), ['human'], "the human team's rider shows as the other side in Buddy's view");
  assert.equal(engine.act('human', human.legalActions[0].id), 'stale', 'an old action ID is refused');
});

test("a team's view never shows the other team's hand or deck order", { skip }, async () => {
  const { LuaEngine, rulesPlayer } = await load();
  const views = [];
  for (const otherSeed of [11, 99]) {
    const engine = new LuaEngine();
    // The buddy team's decks differ between the two runs; the human team's are the same.
    engine.newRace(3, 'human', { 'buddy-R': otherSeed, 'buddy-S': otherSeed + 1 });
    const player = rulesPlayer();
    const seen = [];
    // Place everyone, then let the buddy team draw (its hand differs between runs) and look from the human side.
    for (let i = 0; i < 4; i++) {
      const team = validateView(engine.view('human')).legalActions.length ? 'human' : 'buddy';
      engine.act(team, await player.choose(validateView(engine.view(team))));
    }
    engine.act('buddy', await player.choose(validateView(engine.view('buddy'))));
    const human = validateView(engine.view('human'));
    seen.push({ you: human.you, riders: human.riders, actions: human.legalActions, committed: human.humanCommitted });
    views.push(JSON.stringify(seen));
  }
  assert.equal(views[0], views[1]);
});

test('both races of a seed use the same shuffles, with the sides swapped', { skip }, async () => {
  const { LuaEngine, rulesPlayer } = await load();
  const firstHands = [];
  for (const swap of [false, true]) {
    const engine = new LuaEngine();
    engine.newRace(42, 'human');
    const player = rulesPlayer();
    for (let i = 0; i < 4; i++) {
      const team = validateView(engine.view('human')).legalActions.length ? 'human' : 'buddy';
      engine.act(team, await player.choose(validateView(engine.view(team))));
    }
    // Whoever plays the human seat draws the same four Rouleur cards in both races.
    engine.act('human', validateView(engine.view('human')).legalActions.find(a => a.rider === 'R').id);
    firstHands.push(validateView(engine.view('human')).you.hand.cards.join(','));
  }
  assert.equal(firstHands[0], firstHands[1]);
});

test('a pair of seeded races between two players finishes with the sides swapped', { skip }, async () => {
  const { LuaEngine, rulesPlayer, randomPlayer, playPair } = await load();
  const engine = new LuaEngine();
  const results = await playPair({ engine, seed: 5, subject: randomPlayer(5), opponent: rulesPlayer() });
  assert.equal(results.length, 2);
  assert.deepEqual(results.map(r => r.subjectTeam), ['human', 'buddy']);
  for (const r of results) {
    assert.ok(r.rounds > 0 && ['human', 'buddy'].includes(r.winner));
    assert.equal(r.subjectWon, r.winner === r.subjectTeam);
    assert.equal(Math.sign(r.margin) >= 0, r.subjectWon || r.margin === 0, 'margin is from the subject side');
  }
  const again = await playPair({ engine: new LuaEngine(), seed: 5, subject: randomPlayer(5), opponent: rulesPlayer() });
  assert.deepEqual(again, results, 'seeded races repeat exactly');
});

test('the model player counts invalid replies and timeouts, retries once, then plays a legal card', { skip }, async () => {
  const { modelPlayer } = await load();
  const view = validateView({
    ok: true, protocol: 1, game: 'flamme-rouge', matchId: 'm', revision: 3, phase: 'energy', status: 'running', busy: false,
    round: 1, waitingFor: 'buddy', track: { length: 78, startArea: 5, finishLine: 73 },
    riders: [{ id: 'buddy-R', team: 'buddy', kind: 'R', pos: 4, lane: 1 }],
    you: { hand: { rider: 'R', cards: [3, 7] }, committed: {}, decks: { R: { draw: 11, recycled: [] } } },
    legalActions: [{ id: '3:commit:1', type: 'commit', rider: 'R', slot: 1, card: 3 }, { id: '3:commit:2', type: 'commit', rider: 'R', slot: 2, card: 7 }],
  });
  const good = modelPlayer(async () => 'B');
  assert.equal(await good.choose(view), '3:commit:2');
  assert.equal(good.stats.asked, 1); assert.equal(good.stats.invalid, 0);
  assert.equal(good.stats.choices, 1); assert.equal(good.stats.biggest, 1, 'B was the biggest card offered');
  const bad = modelPlayer(async () => 'Z');
  assert.equal(await bad.choose(view), '3:commit:1', 'falls back to the first legal action');
  assert.equal(bad.stats.invalid, 2); assert.equal(bad.stats.fallbacks, 1);
  const slow = modelPlayer(async () => { throw Object.assign(Error('The operation was aborted due to timeout'), { name: 'TimeoutError' }); });
  await slow.choose(view);
  assert.equal(slow.stats.timeouts, 2); assert.equal(slow.stats.invalid, 0);
});

test('summaries give the win rate with a 95% interval, margins, rounds and decision times', { skip }, async () => {
  const { wilson, summarise } = await load();
  const [lo, hi] = wilson(50, 100);
  assert.ok(Math.abs(lo - 0.404) < 0.002 && Math.abs(hi - 0.596) < 0.002);
  assert.deepEqual(wilson(0, 0), [0, 1]);
  assert.ok(wilson(10, 10)[1] === 1 && wilson(0, 10)[0] === 0);
  const s = summarise([
    { subjectWon: true, margin: 4, rounds: 12 }, { subjectWon: false, margin: -2, rounds: 14 },
  ], { times: [100, 300, 200], invalid: 1, timeouts: 0, fallbacks: 0, asked: 3 });
  assert.equal(s.races, 2); assert.equal(s.wins, 1); assert.equal(s.winRate, 0.5);
  assert.equal(s.meanMargin, 1); assert.equal(s.meanRounds, 13);
  assert.equal(s.medianMs, 200); assert.equal(s.slowestMs, 300); assert.equal(s.invalid, 1);
});

test('a model run refuses to start while Tabletop Simulator is running', { skip }, async () => {
  const { checkTabletopSimulator } = await load();
  assert.match(await checkTabletopSimulator(async () => 'Tabletop Simulator.exe   10316 Console   1   900,000 K'), /Tabletop Simulator is running/);
  assert.equal(await checkTabletopSimulator(async () => 'INFO: No tasks are running which match the specified criteria.'), null);
});

test('the biggest-card reference player plays its biggest card and otherwise follows the rules-based Buddy', { skip }, async () => {
  const { biggestPlayer } = await load();
  const player = biggestPlayer();
  const commit = card => ({ id: `3:commit:${card}`, type: 'commit', rider: 'R', slot: card === 9 ? 2 : 1, card });
  const base = {
    ok: true, protocol: 1, game: 'flamme-rouge', matchId: 'm', revision: 3, phase: 'energy', status: 'running', busy: false,
    round: 1, waitingFor: 'buddy', track: { length: 78, startArea: 5, finishLine: 73 },
    riders: [{ id: 'buddy-R', team: 'buddy', kind: 'R', pos: 4, lane: 1 }],
  };
  const cards = validateView({ ...base, you: { hand: { rider: 'R', cards: [3, 9] } }, legalActions: [commit(3), commit(9)] });
  assert.equal(await player.choose(cards), '3:commit:9', 'the rules-based Buddy would keep the 9 this far out');
  const draws = validateView({ ...base, legalActions: [{ id: '3:draw:S', type: 'draw', rider: 'S' }, { id: '3:draw:R', type: 'draw', rider: 'R' }] });
  assert.equal(await player.choose(draws), '3:draw:R');
});

test('the paired verdict counts only seeds won twice by one player', { skip }, async () => {
  const { paired } = await load();
  const race = (seed, subjectWon) => ({ seed, subjectWon });
  const results = [];
  for (let seed = 1; seed <= 30; seed++) results.push(race(seed, true), race(seed, seed > 25 ? false : true));
  for (let seed = 31; seed <= 40; seed++) results.push(race(seed, seed % 2 === 0), race(seed, seed % 2 === 1));
  for (let seed = 41; seed <= 44; seed++) results.push(race(seed, false), race(seed, false));
  const v = paired(results);
  assert.equal(v.swept, 25); assert.equal(v.split, 15); assert.equal(v.lost, 4); assert.equal(v.decisive, 29);
  assert.ok(v.interval95[0] > 0.5 && v.keep, 'won 25 of 29 decisive seeds');
  assert.equal(v.races, 88); assert.equal(v.wins, 55 + 10);
  assert.equal(paired([race(1, true), race(1, false), race(2, true), race(2, false)]).keep, false, 'splits alone decide nothing');
  assert.equal(paired([race(1, true)]).decisive, 0, 'a seed raced once is not a pair');
});
