import assert from 'node:assert/strict';
import test from 'node:test';
import { checkPinnedModel, defaultModel, selectLocalPlayer } from '../src/local-models.js';
import { GB, defaultResources, parseNvidiaSmi } from '../src/resources.js';

const ollama = 'http://127.0.0.1:11434';
const lmStudio = 'http://127.0.0.1:1234';
const unsloth = 'http://127.0.0.1:8888';
const smallModel = 'qwen2.5:1.5b';
const model = { name: defaultModel, size: 2500000000, details: { family: 'qwen3' } };
const lmModel = { key: 'qwen3-4b-instruct-2507', type: 'llm', format: 'gguf', size_bytes: 2500000000, loaded_instances: [] };
const turn = {
  scores: { buddy: 4, human: 2 },
  legalActions: ['9:1'],
  hand: [{ slot: 1, card: 'Boost' }],
  previews: [{ actionId: '9:1', buddy: 6, human: 2 }],
};
const chatReply = choice => ({ choices: [{ message: { content: JSON.stringify({ choice }) } }] });

function mockServers(t, routes) {
  const requests = [];
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    const body = options.body && JSON.parse(options.body);
    requests.push({ url, body, options });
    assert.equal(options.redirect, 'error');
    if (!routes[url]) throw new TypeError('fetch failed');
    return Response.json(routes[url](body, options));
  });
  return requests;
}

test('an Ollama load timeout falls through to the installed LM Studio model', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/generate']: () => { throw new DOMException('Request timed out', 'TimeoutError'); },
    [lmStudio + '/api/v1/models']: () => ({ models: [
      { ...lmModel, key: 'embedding-model', type: 'embedding' },
      { ...lmModel, key: 'remote-model', format: 'api' },
      { ...lmModel, key: 'huge-model', size_bytes: 20000000000 },
      lmModel,
    ] }),
    [lmStudio + '/api/v1/models/load']: body => {
      assert.deepEqual(body, { model: lmModel.key, context_length: 2048 });
      return { status: 'loaded', instance_id: 'local-qwen-instance' };
    },
    [lmStudio + '/v1/chat/completions']: body => {
      assert.equal(body.model, 'local-qwen-instance');
      const choices = body.response_format.json_schema.schema.properties.choice.enum;
      return chatReply(choices.length === 1 ? 'A' : 'B');
    },
  });
  const player = await selectLocalPlayer({ report: line => logs.push(line), confirmDownload: assert.fail });
  assert.match(player.label, /^LM Studio .*qwen3/);
  assert.match(logs.join('\n'), /Ollama.*timed out/i);
  assert.equal(requests.find(({ url }) => url.endsWith('/generate')).body.options.num_ctx, 2048);
  assert.equal(await player.choose(turn), '9:1');
});

test('a valid but losing probe response is rejected, and only the active Unsloth model is tried', async t => {
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model, { ...model, name: 'qwen3:cloud', remote_host: 'https://ollama.com' }] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"A"}' }),
    [unsloth + '/v1/models']: () => ({ data: [
      { id: 'unsloth/unloaded-GGUF', loaded: false },
      { id: 'unsloth/already-loaded-GGUF', loaded: true },
    ] }),
    [unsloth + '/v1/chat/completions']: (body, options) => {
      assert.equal(body.model, 'unsloth/already-loaded-GGUF');
      assert.equal(options.headers.authorization, 'Bearer example-key');
      return chatReply('B');
    },
  });
  const player = await selectLocalPlayer({ unslothKey: 'example-key', confirmDownload: assert.fail });
  assert.match(player.label, /^Unsloth Studio/);
  assert.equal(requests.filter(({ url }) => url.endsWith('/generate')).length, 1);
});

test('Ollama keeps the reduced context for ordinary turns after the startup probe', async t => {
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/generate']: body => {
      assert.equal(body.options.num_ctx, 2048);
      assert.equal(body.think, false);
      const choices = body.format.properties.choice.enum;
      return { response: JSON.stringify({ choice: choices.length === 1 ? 'A' : 'B' }) };
    },
  });
  const player = await selectLocalPlayer({ confirmDownload: assert.fail });
  assert.equal(await player.choose(turn), '9:1');
});

test('an approved download installs an allowlisted model once and verifies it before use', async t => {
  let downloaded = false;
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [] }),
    [ollama + '/api/generate']: body => {
      assert.ok(downloaded);
      assert.equal(body.model, defaultModel);
      return { response: '{"choice":"B"}' };
    },
  });
  const player = await selectLocalPlayer({
    confirmDownload: async ({ model }) => {
      assert.equal(model, defaultModel);
      return true;
    },
    pull: async name => {
      assert.equal(downloaded, false);
      assert.equal(name, defaultModel);
      downloaded = true;
    },
  });
  assert.match(player.label, /^Ollama /);
});

test('a failed installed model offers a smaller alternative and declining leaves it untouched', async t => {
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/generate']: () => ({ response: 'I choose option B.' }),
  });
  const logs = [];
  const player = await selectLocalPlayer({
    confirmDownload: async ({ model }) => {
      assert.equal(model, smallModel);
      return false;
    },
    pull: assert.fail,
    report: line => logs.push(line),
  });
  assert.equal(player, undefined);
  assert.equal(requests.filter(({ url }) => url.endsWith('/generate')).length, 1);
  assert.match(logs.join('\n'), /ollama pull qwen2\.5:1\.5b/);
});

test('the selected provider also answers lettered questions from other games', async t => {
  const question = { prompt: 'Pick a card for Flamme Rouge.', letters: ['A', 'B', 'C'], name: 'flamme_rouge_turn' };
  const requests = mockServers(t, {
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'loaded-1' }] }] }),
    [lmStudio + '/v1/chat/completions']: body => {
      const choices = body.response_format.json_schema.schema.properties.choice.enum;
      return chatReply(choices.length === 3 ? 'C' : choices.length === 1 ? 'A' : 'B');
    },
  });
  const player = await selectLocalPlayer({ confirmDownload: assert.fail });
  assert.equal(await player.pick(question), 'C');
  const asked = requests.at(-1).body;
  assert.equal(asked.response_format.json_schema.name, 'flamme_rouge_turn');
  assert.match(asked.messages[0].content, /^Pick a card for Flamme Rouge\.\nUse the exact format/);
});

test('an Ollama provider picks letters with the same reduced context', async t => {
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/generate']: body => {
      assert.equal(body.options.num_ctx, 2048);
      const choices = body.format.properties.choice.enum;
      return { response: JSON.stringify({ choice: choices.length === 3 ? 'Z' : 'B' }) };
    },
  });
  const player = await selectLocalPlayer({ confirmDownload: assert.fail });
  await assert.rejects(() => player.pick({ prompt: 'x', letters: ['A', 'B', 'C'], name: 'flamme_rouge_turn' }), /Invalid model response/);
});

test('headless startup neither downloads nor suggests pulling an already installed model', async t => {
  const logs = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model, { ...model, name: smallModel }] }),
    [ollama + '/api/generate']: () => ({ response: '{}' }),
  });
  assert.equal(await selectLocalPlayer({ pull: assert.fail, report: line => logs.push(line) }), undefined);
  assert.doesNotMatch(logs.join('\n'), /ollama pull/);
});

// Loading a second model while another is in memory can starve the game of graphics memory (seen live: with a
// large model already loaded in LM Studio, loading Ollama's copy froze Tabletop Simulator). So a suitable model
// that is already loaded comes before one that would have to be loaded.
test('a model already loaded in LM Studio is used before loading the Ollama default', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => assert.fail('Ollama should not be asked to load its model'),
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'already-loaded' }] }] }),
    [lmStudio + '/api/v1/models/load']: () => assert.fail('nothing new should be loaded'),
    [lmStudio + '/v1/chat/completions']: body => {
      assert.equal(body.model, 'already-loaded');
      const choices = body.response_format.json_schema.schema.properties.choice.enum;
      return chatReply(choices.length === 1 ? 'A' : 'B');
    },
  });
  const player = await selectLocalPlayer({ report: line => logs.push(line), confirmDownload: assert.fail });
  assert.match(player.label, /^LM Studio qwen3-4b/);
  assert.equal(requests.filter(({ url }) => url.endsWith('/generate')).length, 0);
  assert.doesNotMatch(logs.join('\n'), /Ollama/);
});

test('the Ollama default still comes first when it is the model already loaded', async t => {
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [{ name: defaultModel, model: defaultModel }] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'also-loaded' }] }] }),
    [lmStudio + '/v1/chat/completions']: () => assert.fail('LM Studio should not be tried'),
  });
  const player = await selectLocalPlayer({ confirmDownload: assert.fail });
  assert.match(player.label, /^Ollama /);
  assert.equal(requests.filter(({ url }) => url.endsWith('/generate')).length, 1);
});

// A large model already in memory leaves no room for another: Buddy uses a suitable loaded model or none at all.
const bigModel = { key: 'qwen3.5-27b', type: 'vlm', format: 'gguf', size_bytes: 13000000000, loaded_instances: [{ id: 'qwen3.5-27b' }] };
test('Buddy loads nothing beside a large model that is already loaded', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [lmStudio + '/api/v1/models']: () => ({ models: [bigModel, lmModel] }),
  });
  const player = await selectLocalPlayer({ report: line => logs.push(line), confirmDownload: assert.fail });
  assert.equal(player?.refused, true, 'Buddy chose not to use a model, rather than finding none');
  assert.equal(requests.filter(({ url }) => /\/(generate|load|chat\/completions)$/.test(url)).length, 0, 'no model was loaded or asked');
  assert.match(logs.join('\n'), /LM Studio has qwen3\.5-27b loaded \(about 12 GB\)\. Buddy won't load another model beside it/);
  assert.match(logs.join('\n'), /--baseline/);
});

test('a suitable model that is already loaded is still used beside a large one', async t => {
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [lmStudio + '/api/v1/models']: () => ({ models: [bigModel, { ...lmModel, loaded_instances: [{ id: 'small-loaded' }] }] }),
    [lmStudio + '/v1/chat/completions']: body => {
      const choices = body.response_format.json_schema.schema.properties.choice.enum;
      return chatReply(choices.length === 1 ? 'A' : 'B');
    },
  });
  const player = await selectLocalPlayer({ confirmDownload: assert.fail });
  assert.match(player.label, /^LM Studio qwen3-4b/);
});

test('loading a model while another is loaded comes with a plain warning', async t => {
  const logs = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [{ name: 'llama3.2:3b', size: 2000000000 }] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
  });
  const player = await selectLocalPlayer({ report: line => logs.push(line), confirmDownload: assert.fail });
  assert.match(player.label, /^Ollama /);
  assert.match(logs.join('\n'), /Ollama already has llama3\.2:3b loaded\. Loading .* as well can slow Tabletop Simulator down/);
});

// Hardware and resource awareness (docs/resource-awareness.md). Buddy measures free graphics memory and keeps the
// game's reserve free. These fakes stand in for nvidia-smi's reading; no real model is loaded.
const system = { totalBytes: 64 * GB, freeBytes: 40 * GB };
const freeCard = (freeGb, systemFreeGb = 40) => ({
  graphics: { name: 'Test card', totalBytes: 24 * GB, usedBytes: (24 - freeGb) * GB, freeBytes: freeGb * GB, utilization: 5 },
  system: { ...system, freeBytes: systemFreeGb * GB },
});
const busyCard = { graphics: parseNvidiaSmi('NVIDIA GeForce RTX 4090, 24564, 23231, 908, 100'), system };
const asked = requests => requests.filter(({ url }) => /\/(generate|load|chat\/completions)$/.test(url));
const okChat = body => {
  const choices = body.response_format.json_schema.schema.properties.choice.enum;
  return chatReply(choices.length === 1 ? 'A' : 'B');
};

test('with the card nearly full Buddy uses no local model, names what is loaded and suggests --baseline', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [lmStudio + '/api/v1/models']: () => ({ models: [bigModel, lmModel] }),
  });
  const player = await selectLocalPlayer({
    hardware: busyCard, resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail, pull: assert.fail,
  });
  assert.equal(player?.refused, true);
  assert.equal(asked(requests).length, 0, 'not even the loaded 27B model is asked');
  assert.ok(logs.includes('24 GB graphics card, 1 GB free. LM Studio has qwen3.5-27b loaded. ' +
    'Buddy needs 3 GB free for Tabletop Simulator and Windows, so it won\'t use a local model.'), logs.join('\n'));
  assert.ok(logs.includes('Unload qwen3.5-27b in LM Studio to make room, or start with --baseline to play against the rules-based Buddy.'));
  assert.doesNotMatch(logs.join('\n'), /Testing|ollama pull/);
});

test('with plenty of graphics memory free Buddy chooses exactly as before and says what it found', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => assert.fail('Ollama should not be asked to load its model'),
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'already-loaded' }] }] }),
    [lmStudio + '/v1/chat/completions']: okChat,
  });
  const player = await selectLocalPlayer({ hardware: freeCard(14), resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail });
  assert.match(player.label, /^LM Studio qwen3-4b/);
  assert.equal(asked(requests).length, 1);
  assert.ok(logs.includes('24 GB graphics card, 14 GB free. LM Studio has qwen3-4b-instruct-2507 loaded. ' +
    'Buddy keeps 3 GB free for Tabletop Simulator and Windows, so it can use a model that is already loaded or load another of up to 10 GB.'), logs.join('\n'));

  const quiet = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [{ name: 'llama3.2:3b', size: 2000000000 }] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
  });
  const loaded = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, report: line => quiet.push(line), confirmDownload: assert.fail });
  assert.match(loaded.label, /^Ollama qwen3:4b/);
  assert.doesNotMatch(quiet.join('\n'), /can slow Tabletop Simulator down/, 'the measured fit replaces the vague warning');
});

test('a model that would not leave the reserve is skipped and the next one that fits is tried', async t => {
  const logs = [];
  const loads = [];
  const small = { ...lmModel, size_bytes: 1200000000 };
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => assert.fail('the Ollama default does not fit'),
    [lmStudio + '/api/v1/models']: () => ({ models: [small] }),
    [lmStudio + '/api/v1/models/load']: body => {
      loads.push(body.model);
      return { status: 'loaded', instance_id: 'small-instance' };
    },
    [lmStudio + '/v1/chat/completions']: okChat,
  });
  const player = await selectLocalPlayer({ hardware: freeCard(5.5), resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail });
  assert.match(player.label, /^LM Studio qwen3-4b/);
  assert.deepEqual(loads, ['qwen3-4b-instruct-2507']);
  assert.ok(logs.includes(`Buddy won't load Ollama ${defaultModel}: it needs about 3 GB of graphics memory and only 2 GB can be spared.`), logs.join('\n'));
});

test('a game that asks for a bigger reserve leaves less room for a model', async t => {
  const logs = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => assert.fail('nothing fits beside a 7 GB reserve'),
  });
  const player = await selectLocalPlayer({
    hardware: freeCard(8), resources: { graphicsReserveBytes: 7 * GB }, report: line => logs.push(line), confirmDownload: assert.fail,
  });
  assert.equal(player?.refused, true);
  assert.match(logs.join('\n'), /Buddy keeps 7 GB free for Tabletop Simulator and Windows/);
});

test('when no model fits Buddy loads nothing, offers no download and says what to do', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
  });
  const player = await selectLocalPlayer({ hardware: freeCard(4), resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail, pull: assert.fail });
  assert.equal(player?.refused, true);
  assert.equal(asked(requests).length, 0);
  assert.ok(logs.includes('No local model fits in the graphics memory Buddy can spare. ' +
    'Unload a model or close programs that use the graphics card, or start with --baseline to play against the rules-based Buddy.'), logs.join('\n'));
});

test('a download is offered only when the offered model fits', async t => {
  let offered;
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
  });
  await selectLocalPlayer({ hardware: freeCard(10), resources: defaultResources, confirmDownload: async offer => { offered = offer.model; return false; } });
  assert.equal(offered, defaultModel);
});

test('short of system memory, Buddy only uses a model that is already loaded', async t => {
  const logs = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => assert.fail('nothing new is loaded'),
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'small-loaded' }] }] }),
    [lmStudio + '/v1/chat/completions']: okChat,
  });
  const player = await selectLocalPlayer({ hardware: freeCard(20, 3), resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail });
  assert.match(player.label, /^LM Studio qwen3-4b/);
  assert.match(logs.join('\n'), /This PC has 3 GB of memory free and Buddy keeps 4 GB free for Windows, so it won't load a model\./);
});

test('without nvidia-smi Buddy says so and keeps today\'s cautious rule', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [lmStudio + '/api/v1/models']: () => ({ models: [bigModel, lmModel] }),
  });
  const hardware = { graphics: null, problem: 'nvidia-smi was not found', system };
  const player = await selectLocalPlayer({ hardware, resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail });
  assert.equal(player?.refused, true);
  assert.equal(asked(requests).length, 0);
  assert.ok(logs.includes('Buddy could not read the graphics card\'s memory (nvidia-smi was not found), ' +
    'so it will play safe and won\'t load a model beside one over 6 GB that is already loaded.'));
  assert.match(logs.join('\n'), /LM Studio has qwen3\.5-27b loaded \(about 12 GB\)\. Buddy won't load another model beside it/);

  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
  });
  const fallback = await selectLocalPlayer({ hardware, resources: defaultResources, confirmDownload: assert.fail });
  assert.match(fallback.label, /^Ollama /, 'with nothing large loaded it still loads the default, as today');
});

// An explicit TTS_BUDDY_MODEL still wins (decision 7): the same findings, and a clear warning if it doesn't fit.
const pinned = 'qwen3:4b-instruct-2507-q4_K_M';
async function pinnedLines(t, hardware, { tags = [model], ps = [], lm = [] } = {}) {
  const logs = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: tags }),
    [ollama + '/api/ps']: () => ({ models: ps }),
    [lmStudio + '/api/v1/models']: () => ({ models: lm }),
  });
  await checkPinnedModel({ model: pinned, baseUrl: ollama, hardware, resources: defaultResources, report: line => logs.push(line) });
  return logs;
}

test('a pinned model that fits gets the findings and no warning', async t => {
  assert.deepEqual(await pinnedLines(t, freeCard(20)),
    [`24 GB graphics card, 20 GB free. Buddy keeps 3 GB free for Tabletop Simulator and Windows, and ${pinned} fits.`]);
  assert.deepEqual(await pinnedLines(t, freeCard(4), { ps: [{ name: pinned, size: 2500000000 }] }),
    [`24 GB graphics card, 4 GB free. Ollama has ${pinned} loaded. Buddy keeps 3 GB free for Tabletop Simulator and Windows, and ${pinned} fits.`],
    'a pinned model that is already loaded needs only the reserve');
});

test('a pinned model that does not fit gets a clear warning and is still used', async t => {
  assert.deepEqual(await pinnedLines(t, busyCard, { lm: [bigModel] }), [
    '24 GB graphics card, 1 GB free. LM Studio has qwen3.5-27b loaded. Buddy needs 3 GB free for Tabletop Simulator and Windows.',
    `Warning: there is no room for ${pinned} beside the game. Buddy will use it because TTS_BUDDY_MODEL is set, but the game may slow down or stop responding.`,
  ]);
  assert.deepEqual(await pinnedLines(t, freeCard(5), { tags: [{ ...model, size: 4000000000 }] }), [
    '24 GB graphics card, 5 GB free. Buddy keeps 3 GB free for Tabletop Simulator and Windows.',
    `Warning: ${pinned} needs about 5 GB of graphics memory and only 2 GB can be spared. Buddy will use it because TTS_BUDDY_MODEL is set, but the game may slow down or stop responding.`,
  ]);
});

test('a pinned model Buddy cannot measure is named honestly', async t => {
  assert.deepEqual(await pinnedLines(t, { graphics: null, problem: 'nvidia-smi was not found', system }),
    [`Buddy could not read the graphics card's memory (nvidia-smi was not found), so it can't check that ${pinned} fits.`]);
  assert.deepEqual(await pinnedLines(t, freeCard(20), { tags: [] }),
    [`24 GB graphics card, 20 GB free. Buddy keeps 3 GB free for Tabletop Simulator and Windows, but it could not find ${pinned} in Ollama to check that it fits.`]);
});

// Seen live: LM Studio lists a loaded 27B model as a text model, and asking it even one sample turn froze
// Tabletop Simulator. When graphics memory can't be measured, a model over the size limit is never used, loaded or not.
test('without a measurement a large text model that is already loaded is never used', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...bigModel, type: 'llm' }, lmModel] }),
    [lmStudio + '/v1/chat/completions']: () => assert.fail('the large model must not be asked anything'),
  });
  for (const hardware of [null, { graphics: null, problem: 'nvidia-smi was not found', system }]) {
    const player = await selectLocalPlayer({ hardware, report: line => logs.push(line), confirmDownload: assert.fail });
    assert.equal(player?.refused, true);
  }
  assert.equal(requests.filter(({ url }) => /\/(generate|load|chat\/completions)$/.test(url)).length, 0);
  assert.match(logs.join('\n'), /LM Studio has qwen3\.5-27b loaded \(about 12 GB\)\. Buddy won't load another model beside it/);
});
