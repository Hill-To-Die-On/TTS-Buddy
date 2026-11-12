import assert from 'node:assert/strict';
import test from 'node:test';
import { createHandover } from '../src/handover.js';

// Handing over mid-game (docs/resource-awareness.md, "Handing over mid-game"). When graphics memory runs short, or
// another app loads a model, while Buddy plays with its own local model, Buddy releases that model and hands its
// moves to a connected desktop assistant from the next decision. All fakes: no model, port or table.

const lowReason = 'Buddy paused because the graphics card has less than 1 GB free, and the game can freeze when it runs out. ' +
  "Close programs or unload models you don't need, then type resume.";
const handOverLine = 'The graphics card has less than 1 GB free, so Buddy will release its local model and hand its moves to the desktop assistant for the rest of this game.';
const waitLine = 'Buddy paused because the graphics card has less than 1 GB free, and the game can freeze when it runs out. ' +
  'Connect a desktop assistant such as Claude or ChatGPT and type resume to let it take over, or type baseline to carry on with the rules-based player.';

function setup({ connected = false, loaded = [], release = true } = {}) {
  const logs = [];
  const brain = { up: connected, connected() { return this.up; } };
  const released = [];
  const model = {
    label: 'Ollama qwen3:4b', kind: 'model', provider: 'Ollama', name: 'qwen3:4b', usesGraphics: true,
    pick: async () => 'A', choose: async () => 'model move', explain: async () => 'a note',
    ...(release && { release: async report => { released.push(true); report('Buddy unloaded qwen3:4b from Ollama to free graphics memory.'); } }),
  };
  const assistant = { label: 'desktop assistant', kind: 'assistant', pick: async () => 'B', choose: async () => 'assistant move' };
  let listings = 0;
  const handover = createHandover({
    model, brain, log: line => logs.push(line), checkEveryMs: 0, now: () => 0,
    useAssistant: () => {
      logs.push('privacy line');
      return assistant;
    },
    known: [{ provider: 'LM Studio', name: 'qwen3.5-27b' }],
    listLoaded: async () => {
      listings++;
      return loaded;
    },
  });
  return { logs, brain, released, handover, listings: () => listings };
}

test('short of graphics memory with an assistant connected, Buddy releases its model and the next decision goes to the assistant', async () => {
  const { logs, released, handover } = setup({ connected: true });
  const { player } = handover;
  assert.equal(await player.pick({}), 'A');
  assert.equal(await handover.check(lowReason), null, 'no pause: the assistant takes over');
  assert.deepEqual(logs, [handOverLine, 'Buddy unloaded qwen3:4b from Ollama to free graphics memory.', 'privacy line']);
  assert.equal(released.length, 1);
  assert.equal(await player.pick({}), 'B');
  assert.equal(await player.choose({}), 'assistant move');
  assert.equal(await player.explain?.({}), undefined, 'the assistant does not explain lessons yet');
  assert.equal(player.kind, 'assistant');
  assert.equal(player.usesGraphics, false);

  // It stays on the assistant when memory recovers, and says nothing more.
  assert.equal(await handover.check(null), null);
  assert.equal(await handover.check(lowReason), null);
  assert.equal(logs.length, 3);
});

test('without an assistant Buddy pauses, offers to connect one or use baseline, and hands over once one connects', async () => {
  const { logs, brain, released, handover } = setup();
  assert.equal(await handover.check(lowReason), waitLine);
  assert.equal(released.length, 0, 'the model stays until there is someone to take over');
  assert.equal(await handover.player.pick({}), 'A');
  assert.deepEqual(logs, []);

  assert.equal(await handover.check(null), null, 'with memory back and no assistant, Buddy carries on with its model');
  brain.up = true;
  assert.equal(await handover.check(lowReason), null);
  assert.equal(await handover.player.pick({}), 'B');
  assert.equal(logs[0], handOverLine);
});

test('a model another app loads while Buddy plays moves Buddy to the assistant, but its own model and ones already loaded do not', async () => {
  const loaded = [
    { provider: 'LM Studio', name: 'qwen3.5-27b' },
    { provider: 'Ollama', name: 'qwen3:4b' },
  ];
  const quiet = setup({ connected: true, loaded });
  assert.equal(await quiet.handover.check(null), null);
  assert.deepEqual(quiet.logs, []);
  assert.equal(await quiet.handover.player.pick({}), 'A');

  const busy = setup({ connected: true, loaded: [...loaded, { provider: 'LM Studio', name: 'gpt-oss-20b' }] });
  assert.equal(await busy.handover.check(null), null);
  assert.equal(busy.logs[0], 'Another app has loaded gpt-oss-20b in LM Studio, so Buddy will release its local model and hand its moves to the desktop assistant for the rest of this game.');
  assert.equal(await busy.handover.player.pick({}), 'B');

  const alone = setup({ loaded: [{ provider: 'LM Studio', name: 'gpt-oss-20b' }] });
  assert.equal(await alone.handover.check(null),
    'Buddy paused because another app has loaded gpt-oss-20b in LM Studio, and two models beside the game can freeze it. ' +
    'Connect a desktop assistant such as Claude or ChatGPT and type resume to let it take over, or type baseline to carry on with the rules-based player.');
});

test('the loaded models are read at most every few seconds', async () => {
  let now = 0;
  let listings = 0;
  const handover = createHandover({
    model: { label: 'm', kind: 'model', provider: 'Ollama', name: 'm', usesGraphics: true, pick: async () => 'A' },
    brain: { connected: () => false }, log: () => {}, useAssistant: assert.fail, known: [],
    listLoaded: async () => { listings++; return []; }, now: () => now, checkEveryMs: 5000,
  });
  await handover.check(null);
  now = 1000;
  await handover.check(null);
  assert.equal(listings, 1);
  now = 6000;
  await handover.check(null);
  assert.equal(listings, 2);
});

test('a model that was loaded before Buddy started is left loaded, and baseline ends the watch', async () => {
  const { logs, handover } = setup({ connected: true, release: false });
  await handover.check(lowReason);
  assert.equal(logs[1], 'Buddy stopped using Ollama qwen3:4b. It was loaded before Buddy started, so Buddy left it loaded.');

  const ended = setup();
  ended.handover.stop();
  assert.equal(await ended.handover.check(lowReason), null, 'after baseline the rules-based player needs no graphics memory');
});

// Freeing the model Buddy was using (The User's addendum, 2026-11-12). The unload comes before the assistant's first
// move, with a fresh graphics reading, and a failed unload never stops the switch.
const connectedBrain = { connected: () => true };
const quietListing = { known: [], listLoaded: async () => [], checkEveryMs: 0, now: () => 0 };

test('Buddy unloads its own model before the assistant\'s first move, and a failed unload does not stop the switch', async () => {
  const measure = async () => ({ graphics: { freeBytes: 1 } });
  for (const fails of [false, true]) {
    const events = [];
    const logs = [];
    const handover = createHandover({
      ...quietListing, brain: connectedBrain, log: line => logs.push(line), measure,
      model: {
        label: 'Ollama qwen3:4b', kind: 'model', provider: 'Ollama', name: 'qwen3:4b', usesGraphics: true, pick: async () => assert.fail('the model is not asked'),
        release: async (_report, options) => {
          events.push(['release', options?.measure === measure]);
          if (fails) throw Error('busy');
        },
      },
      useAssistant: () => ({ kind: 'assistant', pick: async () => { events.push(['assistant']); return 'B'; } }),
    });
    assert.equal(await handover.check(lowReason), null);
    assert.equal(await handover.player.pick({}), 'B');
    assert.deepEqual(events, [['release', true], ['assistant']]);
    if (fails) assert.ok(logs.includes('Buddy could not unload its model (busy). Unload it yourself if you don\'t need it.'), logs.join('\n'));
  }
});

test('a model that was loaded before Buddy started is freed only with permission or a yes, before the assistant plays', async () => {
  const question = 'Buddy was using qwen3:4b in Ollama, which was loaded before Buddy started, and another app may be using it. ' +
    'Unload it now that the desktop assistant is playing? [y/N] ';
  const cases = [
    { mayUnload: true, freed: true },
    { mayUnload: false, answer: 'y', freed: true },
    { mayUnload: false, answer: '', freed: false, line: 'Buddy left qwen3:4b loaded in Ollama.' },
    { mayUnload: false, freed: false, line: 'Buddy left qwen3:4b loaded in Ollama. To let Buddy unload a model it was using when it moves to an assistant, ' +
      'start with --may-unload-models or set TTS_BUDDY_MAY_UNLOAD=1.' },
  ];
  for (const { mayUnload, answer, freed, line } of cases) {
    const events = [];
    const logs = [];
    const questions = [];
    const restores = [];
    const restore = async () => {};
    const handover = createHandover({
      ...quietListing, brain: connectedBrain, log: text => logs.push(text), measure: async () => null,
      mayUnload: () => mayUnload, onRestore: given => restores.push(given),
      ...(answer !== undefined && { ask: async text => { questions.push(text); return answer; } }),
      model: {
        label: 'Ollama qwen3:4b', kind: 'model', provider: 'Ollama', name: 'qwen3:4b', usesGraphics: true, pick: async () => 'A',
        borrowed: { provider: 'Ollama', name: 'qwen3:4b', free: async ({ measure }) => { events.push(['free', typeof measure]); return restore; } },
      },
      useAssistant: () => ({ kind: 'assistant', pick: async () => { events.push(['assistant']); return 'B'; } }),
    });
    await handover.check(lowReason);
    await handover.player.pick({});
    assert.deepEqual(events, freed ? [['free', 'function'], ['assistant']] : [['assistant']], JSON.stringify({ mayUnload, answer }));
    assert.deepEqual(restores, freed ? [restore] : [], 'what Buddy unloaded is offered back when it stops');
    if (answer !== undefined) assert.deepEqual(questions, [question]);
    if (line) assert.ok(logs.includes(line), logs.join('\n'));
  }
});
