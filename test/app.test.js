import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough, Writable } from 'node:stream';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { runBuddy } from '../src/app.js';
import { Bridge } from '../src/bridge.js';
import { FakeFlammeRouge, tableHandler } from './fake-flamme-rouge.js';
import { mockTts } from './mock-tts.js';
import { readConnection } from '../src/brain.js';
import { GB } from '../src/resources.js';
import { blockAfter, tooLong } from './console-lines.js';

async function until(predicate, what, timeoutMs = 8000) {
  const end = Date.now() + timeoutMs;
  while (!predicate()) {
    if (Date.now() > end) throw Error('Timed out waiting for ' + what);
    await sleep(5);
  }
}

// Waiting on events, not on a clock (for tests that run a whole table exchange, which can be slow on a busy PC).
// A waiter re-checks its condition each time the event fires; hangMs only stops a test that is truly stuck.
function eventSource() {
  const waiters = new Set();
  return {
    fire() {
      for (const waiter of [...waiters]) waiter();
    },
    when(predicate, what, hangMs = 60_000) {
      if (predicate()) return Promise.resolve();
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
          waiters.delete(check);
          reject(Error('Still waiting for ' + what + ' after ' + hangMs / 1000 + ' seconds'));
        }, hangMs);
        const check = () => {
          if (!predicate()) return;
          clearTimeout(timer);
          waiters.delete(check);
          resolve();
        };
        waiters.add(check);
      });
    },
  };
}

// Buddy's console lines; lines.when(predicate, what) resolves when a line arrives that makes it true.
function eventLines() {
  const lines = [];
  const events = eventSource();
  const push = lines.push.bind(lines);
  lines.push = (...items) => {
    const count = push(...items);
    events.fire();
    return count;
  };
  lines.when = (predicate, what) => events.when(() => predicate(lines), what);
  return lines;
}

// Buddy as the launcher runs it, against a mock TTS endpoint on ephemeral ports.
async function launch(t, onMessage, options = {}) {
  const tts = await mockTts(t, onMessage);
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 300 });
  tts.callbackPort = () => bridge.server.address().port;
  const dir = mkdtempSync(join(tmpdir(), 'tts-buddy-app-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const stdin = new PassThrough();
  // A failed check still stops Buddy, so a broken test ends instead of running forever.
  t.after(() => stdin.write('stop\n'));
  const lines = eventLines();
  // Each game's memory goes in the test's own folder, never in local app data.
  const historyFile = join(dir, 'games', 'flamme-rouge', 'history.jsonl');
  const brainFile = join(dir, 'brain.json');
  options.beforeStart?.(dir);
  const run = runBuddy({
    argv: ['--local', '--baseline'], env: {}, stdin, stdout: new Writable({ write: (_chunk, _encoding, done) => done() }),
    log: line => lines.push(String(line)), error: line => lines.push(String(line)), bridge,
    loadSource: async () => 'TTSBuddy = TTSBuddy or {}', pollMs: 5, recheckMs: 5, memoryHome: dir, oldHistoryFile: join(dir, 'tts-buddy-history.jsonl'),
    selectPlayer: async () => assert.fail('the baseline needs no model'),
    brainPort: 0, brainFile,
    // A short wait for an assistant at start-up, and no real model servers asked what is loaded.
    assistantWaitMs: 20, listLoaded: async () => [],
    ...options,
  });
  return { tts, stdin, lines, run, historyFile, brainFile, memoryHome: dir };
}

test('start-buddy --baseline races Flamme Rouge to the finish with the rules-based Buddy', async t => {
  const agent = new FakeFlammeRouge();
  const handler = tableHandler(agent);
  const { stdin, lines, run, historyFile } = await launch(t, handler);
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
  stdin.write('status\n');
  await until(() => lines.some(line => /race finished/.test(line)), 'the status line');
  stdin.write('help\n');
  await until(() => lines.includes('Commands'), 'the help');
  stdin.write('stop\n');
  assert.equal(await run, 0);

  assert.equal(handler.state.installs, 1);
  // The join is a short moment of its own: a blank line, the join line, and where to find the commands.
  const joinAt = lines.indexOf('Buddy joined Flamme Rouge (deterministic, table agent fake-agent 1).');
  assert.ok(joinAt > 0, lines.join('\n'));
  assert.equal(lines[joinAt - 1], '');
  assert.equal(lines[joinAt + 1], 'Type help for the commands.');
  assert.ok(!lines.some(line => /Commands: /.test(line)), 'no paragraph of commands');
  assert.equal(lines[lines.indexOf('Commands') - 1], '', 'a blank line before the commands');
  assert.deepEqual(blockAfter(lines, 'Commands').slice(0, 2), ['Game: start, ready, reveal, status', 'Buddy: pause, resume, memory, stop']);
  assert.deepEqual(tooLong(lines.slice(joinAt - 1, joinAt + 2)), []);
  assert.deepEqual(tooLong(blockAfter(lines, 'Commands')), []);
  const records = readFileSync(historyFile, 'utf8').trim().split('\n').map(line => JSON.parse(line));
  assert.ok(records.length >= 2);
  assert.ok(records.every(entry => entry.game === 'flamme-rouge'));
  assert.equal(records.at(-1).type, 'finish');
  assert.equal(records.at(-1).winner, agent.winner);
  assert.doesNotMatch(readFileSync(historyFile, 'utf8'), /"hand"|"committed"|"decks"|recycled/);
  assert.ok(lines.every(line => !/\u2014/.test(line)), 'no em dashes in anything a player reads');
});

test('when the agent disappears mid-race Buddy recognises the table again, reinstalls and carries on', async t => {
  const agent = new FakeFlammeRouge();
  const handler = tableHandler(agent);
  const { stdin, lines, run } = await launch(t, handler);
  let answered = '';
  let reloaded = false;
  const human = setInterval(() => {
    if (!reloaded && agent.round === 2) {
      reloaded = true;
      handler.state.loaded = false;
    }
    const waiting = agent.waitingFor();
    const command = { start: 'start', 'human-placement': 'ready', 'human-cards': 'reveal' }[waiting];
    const key = `${agent.round}:${waiting}`;
    if (command && key !== answered && lines.some(line => /Buddy joined Flamme Rouge/.test(line)) && handler.state.loaded) {
      answered = key;
      stdin.write(command + '\n');
    }
  }, 5);
  t.after(() => clearInterval(human));
  await until(() => lines.some(line => /won the race/.test(line)), 'the finish');
  clearInterval(human);
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(handler.state.installs, 2);
  assert.equal(lines.filter(line => /Buddy joined Flamme Rouge/.test(line)).length, 2);
  assert.ok(lines.some(line => /lost touch with its helper/.test(line)));
});

const signalRunSetup = {
  protocol: 1, matchId: '', revision: 0, phase: 'setup', activeSeat: 'human', scores: { human: 0, buddy: 0 },
  hand: {}, legalActions: {}, previews: {}, status: 'paused',
};

test('Signal Run still runs its own loop unchanged after recognition', async t => {
  let measured = 0;
  const inspects = [];
  const scripts = [];
  const { stdin, lines, run } = await launch(t, (message, tts) => {
    if (message.messageID === 3) {
      scripts.push(message.script);
      const nonce = /tts-buddy-probe:([0-9a-f-]+):/.exec(message.script)[1];
      tts.reply(message, `tts-buddy-probe:${nonce}:signal-run`);
    }
    if (message.messageID === 2) {
      inspects.push(message.customMessage);
      tts.send({ messageID: 4, customMessage: { requestId: message.customMessage.requestId, snapshotJson: JSON.stringify(signalRunSetup) } });
    }
  }, { measure: async () => { measured++; } });
  await until(() => inspects.length >= 2, 'Signal Run inspections');
  stdin.write('dance\n');
  await until(() => lines.includes('Commands'), 'the Signal Run help');
  assert.deepEqual(blockAfter(lines, 'Commands'), ['Buddy: pause, resume, memory, stop']);
  stdin.write('help\n');
  await until(() => lines.filter(line => line === 'Commands').length === 2, 'help typed by name');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  const started = lines.indexOf('Buddy started (deterministic).');
  assert.ok(started > 0 && lines[started - 1] === '', lines.join('\n'));
  assert.deepEqual(lines.slice(started + 1, started + 3), ['Use the table controls for takeover.', 'Type help for the commands.']);
  assert.equal(scripts.length, 1, 'only the probe ran as Lua');
  assert.ok(inspects.every(message => message.type === 'inspect' && message.protocol === 1));
  assert.equal(measured, 0, 'the rules-based Buddy needs no graphics memory, so nothing is measured');
});

test('an unknown table gets one clear message, no model start and no actions, and stop still works', async t => {
  let selected = false;
  const agent = {
    handle: request => request.op === 'hello'
      ? { ok: true, protocol: 1, agent: 'a', game: 'unknown', table: { matched: false, problems: {} } }
      : assert.fail('Buddy sent ' + request.op + ' to an unknown table'),
  };
  const handler = tableHandler(agent);
  let probes = 0;
  const { stdin, lines, run } = await launch(t, (message, tts) => {
    if (/tts-buddy-probe/.test(message.script ?? '')) probes++;
    return handler(message, tts);
  }, { argv: ['--local'], selectPlayer: async () => { selected = true; return undefined; } });
  await until(() => probes >= 4, 'repeated checks');
  stdin.write('start\n');
  await until(() => lines.some(line => /looking for a table it can play/.test(line)), 'the waiting reply');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(selected, false, 'no model is started before a supported table is found');
  assert.equal(lines.filter(line => /isn't one Buddy can play yet/.test(line)).length, 1);
  assert.equal(handler.state.installs, 3, "each Workshop agent (Flamme Rouge, Horrified, Imperial Assault) is tried once, not on every check");
});

test('without a model or --baseline Buddy explains what to set, as before', async () => {
  const lines = [];
  const bridge = { start: async () => assert.fail('no bridge before the settings are checked') };
  assert.equal(await runBuddy({ argv: [], env: {}, bridge, error: line => lines.push(line), log: line => lines.push(line) }), 1);
  assert.deepEqual(lines, ['Set TTS_BUDDY_MODEL to an installed local Ollama model, or start with --baseline.']);
});

test('a busy callback port is reported clearly', async () => {
  const lines = [];
  const bridge = { start: async () => { throw Error('EADDRINUSE'); }, close() {} };
  assert.equal(await runBuddy({ argv: ['--baseline'], env: {}, bridge, error: line => lines.push(line) }), 1);
  assert.deepEqual(lines, ['Cannot listen on 127.0.0.1:39998. Close another external editor or Buddy instance.']);
});

// Hardware and resource awareness (docs/resource-awareness.md). The measurements are fakes: no nvidia-smi runs here.
const plenty = {
  graphics: { name: 'Test card', totalBytes: 24 * GB, usedBytes: 4 * GB, freeBytes: 20 * GB, utilization: 5 },
  system: { totalBytes: 64 * GB, freeBytes: 40 * GB },
};
const short = { ...plenty, graphics: { ...plenty.graphics, usedBytes: 23.7 * GB, freeBytes: 0.3 * GB } };
const modelPlayer = { label: 'test model', choose: async () => assert.fail('no Signal Run here'), pick: async () => 'A' };

test('model selection gets the measured hardware and the game\'s reserve, and low memory in play pauses Buddy once', async t => {
  const agent = new FakeFlammeRouge();
  let seen;
  let verdict;
  let readings = 0;
  const { stdin, lines, run } = await launch(t, tableHandler(agent), {
    argv: ['--local'],
    measure: async () => (readings++ === 0 ? plenty : short),
    selectPlayer: async options => {
      seen = options;
      // The table is attached by now, so the start-up check can time its answers (decision 8).
      verdict = await options.watchTable().stop();
      return modelPlayer;
    },
  });
  await until(() => lines.some(line => /Buddy joined Flamme Rouge \(test model/.test(line)), 'the join');
  stdin.write('start\n');
  await until(() => agent.phase === 'placement', 'the start');
  stdin.write('ready\n');
  await until(() => lines.some(line => /graphics card has less than 1 GB free/.test(line)), 'the low-memory pause');
  await sleep(50);
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(seen.hardware, plenty);
  assert.equal(seen.resources.graphicsReserveBytes, 3 * GB);
  assert.equal(typeof seen.measure, 'function', 'selection can measure again before each load');
  assert.equal(verdict.slow, false);
  assert.ok(verdict.answers >= 1, 'the table answered Buddy\'s ping');
  assert.equal(lines.filter(line => /graphics card has less than 1 GB free/.test(line)).length, 1);
  assert.equal(agent.applied.length, 0, 'Buddy placed no rider while the card was short of memory');
});

test('when Buddy declines a local model to protect the game it says so once, then plays with the rules-based player', async t => {
  const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], measure: async () => short, selectPlayer: async () => ({ refused: true }),
  });
  await until(() => lines.some(line => /Buddy joined Flamme Rouge \(deterministic/.test(line)), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes('Buddy did not start a local model, so that the game keeps running smoothly.'), lines.join('\n'));
  assert.ok(lines.includes(noAssistant));
  assert.doesNotMatch(lines.join('\n'), /Start Ollama/);
});

test('Signal Run prints why it paused when the table answers slowly, and sends nothing more', async t => {
  const inspects = [];
  const { stdin, lines, run } = await launch(t, async (message, tts) => {
    if (message.messageID === 3) {
      const nonce = /tts-buddy-probe:([0-9a-f-]+):/.exec(message.script)[1];
      tts.reply(message, `tts-buddy-probe:${nonce}:signal-run`);
    }
    if (message.messageID === 2) {
      inspects.push(message.customMessage);
      await sleep(40);
      tts.send({ messageID: 4, customMessage: { requestId: message.customMessage.requestId, snapshotJson: JSON.stringify(signalRunSetup) } });
    }
  }, { strain: { slowMs: 20 } });
  await until(() => lines.some(line => /took more than/.test(line)), 'the slow-table pause');
  const seen = inspects.length;
  await sleep(60);
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(inspects.length, seen, 'no more inspections while paused');
  assert.equal(lines.filter(line => /took more than/.test(line)).length, 1);
  assert.ok(!lines.some(line => /uncertain response/.test(line)));
});

test('a pinned model that does not fit is still used, after the findings and a clear warning', async t => {
  const pinned = 'qwen3:4b-instruct-2507-q4_K_M';
  t.mock.method(globalThis, 'fetch', async url => {
    if (url.endsWith('/api/ps')) return Response.json({ models: [] });
    if (url.endsWith('/api/tags')) return Response.json({ models: [{ name: pinned, size: 2500000000 }] });
    throw new TypeError('fetch failed');
  });
  const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: [], env: { TTS_BUDDY_MODEL: pinned }, measure: async () => short,
  });
  await until(() => lines.some(line => /Buddy joined Flamme Rouge \(local model qwen3/.test(line)), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes('24 GB graphics card, less than 1 GB free. Buddy needs 3 GB free for Tabletop Simulator and Windows.'), lines.join('\n'));
  assert.ok(lines.includes(`Warning: there is no room for ${pinned} beside the game. Buddy will use it because TTS_BUDDY_MODEL is set, but the game may slow down or stop responding.`));
});

test('when Buddy stops it unloads the model it loaded, and a failed unload still lets it exit', async t => {
  for (const fails of [false, true]) {
    const released = [];
    const player = {
      ...modelPlayer,
      release: async report => {
        released.push(true);
        if (fails) throw Error('unexpected');
        report('Buddy unloaded test-model from Ollama to free graphics memory.');
      },
    };
    const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), {
      argv: ['--local'], measure: async () => plenty, selectPlayer: async () => player,
    });
    await until(() => lines.some(line => /Buddy joined Flamme Rouge \(test model/.test(line)), 'the join');
    stdin.write('stop\n');
    assert.equal(await run, 0);
    assert.equal(released.length, 1);
    assert.ok(lines.includes(fails
      ? 'Buddy could not unload its model (unexpected). Unload it yourself if you don\'t need it.'
      : 'Buddy unloaded test-model from Ollama to free graphics memory.'), lines.join('\n'));
  }
});

test('a pinned model Buddy loaded is unloaded when it stops', async t => {
  const pinned = 'qwen3:4b-instruct-2507-q4_K_M';
  let loaded = [];
  const unloads = [];
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    const body = options.body && JSON.parse(options.body);
    if (url.endsWith('/api/ps')) return Response.json({ models: loaded });
    if (url.endsWith('/api/tags')) return Response.json({ models: [{ name: pinned, size: 2500000000 }] });
    if (url.endsWith('/api/generate') && body.keep_alive === 0) {
      unloads.push(body);
      loaded = [];
      return Response.json({ done: true });
    }
    throw new TypeError('fetch failed');
  });
  const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: [], env: { TTS_BUDDY_MODEL: pinned }, measure: async () => plenty,
  });
  await until(() => lines.some(line => /Buddy joined Flamme Rouge \(local model qwen3/.test(line)), 'the join');
  loaded = [{ name: pinned, model: pinned }];
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.deepEqual(unloads, [{ model: pinned, keep_alive: 0 }]);
  assert.ok(lines.includes(`Buddy unloaded ${pinned} from Ollama to free graphics memory.`), lines.join('\n'));
});

// Choosing the player (docs/desktop-assistants.md): what the player asked for, then a local model that fits, then a
// desktop assistant that is connected, then the rules-based player, which always works. One plain line says which.
const noAssistant = 'Buddy will use the rules-based player for its moves because no local model could be used and no desktop assistant is connected.';
const connectLine = 'To let a desktop assistant such as Claude or ChatGPT play instead, start Buddy with --assistant and connect it through ' +
  'the tool helper (node src\\brain-mcp.js) or the question page. See docs/desktop-assistants.md.';
const privacy = "The desktop assistant's provider receives the public state of the table and Buddy's own cards, never your hand. " +
  "Buddy's cards show in the assistant's window and on the question page, so keep those out of sight for a fair game.";
const joined = (lines, label) => lines.some(line => line.startsWith(`Buddy joined Flamme Rouge (${label}, `));

async function connectAssistant(brainFile) {
  await until(() => readConnection(brainFile), 'the connection file');
  const { url, token } = readConnection(brainFile);
  const response = await fetch(url + '/api/status', { headers: { authorization: 'Bearer ' + token } });
  assert.equal(response.status, 200);
}

// The scripted person at the table: start, place, reveal, as in the race above.
function driveHuman(t, agent, stdin, lines, ready = () => true) {
  let answered = '';
  const human = setInterval(() => {
    const waiting = agent.waitingFor();
    const command = { start: 'start', 'human-placement': 'ready', 'human-cards': 'reveal' }[waiting];
    const key = `${agent.round}:${waiting}`;
    if (command && key !== answered && lines.some(line => /Buddy joined Flamme Rouge/.test(line)) && ready()) {
      answered = key;
      stdin.write(command + '\n');
    }
  }, 5);
  t.after(() => clearInterval(human));
  return () => clearInterval(human);
}

test('--baseline and --assistant are what the player asked for, so Buddy says so and uses them', async t => {
  const plain = await launch(t, tableHandler(new FakeFlammeRouge()), { measure: async () => assert.fail('nothing to measure') });
  await until(() => joined(plain.lines, 'deterministic'), 'the join');
  plain.stdin.write('stop\n');
  assert.equal(await plain.run, 0);
  assert.ok(plain.lines.includes('Buddy will use the rules-based player for its moves because you started it with --baseline.'));
  assert.ok(!plain.lines.some(line => /listening for a desktop assistant/.test(line)), 'no port is opened for --baseline');

  const asked = await launch(t, tableHandler(new FakeFlammeRouge()), { argv: ['--local', '--assistant'], measure: async () => assert.fail('nothing to measure') });
  await until(() => joined(asked.lines, 'desktop assistant'), 'the join');
  const { url, token } = readConnection(asked.brainFile);
  assert.match(url, /^http:\/\/127\.0\.0\.1:\d+$/);
  asked.stdin.write('stop\n');
  assert.equal(await asked.run, 0);
  assert.ok(asked.lines.includes(`Buddy is listening for a desktop assistant on ${url}. Question page for an assistant that clicks: ${url}/?token=${token}`), asked.lines.join('\n'));
  assert.ok(asked.lines.includes('Buddy will use a desktop assistant for its moves because you started it with --assistant.'));
  assert.equal(asked.lines.filter(line => line === privacy).length, 1, 'the privacy line is said once');
  assert.equal(readConnection(asked.brainFile), null, 'the connection file is removed when Buddy stops');
});

test('with no usable local model and no assistant connected, Buddy plays with the rules-based player', async t => {
  const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], measure: async () => plenty, selectPlayer: async () => undefined,
  });
  await until(() => joined(lines, 'deterministic'), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes('Buddy could not start a local model.'));
  assert.ok(lines.includes(noAssistant), lines.join('\n'));
});

test('a local model that passes comes before an assistant, and Buddy says why it chose it', async t => {
  const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], measure: async () => plenty, selectPlayer: async () => modelPlayer,
  });
  await until(() => joined(lines, 'test model'), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes('Buddy will use test model for its moves because it passed its sample turn on this PC.'), lines.join('\n'));
  assert.ok(!lines.includes(privacy));
});

test('with no usable local model, a connected assistant is used', async t => {
  let brainFile;
  const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], measure: async () => plenty,
    selectPlayer: async () => {
      await connectAssistant(brainFile);
      return undefined;
    },
  }).then(result => {
    brainFile = result.brainFile;
    return result;
  });
  await until(() => joined(lines, 'desktop assistant'), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes('Buddy will use a desktop assistant for its moves because no local model could be used and one is connected.'), lines.join('\n'));
  assert.ok(lines.includes(privacy));
});

test('a game that needs an assistant waits for one and never quietly plays badly', async t => {
  const games = { 'flamme-rouge': { resources: { graphicsReserveBytes: 3 * GB }, player: 'assistant' } };
  const { stdin, lines, run, brainFile } = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], games, measure: async () => plenty, selectPlayer: async () => assert.fail('a local model is not enough for this game'),
  });
  await until(() => lines.includes('This game needs a desktop assistant to play well, so Buddy is waiting for one to connect. Type stop to quit.'), 'the request');
  assert.ok(!lines.some(line => /Buddy joined/.test(line)));
  await connectAssistant(brainFile);
  await until(() => joined(lines, 'desktop assistant'), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes('A desktop assistant connected, so Buddy will use it for its moves.'));

  const forced = await launch(t, tableHandler(new FakeFlammeRouge()), { games });
  await until(() => joined(forced.lines, 'deterministic'), 'the join');
  forced.stdin.write('stop\n');
  assert.equal(await forced.run, 0);
  assert.ok(forced.lines.includes('This game needs a desktop assistant to play well. Buddy will still use the rules-based player because you started it with --baseline.'));

  const waiting = await launch(t, tableHandler(new FakeFlammeRouge()), { argv: ['--local'], games, measure: async () => plenty });
  await until(() => waiting.lines.some(line => /waiting for one to connect/.test(line)), 'the request');
  waiting.stdin.write('stop\n');
  assert.equal(await waiting.run, 0, 'stop still works while Buddy waits');
});

test('an assistant that stops answering pauses Buddy, and baseline carries on with the rules-based player', async t => {
  const agent = new FakeFlammeRouge();
  const { stdin, lines, run } = await launch(t, tableHandler(agent), { argv: ['--assistant'], assistantTimeoutMs: 100 });
  const stopHuman = driveHuman(t, agent, stdin, lines);
  await until(() => lines.some(line => /did not answer within 0\.1 seconds/.test(line)), 'the pause');
  assert.ok(lines.includes('Buddy paused because the desktop assistant did not answer within 0.1 seconds. ' +
    'Check that it is still connected, then type resume, or type baseline to carry on with the rules-based player.'));
  stdin.write('baseline\n');
  await until(() => lines.some(line => /won the race/.test(line)), 'the finish', 20_000);
  stopHuman();
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes('Buddy will use the rules-based player for the rest of this game.'));
  assert.equal(lines.filter(line => /did not answer within/.test(line)).length, 1);
});

// Making room by replacing another app's model (docs/resource-awareness.md, "Making room"). The order: a local model
// that fits without unloading anything, then a connected assistant, then replacing another app's model with
// permission, then the rules-based player. These fakes stand in for the offer selectLocalPlayer makes.
function replaceOffer() {
  const calls = { runs: 0, restores: [] };
  const replace = {
    provider: 'LM Studio', name: 'qwen3.5-27b', label: 'LM Studio qwen3-4b-instruct-2507',
    run: async ({ report }) => {
      calls.runs++;
      report('Buddy unloaded qwen3.5-27b from LM Studio to make room for LM Studio qwen3-4b-instruct-2507.');
      return {
        ...modelPlayer, label: 'LM Studio qwen3-4b-instruct-2507',
        restore: async options => {
          calls.restores.push(options);
          options.report('Buddy reloaded qwen3.5-27b in LM Studio, as it was before Buddy started.');
        },
      };
    },
  };
  return { calls, selectPlayer: async () => ({ refused: true, replace }) };
}
const question = 'LM Studio has qwen3.5-27b loaded, and another app may be using it. Unload it so Buddy can load LM Studio qwen3-4b-instruct-2507? ' +
  'Type y for yes, always to allow this from now on, or press Enter to leave it: ';

test('a connected assistant comes before unloading another app\'s model', async t => {
  const { calls, selectPlayer } = replaceOffer();
  let brainFile;
  const started = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local', '--may-unload-models'], measure: async () => short,
    selectPlayer: async options => {
      await connectAssistant(brainFile);
      return selectPlayer(options);
    },
  }).then(result => {
    brainFile = result.brainFile;
    return result;
  });
  await until(() => joined(started.lines, 'desktop assistant'), 'the join');
  started.stdin.write('stop\n');
  assert.equal(await started.run, 0);
  assert.equal(calls.runs, 0, 'the other app\'s model was left alone');
  assert.ok(started.lines.includes('Buddy will use a desktop assistant for its moves because no local model fits without unloading another app\'s model, and one is connected.'), started.lines.join('\n'));
});

test('with permission Buddy replaces another app\'s model, and reloads it when it stops', async t => {
  for (const permission of [{ argv: ['--local', '--may-unload-models'] }, { argv: ['--local'], env: { TTS_BUDDY_MAY_UNLOAD: '1' } }]) {
    const { calls, selectPlayer } = replaceOffer();
    const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), {
      ...permission, measure: async () => short, selectPlayer, ask: async () => assert.fail('the setting answers the question'),
    });
    await until(() => joined(lines, 'LM Studio qwen3-4b-instruct-2507'), 'the join');
    stdin.write('stop\n');
    assert.equal(await run, 0);
    assert.equal(calls.runs, 1);
    assert.deepEqual(calls.restores.map(options => options.permitted), [true]);
    assert.ok(lines.includes('Buddy unloaded qwen3.5-27b from LM Studio to make room for LM Studio qwen3-4b-instruct-2507.'));
    assert.ok(lines.includes('Buddy will use LM Studio qwen3-4b-instruct-2507 for its moves because it passed its sample turn on this PC after Buddy made room for it.'), lines.join('\n'));
    assert.ok(lines.includes('Buddy reloaded qwen3.5-27b in LM Studio, as it was before Buddy started.'));
  }
});

test('without permission and without a console, another app\'s model is never unloaded, and Buddy says how to allow it', async t => {
  const { calls, selectPlayer } = replaceOffer();
  const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), { argv: ['--local'], measure: async () => short, selectPlayer });
  await until(() => joined(lines, 'deterministic'), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(calls.runs, 0);
  assert.ok(lines.includes('LM Studio has qwen3.5-27b loaded, and Buddy could load LM Studio qwen3-4b-instruct-2507 in its place, but another app may be using it. ' +
    'To let Buddy unload it, start with --may-unload-models or set TTS_BUDDY_MAY_UNLOAD=1.'), lines.join('\n'));
  assert.ok(lines.includes(noAssistant));
});

test('Buddy asks before it unloads another app\'s model: no answer leaves it, yes unloads it, always saves the setting', async t => {
  const declined = replaceOffer();
  const asked = [];
  const first = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], measure: async () => short, selectPlayer: declined.selectPlayer, ask: async text => { asked.push(text); return ''; },
  });
  await until(() => joined(first.lines, 'deterministic'), 'the join');
  first.stdin.write('stop\n');
  assert.equal(await first.run, 0);
  assert.deepEqual(asked, [question]);
  assert.equal(declined.calls.runs, 0);
  assert.ok(first.lines.includes('Buddy left qwen3.5-27b loaded in LM Studio.'), first.lines.join('\n'));

  const once = replaceOffer();
  const answers = ['y', 'n'];
  const second = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], measure: async () => short, selectPlayer: once.selectPlayer, ask: async () => answers.shift(),
  });
  await until(() => joined(second.lines, 'LM Studio qwen3-4b-instruct-2507'), 'the join');
  second.stdin.write('stop\n');
  assert.equal(await second.run, 0);
  assert.equal(once.calls.runs, 1);
  assert.equal(once.calls.restores[0].permitted, false, 'a yes for this time is not the saved setting');
  assert.equal(typeof once.calls.restores[0].ask, 'function', 'so Buddy asks again before reloading');

  const always = replaceOffer();
  const third = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], measure: async () => short, selectPlayer: always.selectPlayer, ask: async () => 'always',
  });
  await until(() => joined(third.lines, 'LM Studio qwen3-4b-instruct-2507'), 'the join');
  third.stdin.write('stop\n');
  assert.equal(await third.run, 0);
  const saved = JSON.parse(readFileSync(join(third.memoryHome, 'settings.json'), 'utf8'));
  assert.equal(saved.mayUnloadModels, true);
  assert.ok(third.lines.some(line => line.startsWith('Buddy saved your answer: from now on it may unload another app\'s model to make room, and reloads it when it stops.')), third.lines.join('\n'));
  assert.equal(always.calls.restores[0].permitted, true);
});

test('the saved setting lets Buddy replace another app\'s model without asking', async t => {
  const { calls, selectPlayer } = replaceOffer();
  const { stdin, lines, run, memoryHome } = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], measure: async () => short, selectPlayer, ask: async () => assert.fail('no question with the setting saved'),
    beforeStart: home => writeFileSync(join(home, 'settings.json'), JSON.stringify({ mayUnloadModels: true })),
  });
  await until(() => joined(lines, 'LM Studio qwen3-4b-instruct-2507'), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.equal(calls.runs, 1);
  assert.ok(memoryHome);
});

test('the rules-based player line says how to connect a desktop assistant', async t => {
  const { stdin, lines, run } = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local'], measure: async () => plenty, selectPlayer: async () => undefined,
  });
  await until(() => joined(lines, 'deterministic'), 'the join');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.ok(lines.includes(connectLine), lines.join('\n'));
});

test('during play Buddy reads graphics memory without a processor sample', async t => {
  const options = [];
  const agent = new FakeFlammeRouge();
  const { stdin, lines, run } = await launch(t, tableHandler(agent), {
    argv: ['--local'],
    measure: async given => {
      options.push(given);
      return plenty;
    },
    selectPlayer: async () => modelPlayer,
    strain: { checkEveryMs: 0 },
  });
  await until(() => joined(lines, 'test model'), 'the join');
  stdin.write('start\n');
  await until(() => options.some(given => given?.processorMs === 0), 'an in-play reading');
  stdin.write('stop\n');
  assert.equal(await run, 0);
  assert.notEqual(options[0]?.processorMs, 0, 'the start-up reading samples the processor');
});

// The User's rule (2026-11-12): when another app's model fills the graphics card, Buddy moves to a desktop assistant.
// At start-up it waits for one before it offers to unload the other app's model.
const takenLine = "Graphics memory is taken by qwen3.5-27b in LM Studio, another app's model, so Buddy will use a desktop assistant instead.";
const waitingFor = /^Buddy is waiting up to .* for one to connect\. Type baseline to use the rules-based player now, or stop to quit\.$/;

test('when another app\'s model takes the room, Buddy waits for a desktop assistant instead of unloading it', async t => {
  const { calls, selectPlayer } = replaceOffer();
  const started = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local', '--may-unload-models'], measure: async () => short, selectPlayer, assistantWaitMs: 60_000,
  });
  await until(() => started.lines.some(line => waitingFor.test(line)), 'the wait');
  const { url, token } = readConnection(started.brainFile);
  assert.ok(started.lines.includes(takenLine), started.lines.join('\n'));
  assert.ok(started.lines.includes('To connect Claude or ChatGPT, add the tool helper (node src\\brain-mcp.js) to it and ask it to play as Buddy, ' +
    `or ask it to open the question page: ${url}/?token=${token}`), started.lines.join('\n'));
  await connectAssistant(started.brainFile);
  await until(() => joined(started.lines, 'desktop assistant'), 'the join');
  started.stdin.write('stop\n');
  assert.equal(await started.run, 0);
  assert.equal(calls.runs, 0, 'even with permission saved, the assistant comes first');
  assert.ok(started.lines.includes('A desktop assistant connected, so Buddy will use it for its moves.'));
});

test('typing baseline while Buddy waits for an assistant gives the rules-based player and unloads nothing', async t => {
  const { calls, selectPlayer } = replaceOffer();
  const started = await launch(t, tableHandler(new FakeFlammeRouge()), {
    argv: ['--local', '--may-unload-models'], measure: async () => short, selectPlayer, assistantWaitMs: 60_000,
  });
  await until(() => started.lines.some(line => waitingFor.test(line)), 'the wait');
  started.stdin.write('baseline\n');
  await until(() => joined(started.lines, 'deterministic'), 'the join');
  started.stdin.write('stop\n');
  assert.equal(await started.run, 0);
  assert.equal(calls.runs, 0);
  assert.ok(started.lines.includes('Buddy will use the rules-based player for its moves because you typed baseline.'), started.lines.join('\n'));
});

test('when the wait for an assistant runs out, Buddy goes on to offer unloading, with permission as before', async t => {
  const { calls, selectPlayer } = replaceOffer();
  const started = await launch(t, tableHandler(new FakeFlammeRouge()), { argv: ['--local', '--may-unload-models'], measure: async () => short, selectPlayer });
  await until(() => joined(started.lines, 'LM Studio qwen3-4b-instruct-2507'), 'the join');
  started.stdin.write('stop\n');
  assert.equal(await started.run, 0);
  assert.equal(calls.runs, 1);
  const at = text => started.lines.findIndex(line => line.startsWith(text));
  assert.ok(at('No desktop assistant connected within') > at(takenLine), started.lines.join('\n'));
  assert.ok(at('Buddy unloaded qwen3.5-27b') > at('No desktop assistant connected within'));
});

// Mid-game: short graphics memory, or a new model from another app, moves Buddy's moves to the assistant.
// A scripted stand-in answers every question on the brain port with its first letter.
// It long-polls the port for each question rather than asking on a timer, and answers.when(n) resolves on the
// n-th answer.
function scriptedAssistant(t, brainFile) {
  const events = eventSource();
  const state = { answered: 0, stopped: false, answers: n => events.when(() => state.answered >= n, `answer ${n} from the assistant`) };
  const halt = new AbortController();
  t.after(() => {
    state.stopped = true;
    halt.abort();
  });
  (async () => {
    await until(() => readConnection(brainFile), 'the connection file');
    const { url, token } = readConnection(brainFile);
    const headers = { authorization: 'Bearer ' + token };
    while (!state.stopped) {
      try {
        const question = await (await fetch(url + '/api/question?wait=25000', { headers, signal: halt.signal })).json();
        if (question.waiting) {
          const reply = await fetch(url + '/api/answer', {
            method: 'POST', headers: { ...headers, 'content-type': 'application/json' }, body: JSON.stringify({ id: question.id, letter: question.letters[0] }),
            signal: halt.signal,
          });
          if (reply.ok) {
            state.answered++;
            events.fire();
          }
        }
      } catch {
        return;
      }
    }
  })();
  return state;
}

// For a test that plays a table exchange: a generous slow-table limit, so a busy PC doesn't pause Buddy for a slow
// table. And the assistant connects while Buddy chooses its player, before the game starts: Buddy checks its
// memory on its first tick, so an assistant that connects only after the join can lose the race on a busy PC, and
// Buddy then pauses for one instead.
const patientStrain = { slowMs: 60_000 };
const connectingFirst = (started, player) => async () => {
  await connectAssistant((await started).brainFile);
  return player;
};

for (const cause of ['memory', 'model']) {
  test(`mid-game, ${cause === 'memory' ? 'short graphics memory' : 'a model another app loads'} hands Buddy's moves to a connected assistant with no restart`, async t => {
    const agent = new FakeFlammeRouge();
    const released = [];
    const player = {
      ...modelPlayer, provider: 'Ollama', name: 'test-model',
      pick: async () => assert.fail('the local model is not asked once the assistant has taken over'),
      release: async report => { released.push(true); report('Buddy unloaded test-model from Ollama to free graphics memory.'); },
    };
    let readings = 0;
    let listings = 0;
    let launched;
    const started = await (launched = launch(t, tableHandler(agent), {
      argv: ['--local'],
      measure: async () => (cause === 'memory' && readings++ > 0 ? short : plenty),
      listLoaded: async () => (cause === 'model' && listings++ > 0 ? [{ provider: 'LM Studio', name: 'gpt-oss-20b' }] : []),
      strain: { ...patientStrain, checkEveryMs: 0 },
      selectPlayer: () => connectingFirst(launched, player)(),
    }));
    const assistant = scriptedAssistant(t, started.brainFile);
    await started.lines.when(lines => joined(lines, 'test model'), 'the join');
    const stopHuman = driveHuman(t, agent, started.stdin, started.lines);
    await assistant.answers(2);
    stopHuman();
    started.stdin.write('stop\n');
    assert.equal(await started.run, 0);
    const why = cause === 'memory' ? 'The graphics card has less than 1 GB free' : 'Another app has loaded gpt-oss-20b in LM Studio';
    assert.ok(started.lines.includes(`${why}, so Buddy will release its local model and hand its moves to the desktop assistant for the rest of this game.`), started.lines.join('\n'));
    assert.equal(released.length, 1, 'released once, not again when Buddy stops');
    assert.ok(started.lines.includes(privacy));
    assert.ok(!started.lines.some(line => /^Buddy paused/.test(line)), 'no pause: the assistant took over');
  });
}

test('mid-game without an assistant Buddy pauses and offers to connect one or use baseline, and baseline releases its model', async t => {
  const agent = new FakeFlammeRouge();
  const released = [];
  let readings = 0;
  const started = await launch(t, tableHandler(agent), {
    argv: ['--local'], measure: async () => (readings++ > 0 ? short : plenty), strain: patientStrain,
    selectPlayer: async () => ({ ...modelPlayer, provider: 'Ollama', name: 'test-model', release: async () => { released.push(true); } }),
  });
  await started.lines.when(lines => joined(lines, 'test model'), 'the join');
  started.stdin.write('start\n');
  await until(() => agent.phase === 'placement', 'the start', 60_000);
  started.stdin.write('ready\n');
  await started.lines.when(lines => lines.some(line => /type baseline to carry on with the rules-based player\.$/.test(line)), 'the pause');
  assert.ok(started.lines.includes('Buddy paused because the graphics card has less than 1 GB free, and the game can freeze when it runs out. ' +
    'Connect a desktop assistant such as Claude or ChatGPT and type resume to let it take over, or type baseline to carry on with the rules-based player.'), started.lines.join('\n'));
  started.stdin.write('baseline\n');
  await started.lines.when(lines => lines.includes('Buddy will use the rules-based player for the rest of this game.'), 'the switch');
  await until(() => released.length === 1, 'the release', 60_000);
  started.stdin.write('stop\n');
  assert.equal(await started.run, 0);
  assert.equal(released.length, 1);
});

// Freeing at start-up (The User's addendum): a model that was already loaded, that Buddy tried and dropped, is
// freed when Buddy moves to the assistant, with permission, before the assistant's first move.
test('moving to an assistant at start-up frees an already-loaded model Buddy tried, only with permission', async t => {
  for (const argv of [['--local', '--may-unload-models'], ['--local']]) {
    const events = [];
    const restores = [];
    let brainFile;
    const used = {
      provider: 'LM Studio', name: 'qwen3-4b-instruct-2507',
      free: async ({ report, measure }) => {
        events.push(['free', typeof measure]);
        report('Buddy unloaded qwen3-4b-instruct-2507 from LM Studio. The graphics card has 20 GB free now, 2 GB more than before.');
        return async options => { restores.push(options.permitted); };
      },
    };
    const started = await launch(t, tableHandler(new FakeFlammeRouge()), {
      argv, measure: async () => plenty,
      selectPlayer: async () => {
        await connectAssistant(brainFile);
        return { refused: false, used: [used] };
      },
    }).then(result => {
      brainFile = result.brainFile;
      return result;
    });
    await until(() => joined(started.lines, 'desktop assistant'), 'the join');
    events.push(['joined']);
    started.stdin.write('stop\n');
    assert.equal(await started.run, 0);
    if (argv.length === 2) {
      assert.deepEqual(events, [['free', 'function'], ['joined']]);
      assert.deepEqual(restores, [true], 'offered back when Buddy stops, at once with the permission');
      const at = text => started.lines.findIndex(line => line.startsWith(text));
      assert.ok(at('Buddy unloaded qwen3-4b-instruct-2507') < at('Buddy will use a desktop assistant'), started.lines.join('\n'));
    } else {
      assert.deepEqual(events, [['joined']]);
      assert.ok(started.lines.includes('Buddy left qwen3-4b-instruct-2507 loaded in LM Studio. To let Buddy unload a model it was using when it moves to an assistant, ' +
        'start with --may-unload-models or set TTS_BUDDY_MAY_UNLOAD=1.'), started.lines.join('\n'));
    }
  }
});

test('mid-game the model is unloaded before the assistant answers its first question', async t => {
  const agent = new FakeFlammeRouge();
  let readings = 0;
  let answeredAtRelease;
  let assistant;
  let launched;
  const started = await (launched = launch(t, tableHandler(agent), {
    argv: ['--local'], measure: async () => (readings++ > 0 ? short : plenty), strain: patientStrain,
    selectPlayer: () => connectingFirst(launched, {
      ...modelPlayer, provider: 'Ollama', name: 'test-model', pick: async () => 'A',
      release: async () => { answeredAtRelease = assistant?.answered ?? 0; },
    })(),
  }));
  assistant = scriptedAssistant(t, started.brainFile);
  await started.lines.when(lines => joined(lines, 'test model'), 'the join');
  const stopHuman = driveHuman(t, agent, started.stdin, started.lines);
  await assistant.answers(1);
  stopHuman();
  started.stdin.write('stop\n');
  assert.equal(await started.run, 0);
  assert.equal(answeredAtRelease, 0, 'the unload came first');
});
