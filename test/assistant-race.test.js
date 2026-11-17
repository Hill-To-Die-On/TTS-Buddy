import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough, Writable } from 'node:stream';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { runBuddy } from '../src/app.js';
import { readConnection } from '../src/brain.js';
import { Bridge } from '../src/bridge.js';
import { FakeFlammeRouge, tableHandler } from './fake-flamme-rouge.js';
import { startHelperProcess } from './mcp-client.js';
import { mockTts } from './mock-tts.js';

// A whole simulated Flamme Rouge race with a desktop assistant as Buddy's player (docs/desktop-assistants.md),
// played once through each route by a scripted stand-in for the assistant: the tool helper, and the question
// page with its lettered buttons. The table is the fake agent behind a mock TTS; nothing real is contacted.
async function until(predicate, what, timeoutMs = 20_000) {
  const end = Date.now() + timeoutMs;
  while (!predicate()) {
    if (Date.now() > end) throw Error('Timed out waiting for ' + what);
    await sleep(5);
  }
}

async function race(t, assistant) {
  const agent = new FakeFlammeRouge();
  const tts = await mockTts(t, tableHandler(agent));
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 1000 });
  tts.callbackPort = () => bridge.server.address().port;
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-assistant-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const brainFile = join(dir, 'brain.json');
  const historyFile = join(dir, 'games', 'flamme-rouge', 'history.jsonl');
  const stdin = new PassThrough();
  t.after(() => stdin.write('stop\n'));
  const lines = [];
  const run = runBuddy({
    argv: ['--local', '--assistant'], env: {}, stdin, stdout: new Writable({ write: (_chunk, _encoding, done) => done() }),
    log: line => lines.push(String(line)), error: line => lines.push(String(line)), bridge,
    loadSource: async () => 'TTSBuddy = TTSBuddy or {}', pollMs: 5, recheckMs: 5, memoryHome: dir, oldHistoryFile: join(dir, 'tts-buddy-history.jsonl'),
    selectPlayer: async () => assert.fail('the assistant was asked for'), measure: async () => assert.fail('nothing to measure'),
    brainPort: 0, brainFile, assistantTimeoutMs: 10_000,
  });

  // The person at the table: start, place the riders, reveal the cards.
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

  await until(() => readConnection(brainFile), 'the connection file');
  const finished = () => lines.some(line => /won the race/.test(line));
  const decisions = await assistant({ brainFile, finished });
  await until(finished, 'the finish');
  clearInterval(human);
  stdin.write('stop\n');
  assert.equal(await run, 0);
  return { agent, lines, decisions, historyFile, brainFile };
}

// The stand-in's choice: the last letter, which is the highest card value on offer.
const highest = letters => letters.at(-1);

function checkRace({ agent, lines, decisions, historyFile, brainFile }) {
  assert.ok(decisions.length >= 3, `the assistant made Buddy's card choices (${decisions.length})`);
  assert.ok(decisions.every(decision => /Flamme Rouge/i.test(decision.prompt) && decision.letters.length >= 2));
  assert.ok(agent.winner, 'the race reached the finish');
  assert.ok(lines.some(line => line.startsWith('Buddy joined Flamme Rouge (desktop assistant, ')));
  assert.ok(!lines.some(line => /Buddy paused/.test(line)), lines.filter(line => /paused/.test(line)).join('\n'));
  const records = readFileSync(historyFile, 'utf8').trim().split('\n').map(line => JSON.parse(line));
  assert.equal(records.at(-1).type, 'finish');
  assert.doesNotMatch(readFileSync(historyFile, 'utf8'), /"hand"|"committed"|"decks"|recycled/);
  assert.equal(readConnection(brainFile), null, 'the connection file is gone once Buddy stops');
}

test('a scripted assistant races Flamme Rouge to the finish through the tool helper', async t => {
  const result = await race(t, async ({ brainFile, finished }) => {
    const client = startHelperProcess(t, { file: brainFile });
    await client.initialize();
    const listed = (await client.request('tools/list')).result.tools.map(tool => tool.name);
    assert.deepEqual(listed, ['wait_for_decision', 'choose_move', 'say_in_chat', 'answer_study', 'get_status']);
    const decisions = [];
    while (!finished()) {
      const waited = await client.tool('wait_for_decision', { timeout_seconds: 1 });
      if (!waited.structuredContent?.waiting) continue;
      const { questionId, letters, prompt } = waited.structuredContent;
      const letter = highest(letters);
      const chosen = await client.tool('choose_move', {
        question_id: questionId, letter, ...(decisions.length === 0 && { reason: 'Going early to grab the front.' }),
      });
      assert.equal(chosen.isError, false, chosen.content[0].text);
      decisions.push({ prompt, letters, letter });
    }
    await client.end();
    return decisions;
  });
  checkRace(result);
  assert.ok(result.lines.includes('Buddy says: Going early to grab the front.'));
});

test('a scripted assistant races Flamme Rouge to the finish by clicking the question page', async t => {
  const result = await race(t, async ({ brainFile, finished }) => {
    const { url, token } = readConnection(brainFile);
    const decisions = [];
    while (!finished()) {
      // What a desktop-control assistant does: look at the page, then click one lettered button.
      const page = await (await fetch(`${url}/?token=${token}`)).text();
      const id = /name="id" value="([^"]+)"/.exec(page)?.[1];
      const letters = [...page.matchAll(/<button[^>]*name="letter" value="([A-Z])"/g)].map(match => match[1]);
      if (!id || !letters.length) {
        await sleep(10);
        continue;
      }
      const prompt = /<pre class="question">([\s\S]*?)<\/pre>/.exec(page)[1];
      const letter = highest(letters);
      const clicked = await fetch(url + '/answer', {
        method: 'POST',
        headers: { 'content-type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({ token, id, letter }).toString(),
        redirect: 'manual',
      });
      assert.equal(clicked.status, 303);
      decisions.push({ prompt, letters, letter });
    }
    return decisions;
  });
  checkRace(result);
});
