import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough, Writable } from 'node:stream';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { runBuddy } from '../src/app.js';
import { Bridge } from '../src/bridge.js';
import { loadCampaign } from '../src/ia-campaign.js';
import { tableHandler } from './fake-flamme-rouge.js';
import { mockTts } from './mock-tts.js';
import { RealImperialAssault } from './real-imperial-assault.mjs';

// Imperial Assault through the launcher, against the real table agent on the fake table: recognised after the
// Flamme Rouge and Horrified agents say no, seats and heroes from the command line, Black as Buddy's Empire, a person
// at Blue and Red, a fact typed in the Buddy window, and its own history.
let shown = [];
async function until(predicate, what, timeoutMs = 20000) {
  const end = Date.now() + timeoutMs;
  while (!predicate()) {
    if (Date.now() > end) throw Error(`Timed out waiting for ${what}. Last lines:\n${shown.slice(-15).join('\n')}`);
    await sleep(5);
  }
}

test('start-buddy plays Imperial Assault on version 2: Buddy as the Empire, people as the Rebels', async t => {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-ia-app-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const real = await RealImperialAssault.create();
  const agent = { handle: request => real.handle(request) };
  const tts = await mockTts(t, tableHandler(agent));
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 300 });
  tts.callbackPort = () => bridge.server.address().port;
  const stdin = new PassThrough();
  t.after(() => stdin.write('stop\n'));
  const lines = [];
  shown = lines;
  const run = runBuddy({
    argv: ['--local', '--baseline', '--seats', 'Blue=person,Red=person', '--heroes', 'Blue=diala,Red=fenn'], env: {}, stdin,
    stdout: new Writable({ write: (_chunk, _encoding, done) => done() }),
    log: line => { lines.push(String(line)); if (process.env.IA_DEBUG) process.stderr.write(`${Date.now() % 100000} ${line}\n`); },
    error: line => lines.push(String(line)), bridge,
    loadSource: async () => 'TTSBuddy = TTSBuddy or {}', pollMs: 5, recheckMs: 5,
    memoryHome: home, oldHistoryFile: join(home, 'tts-buddy-history.jsonl'), brainPort: 0, brainFile: join(home, 'brain.json'),
    selectPlayer: async () => assert.fail('the baseline needs no model'),
  });
  await until(() => lines.some(line => /^Buddy joined Imperial Assault/.test(line)), 'joining');
  await until(() => lines.some(line => /^Seats: /.test(line)), 'the seats');
  // The heroes named with --heroes go with the start, so the seats show the table's own choice until then.
  assert.ok(lines.includes('Seats: Black Buddy, Blue person (Fenn Signis), Red person (Gaarkhan), Green empty, Purple empty.'), lines.filter(l => /^Seats/.test(l)).join('\n'));
  stdin.write('start\n');
  await until(() => lines.includes('The table accepted start.'), 'the start');
  const pub = real.public();
  assert.equal(pub.phase, 'playing');
  assert.equal(pub.seats.find(s => s.colour === 'Blue').hero, 'diala', '--heroes went with the start');
  assert.equal(pub.seats.find(s => s.colour === 'Red').hero, 'fenn');
  // The people end their activations; Buddy plays the Empire in between.
  const person = setInterval(() => {
    const view = real.public();
    const wait = view.waitingFor.find(w => w.seat !== 'Black');
    if (!wait || view.phase !== 'playing') return;
    const activate = real.buttons().find(b => b.id?.startsWith(`${wait.seat}|`) && b.label.startsWith('Activate'));
    if (activate) real.press(wait.seat, activate.label);
    else stdin.write(`done ${wait.seat}\n`);
  }, 10);
  t.after(() => clearInterval(person));
  await until(() => lines.some(line => line.startsWith('Black (Buddy, the Empire) activates')), 'the Empire\'s first activation', 60000);
  clearInterval(person);
  stdin.write('fact destroyed terminal-1\n');
  await until(() => lines.some(line => /The table accepted fact/.test(line)), 'the fact');
  assert.equal(real.public().state.objects.find(o => o.id === 'terminal-1').destroyed, true);
  stdin.write('fact nonsense\n');
  await until(() => lines.some(line => /^Say fact destroyed/.test(line)), 'the fact help');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.match(lines.find(line => /^Buddy joined Imperial Assault/.test(line)), /table agent imperial-assault-agent\/2.*Black is Buddy, the Empire and games master, using Buddy's Imperial player/);
  for (const line of lines) assert.ok(!/E-Web|reserve/.test(line) || /reserves arrive|deploys/.test(line), `the Buddy window gives away a secret: ${line}`);
});

test('start-buddy --campaign starts a play group\'s campaign, and refuses a name that is not one', async t => {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-ia-app-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const lines = [];
  const bad = await runBuddy({ argv: ['--baseline', '--campaign', '../Nope'], env: {}, log: line => lines.push(line), error: line => lines.push(line),
    bridge: { start: async () => assert.fail('no bridge for a bad name') } });
  assert.equal(bad, 1);
  assert.match(lines[0], /^Name the play group after --campaign/);
  const real = await RealImperialAssault.create();
  const tts = await mockTts(t, tableHandler({ handle: request => real.handle(request) }));
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 300 });
  tts.callbackPort = () => bridge.server.address().port;
  const stdin = new PassThrough();
  t.after(() => stdin.write('stop\n'));
  const said = [];
  shown = said;
  const run = runBuddy({
    argv: ['--local', '--baseline', '--seats', 'Blue=person,Red=buddy', '--campaign', 'friday'], env: {}, stdin,
    stdout: new Writable({ write: (_chunk, _encoding, done) => done() }), log: line => said.push(String(line)), error: line => said.push(String(line)), bridge,
    loadSource: async () => 'TTSBuddy = TTSBuddy or {}', pollMs: 5, recheckMs: 5, memoryHome: home, oldHistoryFile: join(home, 'h.jsonl'),
    brainPort: 0, brainFile: join(home, 'brain.json'), selectPlayer: async () => assert.fail('the baseline needs no model'),
  });
  await until(() => said.includes('Buddy will begin a new Core campaign for friday when you type start.'), 'the campaign line');
  await until(() => said.some(line => /^Seats: /.test(line)), 'the seats');
  stdin.write('start\n');
  await until(() => said.includes('The table accepted start.'), 'the start');
  assert.equal(real.public().campaign.group, 'friday');
  await until(() => loadCampaign({ home, group: 'friday' }) !== null, 'the saved record');
  stdin.write('stop\n');
  assert.equal(await run, 0);
});
