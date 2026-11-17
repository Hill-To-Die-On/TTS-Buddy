import assert from 'node:assert/strict';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough, Writable } from 'node:stream';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { runBuddy } from '../src/app.js';
import { Bridge } from '../src/bridge.js';
import { defaultFlammeRougeSettings } from '../src/flamme-rouge.js';
import { GameMemory } from '../src/game-memory.js';
import { builtInPack } from '../src/game-packs.js';
import { saveBenchmarkResult, saveTunedSettings } from '../src/learnings.js';
import { GB } from '../src/resources.js';
import { FakeFlammeRouge, tableHandler } from './fake-flamme-rouge.js';
import { blockAfter } from './console-lines.js';
import { mockTts } from './mock-tts.js';

// Buddy's start-up with each game's memory (docs/game-memory.md, first steps and "Done means").
async function until(predicate, what, timeoutMs = 8000) {
  const end = Date.now() + timeoutMs;
  while (!predicate()) {
    if (Date.now() > end) throw Error('Timed out waiting for ' + what);
    await sleep(5);
  }
}

function tempDir(t) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-mem-app-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}

async function launch(t, agent, { home, argv = ['--local', '--baseline'], ...options } = {}) {
  const tts = await mockTts(t, tableHandler(agent));
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 300 });
  tts.callbackPort = () => bridge.server.address().port;
  const stdin = new PassThrough();
  t.after(() => stdin.write('stop\n'));
  const lines = [];
  const run = runBuddy({
    argv, env: {}, stdin, stdout: new Writable({ write: (_chunk, _encoding, done) => done() }),
    log: line => lines.push(String(line)), error: line => lines.push(String(line)), bridge,
    loadSource: async () => 'TTSBuddy = TTSBuddy or {}', pollMs: 5, recheckMs: 5,
    memoryHome: home, oldHistoryFile: join(home, 'tts-buddy-history.jsonl'), brainPort: 0, brainFile: join(home, 'brain.json'),
    selectPlayer: async () => assert.fail('the baseline needs no model'), ...options,
  });
  return { stdin, lines, run };
}

function race(t, agent, stdin, lines) {
  let answered = '';
  const human = setInterval(() => {
    const waiting = agent.waitingFor();
    const command = { start: 'start', 'human-placement': 'ready', 'human-cards': 'reveal' }[waiting];
    const key = `${agent.round}:${waiting}`;
    if (command && key !== answered && lines.some(line => /Buddy joined Flamme Rouge/.test(line))) {
      answered = key;
      stdin.write(command + '\n');
    }
  }, 5);
  t.after(() => clearInterval(human));
  return () => clearInterval(human);
}

const builtInLine = "Buddy's rules-based play for Flamme Rouge uses its built-in settings: run-in from 14 squares out for the Rouleur and 18 " +
  'for the Sprinteur, holding back cards of 7 or more until then, the Rouleur placed and drawn for first.';

test('a fresh start creates the game memory and puts its history there; a second start reads it back', async t => {
  const home = tempDir(t);
  const agent = new FakeFlammeRouge();
  const first = await launch(t, agent, { home });
  const stopHuman = race(t, agent, first.stdin, first.lines);
  await until(() => first.lines.some(line => /won the race/.test(line)), 'the finish');
  stopHuman();
  first.stdin.write('stop\n');
  assert.equal(await first.run, 0);

  const folder = join(home, 'games', 'flamme-rouge');
  const index = JSON.parse(readFileSync(join(folder, 'index.json'), 'utf8'));
  assert.equal(index.game, 'flamme-rouge');
  assert.equal(index.workshopId, '1203556563');
  assert.deepEqual(index.parts.map(part => part.id), ['profile', 'rules', 'rules-tests', 'lessons', 'history']);
  const records = readFileSync(join(folder, 'history.jsonl'), 'utf8').trim().split('\n').map(line => JSON.parse(line));
  assert.equal(records.at(-1).type, 'finish');
  assert.equal(existsSync(join(home, 'tts-buddy-history.jsonl')), false, 'the old shared file is not written');
  assert.ok(first.lines.includes(builtInLine), first.lines.join('\n'));
  assert.ok(!first.lines.some(line => /old history file/.test(line)));

  const second = await launch(t, new FakeFlammeRouge(), { home });
  await until(() => second.lines.some(line => /Buddy joined Flamme Rouge/.test(line)), 'the second join');
  second.stdin.write('memory\n');
  await until(() => second.lines.some(line => /^History: /.test(line)), 'the memory lines');
  second.stdin.write('stop\n');
  assert.equal(await second.run, 0);
  assert.equal(JSON.parse(readFileSync(join(folder, 'index.json'), 'utf8')).createdAt, index.createdAt, 'read back, not made again');
  const shown = second.lines.slice(second.lines.findIndex(line => /^What Buddy knows about Flamme Rouge/.test(line)));
  assert.equal(second.lines[second.lines.findIndex(line => /^What Buddy knows about Flamme Rouge/.test(line)) - 1], '', 'a blank line before the memory');
  assert.equal(shown[0], `What Buddy knows about Flamme Rouge, kept in ${folder}:`);
  assert.equal(shown[1], "Table profile: built in, reviewed. Measured by hand from the Workshop table's cached save, and checked by hello on the live table.");
  assert.match(shown.find(line => /^History: /.test(line)), new RegExp(`^History: learned on this PC on \\d+ \\w+ \\d{4}, played\\. ${records.length} records in this folder\\.$`));
});

test('tuned settings in memory are loaded at start-up, said in one line and used by the rules-based Buddy', async t => {
  const home = tempDir(t);
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  saveTunedSettings(memory, {
    settings: { ...defaultFlammeRougeSettings, placeFirst: 'S' }, previous: defaultFlammeRougeSettings, races: 400, wins: 250, firstSeed: 5001, pairs: 200,
  });
  const agent = new FakeFlammeRouge();
  const placed = [];
  const act = agent.act.bind(agent);
  agent.act = request => {
    const legal = agent.legalActions().find(action => action.id === request.actionId);
    if (legal?.type === 'place') placed.push(legal.rider);
    return act(request);
  };
  const { stdin, lines, run } = await launch(t, agent, { home });
  const stopHuman = race(t, agent, stdin, lines);
  await until(() => placed.length === 2, 'both riders placed');
  stopHuman();
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.deepEqual(placed, ['S', 'R'], 'the tuned setting puts the Sprinteur on the front square');
  assert.equal(lines.filter(line => /^Buddy's rules-based play for Flamme Rouge uses settings tuned on this PC on \d+ \w+ \d{4}, which won 63% of 400 simulated races against the settings before: .*the Sprinteur placed first and the Rouleur drawn for first\.$/.test(line)).length, 1, lines.join('\n'));
});

test("the models that count as tested in a game's memory reach start-up's model choice, best first", async t => {
  const home = tempDir(t);
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  const run = over => ({ provider: 'Ollama', opponent: 'rules-based Buddy', firstSeed: 1, races: 200, invalid: 0, asked: 2600, ...over });
  saveBenchmarkResult(memory, run({ model: 'qwen3:4b', wins: 138 }));
  saveBenchmarkResult(memory, run({ model: 'gemma3:4b', wins: 160 }));
  saveBenchmarkResult(memory, run({ model: 'thinker', wins: 150, invalid: 900 }));
  let seen;
  const plenty = { graphics: { name: 'Card', totalBytes: 24 * GB, usedBytes: 4 * GB, freeBytes: 20 * GB, utilization: 5 }, system: { totalBytes: 64 * GB, freeBytes: 40 * GB } };
  const launched = await launch(t, new FakeFlammeRouge(), {
    home, argv: ['--local'], measure: async () => plenty, selectPlayer: async options => { seen = options; return undefined; },
  });
  await until(() => launched.lines.some(line => /Buddy joined Flamme Rouge/.test(line)), 'the join');
  launched.stdin.write('stop\n');
  assert.equal(await launched.run, 0);
  assert.deepEqual(seen.resources.testedModels, ['gemma3:4b', 'qwen3:4b']);
  assert.equal(seen.resources.graphicsReserveBytes, 3 * GB, "the game's reserve is still there");
});

test('an old shared history file is mentioned once at start-up and left exactly as it was', async t => {
  const home = tempDir(t);
  const old = join(home, 'tts-buddy-history.jsonl');
  const before = JSON.stringify({ game: 'flamme-rouge', type: 'finish' }) + '\n' + JSON.stringify({ matchId: 'm', scores: { human: 1, buddy: 0 } }) + '\n';
  writeFileSync(old, before);
  const agent = new FakeFlammeRouge();
  const { stdin, lines, run } = await launch(t, agent, { home });
  const stopHuman = race(t, agent, stdin, lines);
  await until(() => agent.round >= 2, 'a round played');
  stopHuman();
  stdin.write('memory\n');
  await until(() => lines.some(line => /^History: /.test(line)), 'the memory lines');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(readFileSync(old, 'utf8'), before);
  assert.deepEqual(lines.filter(line => /old history file/.test(line)), [
    "Buddy found its old history file, tts-buddy-history.jsonl, and left it in place. It still reads it, but new records now go in each game's memory folder.",
  ]);
  assert.match(lines.find(line => /^History: /.test(line)), /plus 1 in the old tts-buddy-history\.jsonl\.$/);
});

test('Signal Run keeps its history in its own memory folder and answers the memory command', async t => {
  const home = tempDir(t);
  const snapshot = {
    protocol: 1, matchId: 'm1', revision: 3, phase: 'playing', activeSeat: 'human', scores: { human: 1, buddy: 0 },
    hand: [{ slot: 1, card: 'Jam' }], legalActions: {}, previews: {}, status: 'running', lastAction: { seat: 'human', card: 'Charge', effect: '' },
  };
  const tts = await mockTts(t, (message, server) => {
    if (message.messageID === 3) {
      const nonce = /tts-buddy-probe:([0-9a-f-]+):/.exec(message.script)[1];
      server.reply(message, `tts-buddy-probe:${nonce}:signal-run`);
    }
    if (message.messageID === 2) server.send({ messageID: 4, customMessage: { requestId: message.customMessage.requestId, snapshotJson: JSON.stringify(snapshot) } });
  });
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 300 });
  tts.callbackPort = () => bridge.server.address().port;
  const stdin = new PassThrough();
  t.after(() => stdin.write('stop\n'));
  const lines = [];
  const run = runBuddy({
    argv: ['--baseline'], env: {}, stdin, stdout: new Writable({ write: (_c, _e, done) => done() }), log: line => lines.push(String(line)),
    error: line => lines.push(String(line)), bridge, pollMs: 5, recheckMs: 5, memoryHome: home, oldHistoryFile: join(home, 'none.jsonl'),
  });
  await until(() => existsSync(join(home, 'games', 'signal-run', 'history.jsonl')), 'the Signal Run history');
  stdin.write('memory\n');
  await until(() => lines.some(line => /^What Buddy knows about Signal Run/.test(line)), 'the memory lines');
  stdin.write('help\n');
  await until(() => lines.includes('  Buddy: pause, resume, memory, stop'), 'the help lines');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  const record = JSON.parse(readFileSync(join(home, 'games', 'signal-run', 'history.jsonl'), 'utf8').split('\n')[0]);
  assert.equal(record.matchId, 'm1');
  assert.doesNotMatch(JSON.stringify(record), /Jam/);
  assert.ok(lines.includes('Buddy started (deterministic).') && lines.includes('Use the table controls for takeover.') && lines.includes('Type help for the commands.'));
  assert.ok(lines.includes('Score Human 1, Buddy 0; turn human, running'), lines.join('\n'));
  assert.ok(lines.every(line => !/—/.test(line)), 'no em dashes in anything a player reads');
});

// The launcher options to reset or forget a game. Neither starts the bridge, and each needs a typed yes.
async function manage(t, home, argv, answer) {
  const stdin = new PassThrough();
  const lines = [];
  const bridge = { start: async () => assert.fail('nothing is started to manage the memory') };
  const run = runBuddy({
    argv, env: {}, stdin, stdout: new Writable({ write: (_c, _e, done) => done() }), bridge, memoryHome: home,
    oldHistoryFile: join(home, 'tts-buddy-history.jsonl'), log: line => lines.push(String(line)), error: line => lines.push(String(line)),
  });
  if (answer !== undefined) {
    await until(() => lines.some(line => /Type yes/.test(line)) || lines.length > 0, 'the question');
    if (answer === null) stdin.end(); else stdin.write(answer + '\n');
  }
  return { code: await run, lines };
}

function learned(home) {
  const memory = GameMemory.open({ home, pack: builtInPack('flamme-rouge') });
  saveTunedSettings(memory, { settings: defaultFlammeRougeSettings, previous: defaultFlammeRougeSettings, races: 40, wins: 30, firstSeed: 1, pairs: 20 });
  saveBenchmarkResult(memory, { provider: 'Ollama', model: 'qwen3:4b', opponent: 'rules-based Buddy', firstSeed: 1, races: 200, wins: 138, invalid: 0, asked: 2600 });
  memory.appendHistory({ game: 'flamme-rouge', type: 'finish' });
  return memory;
}

test('--reset-learnings asks for a typed yes, then removes only what Buddy learned', async t => {
  const home = tempDir(t);
  const memory = learned(home);
  const folder = memory.folder;

  const declined = await manage(t, home, ['--local', '--reset-learnings', 'flamme-rouge'], 'y');
  assert.equal(declined.code, 0);
  assert.deepEqual(declined.lines, [
    'This removes what Buddy has learned about Flamme Rouge on this PC: tuned settings and tested players. Its history and the built-in game pack stay.',
    'Type yes to go ahead, or anything else to leave it as it is.',
    'Nothing was changed.',
  ]);
  assert.ok(existsSync(join(folder, 'settings.json')));

  const ended = await manage(t, home, ['--reset-learnings', 'flamme-rouge'], null);
  assert.equal(ended.lines.at(-1), 'Nothing was changed.', 'no answer is not a yes');

  const done = await manage(t, home, ['--reset-learnings', 'flamme-rouge'], 'YES');
  assert.equal(done.lines.at(-1), 'Buddy removed its tuned settings and tested players for Flamme Rouge.');
  assert.equal(existsSync(join(folder, 'settings.json')), false);
  assert.equal(existsSync(join(folder, 'players.json')), false);
  assert.ok(existsSync(join(folder, 'history.jsonl')));
  assert.deepEqual(GameMemory.open({ home, pack: builtInPack('flamme-rouge') }).parts.map(part => part.id), ['profile', 'rules', 'rules-tests', 'lessons', 'history']);

  const nothing = await manage(t, home, ['--reset-learnings', 'flamme-rouge']);
  assert.deepEqual(nothing.lines, ['Buddy has not learned anything about Flamme Rouge yet, so there is nothing to reset.']);
});

test('--forget-game asks for a typed yes, then deletes the game folder and nothing else', async t => {
  const home = tempDir(t);
  const memory = learned(home);
  GameMemory.open({ home, pack: builtInPack('signal-run') });
  writeFileSync(join(home, 'tts-buddy-history.jsonl'), JSON.stringify({ game: 'flamme-rouge', type: 'finish' }) + '\n');

  const declined = await manage(t, home, ['--forget-game', 'flamme-rouge'], 'no');
  assert.deepEqual(declined.lines, [
    `This deletes Buddy's memory of Flamme Rouge on this PC, in ${memory.folder}, including its history. The built-in game pack stays, ` +
      'and Buddy starts a new memory the next time it plays this game. The 1 record in the old tts-buddy-history.jsonl is left as it is.',
    'Type yes to go ahead, or anything else to leave it as it is.',
    'Nothing was changed.',
  ]);
  assert.ok(existsSync(memory.folder));

  const done = await manage(t, home, ['--forget-game', 'flamme-rouge'], 'yes');
  assert.equal(done.code, 0);
  assert.equal(done.lines.at(-1), 'Buddy forgot Flamme Rouge. Its built-in game pack is still there.');
  assert.equal(existsSync(memory.folder), false);
  assert.ok(existsSync(join(home, 'games', 'signal-run', 'index.json')), 'other games are left alone');
  assert.ok(existsSync(join(home, 'tts-buddy-history.jsonl')), 'the old file is left alone');
  assert.ok(existsSync(new URL('../tts/flamme-rouge/rules.lua', import.meta.url)), 'the built-in pack is never deleted');

  assert.deepEqual((await manage(t, home, ['--forget-game', 'flamme-rouge'])).lines, ['Buddy has no memory of Flamme Rouge on this PC, so there is nothing to forget.']);
  const unknown = await manage(t, home, ['--forget-game', 'chess']);
  assert.equal(unknown.code, 1);
  assert.deepEqual(unknown.lines, ["Buddy has no memory of a game called chess. Games it knows: signal-run, flamme-rouge, horrified."]);
  const missing = await manage(t, home, ['--forget-game']);
  assert.equal(missing.code, 1);
  assert.deepEqual(missing.lines, ['Say which game, for example --forget-game flamme-rouge. Games Buddy knows: signal-run, flamme-rouge, horrified.']);
  const traversal = await manage(t, home, ['--forget-game', '..']);
  assert.equal(traversal.code, 1);
  assert.ok(existsSync(home));
});

// Horrified through the launcher (docs/multi-seat.md), against the real table agent on the Lua session's fake
// table: recognised after the Flamme Rouge agent says no, seats set with --seats, the Monsters with --monsters,
// three Buddy seats and a person, its own memory folder and history, and an Item number kept in memory.
test('start-buddy --seats plays Horrified on version 2 with three Buddies and a person, to the end', async t => {
  const { RealHorrified } = await import('./real-horrified.mjs');
  const { validateHorrifiedSeatView, chooseHorrifiedRules } = await import('../src/horrified.js');
  const home = tempDir(t);
  const real = await RealHorrified.create();
  const fromNode = [];
  const agent = { handle: request => { fromNode.push(request); return real.handle(request); } };
  const { stdin, lines, run } = await launch(t, agent, {
    home, argv: ['--local', '--baseline', '--seats', 'Red=person,Blue=buddy,Yellow=buddy,Orange=buddy', '--monsters', 'dracula,creature'],
  });
  await until(() => lines.includes('Seats'), 'the seats');
  stdin.write('start\n');
  await until(() => lines.includes('The table accepted start.'), 'the start');
  const unknown = real.public().state.unknownItems[0];
  stdin.write(`learn ${unknown.name} 4\n`);
  let moves = 0;
  let doneAt = -1;
  const person = setInterval(() => {
    const pub = real.public();
    if (pub.phase !== 'playing' || pub.busy) return;
    const asked = pub.waitingFor.find(wait => wait.seat === 'Red' && (wait.kind === 'decision' || wait.kind === 'consent'));
    if (asked) return real.click('Red', asked.kind === 'decision' ? 'Red|opt:1' : 'Red|yes');
    if (pub.turn?.seat !== 'Red' || pub.revision === doneAt) return;
    if (moves < 2) {
      moves++;
      const view = validateHorrifiedSeatView(real.view('Red'), 'Red');
      const plain = view.legalActions.filter(action => !action.needsConsentFrom && !['perk', 'end', 'pass'].includes(action.type));
      const id = plain.length ? chooseHorrifiedRules({ ...view, legalActions: plain }) : null;
      const n = view.legalActions.findIndex(action => action.id === id) + 1;
      if (n > 0) real.click('Red', `Red|a:${n}`);
    } else {
      moves = 0;
      doneAt = pub.revision;
      stdin.write('done\n');
    }
  }, 5);
  t.after(() => clearInterval(person));
  await until(() => lines.some(line => /^Horrified is over: /.test(line)), 'the end of the game', 240_000);
  clearInterval(person);
  stdin.write('memory\n');
  await until(() => lines.some(line => /^What Buddy knows about Horrified/.test(line)), 'the memory lines');
  stdin.write('stop\n');
  assert.equal(await run, 0);

  assert.deepEqual(blockAfter(lines, 'Seats'), ['Red: person (the Mayor)', 'Yellow: Buddy (the Archaeologist)', 'Green: empty', 'Blue: Buddy (the Scientist)',
    'Purple: empty', 'Pink: empty', 'Orange: Buddy (the Inspector)'], lines.join('\n'));
  const joined = lines.findIndex(line => /^Buddy joined Horrified/.test(line));
  assert.equal(lines[joined], 'Buddy joined Horrified (deterministic, table agent horrified-agent/1).');
  assert.equal(lines[joined - 1], '', 'a blank line before the join');
  assert.equal(lines[joined + 1], 'Type help for the commands.');
  assert.ok(!lines.some(line => /^Commands: /.test(line)));
  assert.ok(lines.includes('Blue (Buddy, the Scientist) will use the rules-based player.'));
  assert.ok(lines.includes("Buddy's rules-based play for Horrified uses its built-in settings."));
  assert.ok(lines.includes('Table profile: learned, in the game pack, drafted. Drafted from a survey of the unpacked Universal Monsters table; not yet checked in a played game.'));
  assert.ok(lines.some(line => new RegExp(`^Item numbers: learned on this PC on .+, tested\\. The numbers on 1 Item token, as people at the table read them: ${unknown.name} ${unknown.colour} 4\\.$`).test(line)), lines.filter(l => /^Item numbers/.test(l)).join('\n'));
  assert.deepEqual(real.public().monsters, ['dracula', 'creature']);
  const folder = join(home, 'games', 'horrified');
  const records = readFileSync(join(folder, 'history.jsonl'), 'utf8').trim().split('\n').map(line => JSON.parse(line));
  assert.ok(records.some(record => record.type === 'act' && record.seat === 'Orange'));
  assert.equal(records.at(-1).type, 'finish');
  assert.ok(!fromNode.some(request => request.op === 'view' && request.seat === 'Red'), "Node never asked for the person's view");
  assert.ok(fromNode.filter(request => request.op !== 'hello').every(request => request.protocol === 2), 'every request after hello is version 2');
  assert.equal(JSON.parse(readFileSync(join(folder, 'index.json'), 'utf8')).workshopId, '3455832020');
});

// Horrified's tuned settings (docs/game-memory.md): loaded from its memory at start-up, said in one line and used
// by every rules-based Buddy seat. Ending the turn is made worth more than anything, so the tuned Buddy's first
// move ends its turn, which the built-in settings never do on a fresh table.
test("Horrified's tuned settings in memory are loaded at start-up, said in one line and used by the rules-based Buddies", async t => {
  const { RealHorrified } = await import('./real-horrified.mjs');
  const { defaultHorrifiedSettings, validateHorrifiedSeatView } = await import('../src/horrified.js');
  const { saveHorrifiedSettings } = await import('../src/learnings.js');
  const { packFor } = await import('../src/game-packs.js');
  const home = tempDir(t);
  saveHorrifiedSettings(GameMemory.open({ home, pack: packFor('horrified') }), {
    settings: { ...defaultHorrifiedSettings, endTurn: 900 }, previous: defaultHorrifiedSettings, onlyNew: 30, onlyOld: 10, games: 200,
    firstSeed: 1, seeds: 100, seats: [2, 3], monsters: ['dracula', 'creature'], bag: 'rulebook',
  });
  const real = await RealHorrified.create();
  const acted = [];
  const agent = {
    handle: request => {
      if (request.op === 'act') {
        const view = validateHorrifiedSeatView(real.view(request.seat), request.seat);
        acted.push({ type: view.legalActions.find(action => action.id === request.actionId)?.type, couldEnd: view.legalActions.some(action => action.type === 'end') });
      }
      return real.handle(request);
    },
  };
  const { stdin, lines, run } = await launch(t, agent, { home, argv: ['--local', '--baseline', '--seats', 'Blue=buddy,Yellow=buddy', '--monsters', 'dracula,creature'] });
  await until(() => lines.includes('Seats'), 'the seats');
  stdin.write('start\n');
  await until(() => acted.some(entry => entry.couldEnd), "a Buddy's move in the Hero Phase", 60_000);
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(acted.find(entry => entry.couldEnd).type, 'end', JSON.stringify(acted));
  assert.equal(lines.filter(line => /^Buddy's rules-based play for Horrified uses settings tuned on this PC on \d+ \w+ \d{4}, which won 75% of the 40 games where they and the settings before differed: ending a turn 900 \(built in 0\.05\)\.$/.test(line)).length, 1, lines.join('\n'));
});

// --guided asks the table for a guided first game (docs/notes/horrified-agent.md, Teaching), and the baseline says
// that its pauses will have no notes of Buddy's own.
test('start-buddy --guided sends guided with the start, and the baseline says it adds no notes', async t => {
  const { RealHorrified } = await import('./real-horrified.mjs');
  const home = tempDir(t);
  const real = await RealHorrified.create();
  const fromNode = [];
  const agent = { handle: request => { fromNode.push(request); return real.handle(request); } };
  const { stdin, lines, run } = await launch(t, agent, { home, argv: ['--local', '--baseline', '--guided', '--seats', 'Red=person,Blue=buddy', '--monsters', 'dracula,creature'] });
  await until(() => lines.includes('Seats'), 'the seats');
  stdin.write('start\n');
  await until(() => lines.includes('The table accepted start.'), 'the start');
  stdin.write('help\n');
  await until(() => lines.includes('Commands'), 'the help');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  const start = fromNode.find(request => request.op === 'control' && request.command === 'start');
  assert.equal(start.guided, true);
  assert.deepEqual(start.monsters, ['dracula', 'creature']);
  assert.ok(lines.includes("This is a guided game. With --baseline Buddy has no model, so each pause shows the table's own words without a note from Buddy."), lines.join('\n'));
  const commands = blockAfter(lines, 'Commands').join('\n');
  assert.match(commands, /ok <colour>/);
  assert.match(commands, /\bnext\b/);
  assert.match(commands, /^Table chat: chat on\|quiet\|off/m);
});

test('--seats or --monsters with a mistake is refused before anything starts', async () => {
  for (const [argv, line] of [
    [['--baseline', '--seats', 'Red=robot'], '"Red=robot" is not a seat. Write each as Colour=person, Colour=buddy or Colour=empty, for example Red=person,Blue=buddy.'],
    [['--baseline', '--monsters', 'dracula,bigfoot'], 'bigfoot is not a Monster Buddy knows. The Monsters are dracula, mummy, frankenstein, creature, wolfman, invisibleman.'],
  ]) {
    const lines = [];
    const bridge = { start: async () => assert.fail('nothing starts') };
    const code = await runBuddy({ argv, env: {}, bridge, log: entry => lines.push(entry), error: entry => lines.push(entry) });
    assert.equal(code, 1);
    assert.deepEqual(lines, [line]);
  }
});
