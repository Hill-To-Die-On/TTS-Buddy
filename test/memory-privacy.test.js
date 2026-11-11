import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, readdirSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, relative } from 'node:path';
import { PassThrough, Writable } from 'node:stream';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { runBuddy } from '../src/app.js';
import { Bridge } from '../src/bridge.js';
import { FakeFlammeRouge, tableHandler } from './fake-flamme-rouge.js';
import { mockTts } from './mock-tts.js';

// Nothing private to the player's seat is ever stored (docs/game-memory.md, "Done means"). Two whole races are
// played with the same public moves but different hidden states for the human (hand, deck order and face-down
// cards, which the fake table sends in every view as a careless agent might). Every file Buddy keeps must be the
// same in both, apart from the times, and none may hold a private field.
async function until(predicate, what, timeoutMs = 20_000) {
  const end = Date.now() + timeoutMs;
  while (!predicate()) {
    if (Date.now() > end) throw Error('Timed out waiting for ' + what);
    await sleep(5);
  }
}

function storedFiles(dir) {
  const out = {};
  const walk = folder => {
    for (const name of readdirSync(folder)) {
      const path = join(folder, name);
      if (statSync(path).isDirectory()) walk(path);
      else out[relative(dir, path).replaceAll('\\', '/')] = readFileSync(path, 'utf8');
    }
  };
  walk(dir);
  return out;
}

const withoutTimes = text => text.replace(/\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z/g, '<time>');

async function raceWith(t, humanHidden) {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-privacy-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const agent = new FakeFlammeRouge({ humanHidden });
  const tts = await mockTts(t, tableHandler(agent));
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 1000 });
  tts.callbackPort = () => bridge.server.address().port;
  const stdin = new PassThrough();
  t.after(() => stdin.write('stop\n'));
  const lines = [];
  const run = runBuddy({
    argv: ['--local', '--baseline'], env: {}, stdin, stdout: new Writable({ write: (_c, _e, done) => done() }),
    log: line => lines.push(String(line)), error: line => lines.push(String(line)), bridge,
    loadSource: async () => 'TTSBuddy = TTSBuddy or {}', pollMs: 5, recheckMs: 5,
    memoryHome: home, oldHistoryFile: join(home, 'tts-buddy-history.jsonl'), brainPort: 0, brainFile: join(home, 'brain.json'),
  });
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
  await until(() => lines.some(line => /won the race/.test(line)), 'the finish');
  clearInterval(human);
  stdin.write('memory\n');
  await until(() => lines.some(line => /^History: /.test(line)), 'the memory lines');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  return { files: storedFiles(home), lines, agent };
}

test("no stored file holds anything from the player's hand, deck order or face-down cards", async t => {
  const first = await raceWith(t, { hand: [3, 3, 4, 5], deckOrder: { R: [6, 7, 3, 4], S: [9, 2, 2, 5] }, faceDown: { R: 6, S: 9 } });
  const second = await raceWith(t, { hand: [7, 7, 6, 2], deckOrder: { R: [3, 5, 5, 7], S: [4, 3, 9, 9] }, faceDown: { R: 3, S: 2 } });
  assert.equal(first.agent.winner, second.agent.winner, 'the same public race both times');

  const names = Object.keys(first.files).sort();
  assert.deepEqual(names, ['games/flamme-rouge/history.jsonl', 'games/flamme-rouge/index.json']);
  assert.deepEqual(Object.keys(second.files).sort(), names);
  for (const name of names) {
    assert.equal(withoutTimes(second.files[name]), withoutTimes(first.files[name]), `${name} differs with only the hidden state changed`);
    assert.doesNotMatch(first.files[name], /"(hand|humanHand|deck|deckOrder|decks|humanDecks|faceDown|committed|recycled)"/, name);
  }
  // The public race really is in there: each round's revealed cards and the finish.
  const records = first.files['games/flamme-rouge/history.jsonl'].trim().split('\n').map(line => JSON.parse(line));
  assert.ok(records.some(record => record.type === 'round' && record.moves.length === 4));
  assert.equal(records.at(-1).type, 'finish');
  // And nothing private reached what Buddy printed either.
  assert.equal(first.lines.filter(line => /\b(humanHand|faceDown|deckOrder)\b/.test(line)).length, 0);
});
