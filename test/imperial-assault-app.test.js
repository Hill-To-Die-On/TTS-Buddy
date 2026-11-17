import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough, Writable } from 'node:stream';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { runBuddy } from '../src/app.js';
import { assistantPrivacyLine } from '../src/assistant.js';
import { readConnection } from '../src/brain.js';
import { imperialBrainLine, imperialPrivacyLine, rebelSeatProblem } from '../src/imperial-assault.js';
import { Bridge } from '../src/bridge.js';
import { loadCampaign } from '../src/ia-campaign.js';
import { tableHandler } from './fake-flamme-rouge.js';
import { blockAfter, hasBlankBefore, tooLong } from './console-lines.js';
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
  await until(() => lines.includes('Seats'), 'the seats');
  // The heroes named with --heroes go with the start, so the seats show the table's own choice until then.
  assert.deepEqual(blockAfter(lines, 'Seats'), ['Black: Buddy', 'Blue: person (Fenn Signis)', 'Red: person (Gaarkhan)', 'Green: empty', 'Purple: empty'], lines.join('\n'));
  assert.ok(hasBlankBefore(lines, lines.lastIndexOf('Seats')));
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
  // setup core goes to the table, which turns it down here: this table has no expansions menu.
  stdin.write('setup core\n');
  await until(() => lines.some(line => /^The table turned down setup core: The mod's expansions menu isn't on the table\.$/.test(line)), 'setup core');
  stdin.write('help\n');
  await until(() => lines.includes('Commands'), 'the help');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  // The join is its own short moment: the join line first, then what Buddy plays, then where the commands are.
  const joined = lines.findIndex(line => /^Buddy joined Imperial Assault/.test(line));
  assert.equal(lines[joined], 'Buddy joined Imperial Assault (table agent imperial-assault-agent/2).');
  assert.equal(lines[joined - 1], '', 'a blank line before the join');
  assert.equal(lines[joined + 1], "  Black is Buddy, the Empire and games master, using Buddy's Imperial player.");
  assert.equal(lines[joined + 2], 'Type help for the commands.');
  assert.deepEqual(tooLong(lines.slice(joined, joined + 3)), [], 'no line of the join is a block of text');
  assert.deepEqual(tooLong(blockAfter(lines, 'Commands')), []);
  const helpAt = lines.lastIndexOf('Commands');
  assert.ok(helpAt > 0, 'help was typed');
  assert.ok(blockAfter(lines, 'Commands').some(line => /^Imperial Assault: fact <destroyed\|doorOpened> <id>, continue, setup core$/.test(line)), blockAfter(lines, 'Commands').join('\n'));
  assert.ok(blockAfter(lines, 'Commands').some(line => /^Table chat: /.test(line)));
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
  await until(() => said.includes('Seats'), 'the seats');
  stdin.write('start\n');
  await until(() => said.includes('The table accepted start.'), 'the start');
  assert.equal(real.public().campaign.group, 'friday');
  await until(() => loadCampaign({ home, group: 'friday' }) !== null, 'the saved record');
  stdin.write('stop\n');
  assert.equal(await run, 0);
});

// With a desktop assistant as Black's player, the shared Buddy window shows neither the assistant's reasons nor the
// question page's address (its key opens Black's questions), and says to keep both out of the Rebels' sight. Known
// from the table here: no --campaign or --heroes.
test('start-buddy --assistant at Imperial Assault keeps the assistant\'s reasons and the question page out of the shared window', async t => {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-ia-app-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const real = await RealImperialAssault.create();
  const tts = await mockTts(t, tableHandler({ handle: request => real.handle(request) }));
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 300 });
  tts.callbackPort = () => bridge.server.address().port;
  const stdin = new PassThrough();
  t.after(() => stdin.write('stop\n'));
  const lines = [];
  shown = lines;
  const brainFile = join(home, 'brain.json');
  const run = runBuddy({
    argv: ['--local', '--assistant', '--seats', 'Blue=person,Red=person'], env: {}, stdin,
    stdout: new Writable({ write: (_chunk, _encoding, done) => done() }), log: line => lines.push(String(line)), error: line => lines.push(String(line)), bridge,
    loadSource: async () => 'TTSBuddy = TTSBuddy or {}', pollMs: 5, recheckMs: 5, memoryHome: home, oldHistoryFile: join(home, 'h.jsonl'),
    brainPort: 0, brainFile, assistantTimeoutMs: 20000, selectPlayer: async () => assert.fail('the assistant was asked for'),
  });
  await until(() => lines.some(line => /^Buddy joined Imperial Assault/.test(line)), 'joining');
  const { url, token } = readConnection(brainFile);
  assert.ok(lines.includes(imperialBrainLine({ url, file: brainFile })), lines.join('\n'));
  assert.ok(lines.includes(imperialPrivacyLine), 'the Imperial Assault privacy line');
  assert.ok(!lines.includes(assistantPrivacyLine), 'not the usual one');
  await until(() => lines.includes('Seats'), 'the seats');
  stdin.write('start\n');
  await until(() => lines.includes('The table accepted start.'), 'the start');
  // A mission choice for the Empire, put to the assistant; it answers with a reason that gives a secret away.
  real.run(`local st = TTSBuddy.imperialAssault; local p = st.play
    local e = {kind='choose', by='imperial', text='The Empire chooses.', options={{id='a', text='Hold the line', effects={}}, {id='b', text='Fall back', effects={}}}}
    p.decisions[#p.decisions+1] = {by='imperial', kind='choose', effect=e, ask={kind='choose', effect=e}}
    st.revision = st.revision+1`);
  const asked = await (await fetch(`${url}/api/question?wait=15000&token=${token}`)).json();
  assert.equal(asked.waiting, true, 'Black\'s question reached the assistant');
  assert.match(asked.prompt, /Keep the Empire's secrets/);
  const answered = await fetch(`${url}/api/answer?token=${token}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ id: asked.id, letter: 'B', reason: 'SECRET-REASON: the E-Web waits at yellow 2.' }),
  });
  assert.equal(answered.status, 200);
  await until(() => real.eval('return Workshop.json.encode(#TTSBuddy.imperialAssault.play.decisions)') === '0', 'the answer played');
  assert.equal(real.eval('return TTSBuddy.imperialAssault.play.chosen[1]'), 'b', 'the assistant\'s letter was played');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  for (const line of lines) {
    assert.ok(!line.includes(token), `the key is printed: ${line}`);
    assert.ok(!/Buddy says:|SECRET-REASON/.test(line), `the assistant's reason is printed: ${line}`);
  }
});

test('start-buddy refuses a model or assistant at an Imperial Assault Rebel seat, and says why', async t => {
  const home = mkdtempSync(join(tmpdir(), 'tts-buddy-ia-app-'));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const real = await RealImperialAssault.create();
  const tts = await mockTts(t, tableHandler({ handle: request => real.handle(request) }));
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 300 });
  tts.callbackPort = () => bridge.server.address().port;
  const lines = [];
  shown = lines;
  const code = await runBuddy({
    argv: ['--local', '--baseline', '--seats', 'Blue=person,Red=buddy:assistant'], env: {}, stdin: new PassThrough(),
    stdout: new Writable({ write: (_chunk, _encoding, done) => done() }), log: line => lines.push(String(line)), error: line => lines.push(String(line)), bridge,
    loadSource: async () => 'TTSBuddy = TTSBuddy or {}', pollMs: 5, recheckMs: 5, memoryHome: home, oldHistoryFile: join(home, 'h.jsonl'),
    brainPort: 0, brainFile: join(home, 'brain.json'), selectPlayer: async () => assert.fail('refused before a player is chosen'),
  });
  assert.equal(code, 1);
  assert.ok(lines.includes(rebelSeatProblem({ players: { Red: 'assistant' } })), lines.join('\n'));
  assert.match(rebelSeatProblem({ players: { Red: 'assistant' } }), /^Red=buddy:assistant can't be used in Imperial Assault: .*plays the Empire.*Write Red=buddy or Red=buddy:rules\.$/);
  assert.equal(rebelSeatProblem({ players: { Red: 'rules', Black: 'model' } }), null, 'rules at a Rebel seat, and Black\'s own player, are fine');
  assert.equal(real.public().phase !== 'playing', true, 'nothing started');
});
