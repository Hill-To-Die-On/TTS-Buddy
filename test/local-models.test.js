import assert from 'node:assert/strict';
import test from 'node:test';
import { checkPinnedModel, defaultModel, listLoadedModels, pinnedRelease, selectLocalPlayer } from '../src/local-models.js';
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
const roomy = { graphics: { name: 'Test card', totalBytes: 24 * GB, usedBytes: 4 * GB, freeBytes: 20 * GB, utilization: 5 }, system: { totalBytes: 64 * GB, freeBytes: 40 * GB } };

// Unsloth Studio's /v1/models scans the whole model folder on disk and can hang its backend, so Buddy never asks
// for it (The User's rule). Every test fails if any code path does.
const unslothModelScan = 'http://127.0.0.1:8888/v1/models';
function mockServers(t, routes) {
  const requests = [];
  t.after(() => assert.deepEqual(requests.filter(({ url }) => url === unslothModelScan).map(({ url }) => url), [], 'Unsloth /v1/models was requested'));
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    const body = options.body && JSON.parse(options.body);
    requests.push({ url, body, options });
    assert.equal(options.redirect, 'error');
    if (!routes[url]) throw new TypeError('fetch failed');
    const answer = await routes[url](body, options);
    return answer instanceof Response ? answer : Response.json(answer);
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
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
    [unsloth + '/api/inference/loaded-models']: (_body, options) => {
      assert.equal(options.headers.authorization, 'Bearer example-key');
      return { data: [{ id: 'unsloth/already-loaded-GGUF', context_length: 8192 }] };
    },
    [unsloth + '/v1/chat/completions']: (body, options) => {
      assert.equal(body.model, 'unsloth/already-loaded-GGUF');
      assert.equal(options.headers.authorization, 'Bearer example-key');
      return chatReply('A');
    },
  });
  const player = await selectLocalPlayer({ hardware: roomy, unslothKey: 'example-key', confirmDownload: assert.fail });
  assert.match(player.label, /^Ollama /, 'the loaded Unsloth model lost the sample turn, so the next one was tried');
  assert.equal(requests.filter(({ url }) => url.endsWith('/v1/chat/completions')).length, 1);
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

test('without a measurement nothing is loaded beside another model', async t => {
  const logs = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [{ name: 'llama3.2:3b', size: 2000000000 }] }),
    [ollama + '/api/generate']: () => assert.fail('nothing is loaded beside another model'),
  });
  const player = await selectLocalPlayer({ report: line => logs.push(line), confirmDownload: assert.fail, pull: assert.fail });
  assert.equal(player?.refused, true);
  assert.match(logs.join('\n'), /Ollama has llama3\.2:3b loaded \(about 2 GB\)\. Buddy won't load another model beside it/);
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
    'so it will play safe: it won\'t use a model over 6 GB or load one beside another model.'));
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

// Every message counts a GB as 2^30 bytes, so the cautious "over 6 GB" rule must mean the same 6 GB.
test('without a measurement the 6 GB limit is the 6 GB Buddy says, counted in 2^30 bytes', async t => {
  const hardware = { graphics: null, problem: 'nvidia-smi was not found', system };
  for (const [size, used] of [[6_200_000_000, true], [6 * GB, true], [6 * GB + 1, false]]) {
    const generated = [];
    mockServers(t, {
      [ollama + '/api/tags']: () => ({ models: [{ ...model, name: 'mid:6b', size }] }),
      [ollama + '/api/ps']: () => ({ models: [] }),
      [ollama + '/api/generate']: body => {
        generated.push(body.model);
        return { response: '{"choice":"B"}' };
      },
    });
    const player = await selectLocalPlayer({ hardware, resources: defaultResources, confirmDownload: async () => false });
    assert.equal(generated.includes('mid:6b'), used, `a ${size}-byte model ${used ? 'is' : 'is not'} used`);
    if (used) assert.equal(player.label, 'Ollama mid:6b');
  }
});

// The updated design: no fixed size limit when graphics memory can be measured. A model of any size is a candidate
// if it fits with the reserve to spare, or if the reserve is still free with it already loaded.
test('with room to spare a large model is fine, loaded or not', async t => {
  const loadedBig = { ...bigModel, type: 'llm' };
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [lmStudio + '/api/v1/models']: () => ({ models: [loadedBig] }),
    [lmStudio + '/v1/chat/completions']: body => {
      assert.equal(body.model, 'qwen3.5-27b');
      return okChat(body);
    },
  });
  const loaded = await selectLocalPlayer({ hardware: freeCard(14), resources: defaultResources, confirmDownload: assert.fail });
  assert.equal(loaded.label, 'LM Studio qwen3.5-27b', 'a loaded model comes first, whatever its size');

  const large = { ...model, name: 'qwen3:14b', size: 13000000000 };
  const generated = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [large] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: body => {
      generated.push(body.model);
      return { response: '{"choice":"B"}' };
    },
  });
  const installed = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, confirmDownload: assert.fail });
  assert.equal(installed.label, 'Ollama qwen3:14b');
  assert.deepEqual(generated, ['qwen3:14b']);
});

test('among models that fit: a loaded one, then the game\'s tested models, then the Ollama default, then the rest', async t => {
  const logs = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [{ ...model, name: 'llama3.2:3b', size: 2000000000 }, model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"A"}' }),
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, key: 'tested-model' }] }),
    [lmStudio + '/api/v1/models/load']: () => ({ status: 'loaded', instance_id: 'tested-instance' }),
    [lmStudio + '/v1/chat/completions']: () => chatReply('A'),
    [unsloth + '/api/inference/loaded-models']: () => ({ data: [{ id: 'unsloth/loaded-GGUF' }] }),
    [unsloth + '/v1/chat/completions']: () => chatReply('A'),
  });
  const resources = { ...defaultResources, testedModels: ['tested-model'] };
  await selectLocalPlayer({ hardware: freeCard(20), resources, report: line => logs.push(line), confirmDownload: async () => false });
  assert.deepEqual(logs.filter(line => line.startsWith('Testing ')), [
    'Testing Unsloth Studio unsloth/loaded-GGUF on a sample turn.',
    'Testing LM Studio tested-model on a sample turn.',
    `Testing Ollama ${defaultModel} on a sample turn.`,
  ], 'three models are tried at most, best first');
});

test('Buddy measures again before each load and skips a model that no longer fits', async t => {
  const logs = [];
  let readings = 0;
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => assert.fail('the card filled up before the load'),
  });
  const player = await selectLocalPlayer({
    hardware: freeCard(20), resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail,
    measure: async () => { readings++; return freeCard(4); },
  });
  assert.equal(player?.refused, true);
  assert.ok(readings >= 1);
  assert.ok(logs.includes(`Buddy won't load Ollama ${defaultModel}: it needs about 3 GB of graphics memory and only 1 GB can be spared.`), logs.join('\n'));
});

test('a model that slows the table while it answers its sample turn is dropped, and the next is tried', async t => {
  const logs = [];
  const verdicts = [{ slow: true, answers: 2 }, { slow: false, answers: 1 }];
  let watches = 0;
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'heavy-loaded' }] }] }),
    [lmStudio + '/v1/chat/completions']: okChat,
  });
  const player = await selectLocalPlayer({
    hardware: freeCard(20), resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail,
    watchTable: () => {
      const verdict = verdicts[watches++];
      return { stop: async () => verdict };
    },
  });
  assert.equal(watches, 2);
  assert.match(player.label, /^Ollama /);
  assert.ok(logs.includes('Buddy won\'t use LM Studio qwen3-4b-instruct-2507: the table took more than 3 seconds to answer twice in a row ' +
    'while it was thinking, so it is too heavy for this PC right now.'), logs.join('\n'));
});

test('each game can supply its own start-up sample turns', async t => {
  const sample = { question: { prompt: 'Pick the third card.', letters: ['A', 'B', 'C'], name: 'sample_turn' }, answer: 'C' };
  const asked = [];
  mockServers(t, {
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'loaded-1' }] }] }),
    [lmStudio + '/v1/chat/completions']: body => {
      asked.push(body.messages[0].content);
      return chatReply(body.response_format.json_schema.schema.properties.choice.enum.length === 3 ? 'C' : 'B');
    },
  });
  const player = await selectLocalPlayer({ sampleTurns: [sample], confirmDownload: assert.fail });
  assert.match(player.label, /^LM Studio /);
  assert.equal(asked.length, 1);
  assert.match(asked[0], /^Pick the third card\./);

  const logs = [];
  mockServers(t, {
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'loaded-1' }] }] }),
    [lmStudio + '/v1/chat/completions']: () => chatReply('A'),
  });
  assert.equal((await selectLocalPlayer({ sampleTurns: [sample], report: line => logs.push(line), confirmDownload: assert.fail })).choose, undefined);
  assert.match(logs.join('\n'), /failed the startup check \(missed the best answer\)/);
});

// Buddy tidies up after itself: it unloads a model it loaded, and only such a model, when start-up drops it (before
// the next candidate, so two candidates are never in memory together) and when Buddy stops. All fakes.
const unloadLines = logs => logs.filter(line => /unload/i.test(line));
const testedLm = { ...defaultResources, testedModels: [lmModel.key] };

test('a model Buddy loaded and then dropped at start-up is unloaded before the next one is tried', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
    [lmStudio + '/api/v1/models']: () => ({ models: [lmModel] }),
    [lmStudio + '/api/v1/models/load']: () => ({ status: 'loaded', instance_id: 'buddy-instance-1' }),
    [lmStudio + '/v1/chat/completions']: () => chatReply('A'),
    [lmStudio + '/api/v1/models/unload']: body => ({ instance_id: body.instance_id }),
  });
  const player = await selectLocalPlayer({ hardware: freeCard(20), resources: testedLm, report: line => logs.push(line), confirmDownload: assert.fail });
  assert.match(player.label, /^Ollama /);
  const order = requests.map(({ url }) => url.replace(/^http:\/\/127\.0\.0\.1:\d+/, '')).filter(path => /\/(load|unload|chat\/completions|generate)$/.test(path));
  assert.deepEqual(order, ['/api/v1/models/load', '/v1/chat/completions', '/api/v1/models/unload', '/api/generate'],
    'the dropped model is unloaded before the next one is loaded');
  assert.deepEqual(requests.find(({ url }) => url.endsWith('/unload')).body, { instance_id: 'buddy-instance-1' });
  assert.deepEqual(unloadLines(logs), ['Buddy unloaded qwen3-4b-instruct-2507 from LM Studio to free graphics memory.']);
});

test('a model dropped for slowing the table is unloaded too, by its own provider call', async t => {
  const logs = [];
  let loaded = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: loaded }),
    [ollama + '/api/generate']: body => {
      if (body.keep_alive === 0) {
        loaded = [];
        return { done: true, done_reason: 'unload' };
      }
      loaded = [{ name: defaultModel, model: defaultModel, size: 2500000000 }];
      return { response: '{"choice":"B"}' };
    },
  });
  const player = await selectLocalPlayer({
    hardware: freeCard(20), resources: defaultResources, report: line => logs.push(line), confirmDownload: async () => false,
    watchTable: () => ({ stop: async () => ({ slow: true, answers: 2 }) }),
  });
  assert.equal(player, undefined);
  assert.deepEqual(requests.filter(({ body }) => body?.keep_alive === 0).map(({ body }) => body), [{ model: defaultModel, keep_alive: 0 }]);
  assert.deepEqual(unloadLines(logs), [`Buddy unloaded ${defaultModel} from Ollama to free graphics memory.`]);
});

test('a model that was already loaded when Buddy started is never unloaded', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [{ name: defaultModel, model: defaultModel, size: 2500000000 }] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"A"}' }),
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'player-instance' }] }] }),
    [lmStudio + '/v1/chat/completions']: () => chatReply('A'),
    [lmStudio + '/api/v1/models/unload']: () => assert.fail('the player\'s own model must stay loaded'),
  });
  const player = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, report: line => logs.push(line), confirmDownload: async () => false });
  assert.equal(player.choose, undefined, 'no player');
  assert.deepEqual(player.used.map(({ provider }) => provider), ['Ollama', 'LM Studio'], 'offered to free only with permission, later');
  assert.equal(requests.filter(({ body }) => body?.keep_alive === 0).length, 0);
  assert.deepEqual(unloadLines(logs), []);

  mockServers(t, {
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'player-instance' }] }] }),
    [lmStudio + '/v1/chat/completions']: okChat,
  });
  const kept = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, confirmDownload: assert.fail });
  assert.equal(kept.release, undefined, 'nothing to unload when Buddy stops');
});

test('the model Buddy loaded can be unloaded when Buddy stops, once', async t => {
  const logs = [];
  let loaded = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: loaded }),
    [ollama + '/api/generate']: body => {
      loaded = body.keep_alive === 0 ? [] : [{ name: defaultModel, model: defaultModel }];
      return body.keep_alive === 0 ? { done: true } : { response: '{"choice":"B"}' };
    },
  });
  const player = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, confirmDownload: assert.fail });
  assert.equal(typeof player.release, 'function');
  await player.release(line => logs.push(line));
  await player.release(line => logs.push(line));
  assert.equal(requests.filter(({ body }) => body?.keep_alive === 0).length, 1);
  assert.deepEqual(logs, [`Buddy unloaded ${defaultModel} from Ollama to free graphics memory.`]);
});

test('an Ollama model whose keep-alive already ran out needs no unload', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
  });
  const player = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, confirmDownload: assert.fail });
  await player.release(line => logs.push(line));
  assert.equal(requests.filter(({ body }) => body?.keep_alive === 0).length, 0);
  assert.deepEqual(logs, []);
});

test('a failed unload prints one plain line and lets Buddy carry on', async t => {
  const logs = [];
  mockServers(t, {
    [lmStudio + '/api/v1/models']: () => ({ models: [lmModel] }),
    [lmStudio + '/api/v1/models/load']: () => ({ status: 'loaded', instance_id: 'buddy-instance-2' }),
    [lmStudio + '/v1/chat/completions']: okChat,
    [lmStudio + '/api/v1/models/unload']: () => new Response('busy', { status: 500 }),
  });
  const player = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, confirmDownload: assert.fail });
  await player.release(line => logs.push(line));
  assert.deepEqual(logs, ['Buddy could not unload qwen3-4b-instruct-2507 from LM Studio (HTTP 500). Unload it there yourself if you don\'t need it.']);
});

test('a pinned model is unloaded at the end only if it was not loaded when Buddy started', async t => {
  const pinned = defaultModel;
  const logs = [];
  let loaded = [];
  const requests = mockServers(t, {
    [ollama + '/api/ps']: () => ({ models: loaded }),
    [ollama + '/api/generate']: body => {
      loaded = [];
      return { done: body.keep_alive === 0 };
    },
  });
  const release = await pinnedRelease({ model: pinned, baseUrl: ollama });
  assert.equal(typeof release, 'function');
  loaded = [{ name: pinned, model: pinned }];
  await release(line => logs.push(line));
  assert.deepEqual(requests.filter(({ body }) => body?.keep_alive === 0).map(({ body }) => body), [{ model: pinned, keep_alive: 0 }]);
  assert.deepEqual(logs, [`Buddy unloaded ${pinned} from Ollama to free graphics memory.`]);

  loaded = [{ name: pinned, model: pinned }];
  assert.equal(await pinnedRelease({ model: pinned, baseUrl: ollama }), undefined, 'already loaded when Buddy started');
  mockServers(t, {});
  assert.equal(await pinnedRelease({ model: pinned, baseUrl: ollama }), undefined, 'Buddy could not tell, so it leaves the model alone');
});

// Choosing from live resources (docs/resource-awareness.md, "How a model is chosen"). Among models that need loading,
// the game's tested models come first, then the larger (stronger) ones that fit.
test('among models to load that fit, the larger ones come first after the tested ones', async t => {
  const logs = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [
      { ...model, name: 'llama3.2:3b', size: 2000000000 }, { ...model, name: 'qwen3:14b', size: 9000000000 }, model,
    ] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"A"}' }),
  });
  await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, report: line => logs.push(line), confirmDownload: async () => false });
  assert.deepEqual(logs.filter(line => line.startsWith('Testing ')), [
    'Testing Ollama qwen3:14b on a sample turn.',
    `Testing Ollama ${defaultModel} on a sample turn.`,
    'Testing Ollama llama3.2:3b on a sample turn.',
  ]);
});

// Processor load: a busy processor rules out a large local model, so a smaller one (or an assistant) is used.
test('with the processor busy at start-up a large model is passed over for a smaller one', async t => {
  const logs = [];
  const generated = [];
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [{ ...model, name: 'qwen3:14b', size: 9000000000 }, model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: body => {
      generated.push(body.model);
      return { response: '{"choice":"B"}' };
    },
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...bigModel, type: 'llm' }] }),
    [lmStudio + '/v1/chat/completions']: () => assert.fail('the loaded large model is not asked while the processor is busy'),
  });
  const player = await selectLocalPlayer({
    hardware: { ...freeCard(20), processor: { busy: 0.95 } }, resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail,
  });
  assert.equal(player.label, `Ollama ${defaultModel}`);
  assert.deepEqual(generated, [defaultModel]);
  assert.equal(asked(requests).filter(({ url }) => url.startsWith(lmStudio)).length, 0);
  assert.equal(logs.filter(line => line === 'The processor is at 95% over the last second, so Buddy won\'t use a local model over 6 GB, which would slow the game down.').length, 1, logs.join('\n'));
});

test('a large model that keeps the processor busy while it thinks is dropped, and a small one is kept', async t => {
  const logs = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [{ ...model, name: 'qwen3:14b', size: 9000000000 }, model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
  });
  const player = await selectLocalPlayer({
    hardware: freeCard(20), resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail,
    watchTable: () => ({ stop: async () => ({ slow: false, answers: 3, busy: true }) }),
  });
  assert.equal(player.label, `Ollama ${defaultModel}`);
  assert.ok(logs.includes('Buddy won\'t use Ollama qwen3:14b: the processor stayed above 85% while it was thinking, so it is too heavy for this PC right now.'), logs.join('\n'));
});

// Replacing another app's model (docs/resource-awareness.md, "Making room"). Buddy only offers: the unload happens
// when the launcher runs the offer, which it does only with the player's permission. All fakes.
const codexModel = { ...bigModel, loaded_instances: [{ id: 'codex-27b', config: { context_length: 32768 } }] };
function replaceServers(t, { chat = okChat } = {}) {
  const state = { freed: false };
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [lmStudio + '/api/v1/models']: () => ({ models: [codexModel, lmModel] }),
    [lmStudio + '/api/v1/models/unload']: body => {
      if (body.instance_id === 'codex-27b') state.freed = true;
      return { instance_id: body.instance_id };
    },
    [lmStudio + '/api/v1/models/load']: body => ({ status: 'loaded', instance_id: body.model === lmModel.key ? 'buddy-4b' : 'codex-27b-again' }),
    [lmStudio + '/v1/chat/completions']: chat,
  });
  const select = logs => selectLocalPlayer({
    hardware: busyCard, resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail, pull: assert.fail,
    measure: async () => (state.freed ? freeCard(13) : busyCard), sleep: async () => {},
  });
  const calls = () => requests.filter(({ url }) => /\/(load|unload|chat\/completions)$/.test(url))
    .map(({ url, body }) => url.replace(/^http:\/\/127\.0\.0\.1:\d+/, '') + ' ' + (body.instance_id ?? body.model ?? ''));
  return { requests, select, calls, state };
}

test('another app\'s model that takes the room is offered for replacement, and nothing is unloaded until Buddy runs the offer', async t => {
  const logs = [];
  const { select, calls } = replaceServers(t);
  const selected = await select(logs);
  assert.equal(selected.refused, true);
  assert.equal(selected.choose, undefined, 'not a player yet');
  assert.deepEqual(calls(), [], 'nothing was unloaded, loaded or asked');
  assert.deepEqual([selected.replace.provider, selected.replace.name, selected.replace.label], ['LM Studio', 'qwen3.5-27b', 'LM Studio qwen3-4b-instruct-2507']);

  const player = await selected.replace.run({ report: line => logs.push(line) });
  assert.equal(player.label, 'LM Studio qwen3-4b-instruct-2507');
  assert.deepEqual(calls(), ['/api/v1/models/unload codex-27b', '/api/v1/models/load qwen3-4b-instruct-2507', '/v1/chat/completions buddy-4b']);
  assert.ok(logs.includes('Buddy unloaded qwen3.5-27b from LM Studio to make room for LM Studio qwen3-4b-instruct-2507.'), logs.join('\n'));
});

test('when Buddy stops it reloads the model it unloaded, with the provider\'s own call, once', async t => {
  const logs = [];
  const { requests, select } = replaceServers(t);
  const player = await (await select([])).replace.run({ report: () => {} });
  await player.release(line => logs.push(line));
  await player.restore({ report: line => logs.push(line), permitted: true });
  await player.restore({ report: line => logs.push(line), permitted: true });
  const reloads = requests.filter(({ url, body }) => url.endsWith('/models/load') && body.model === 'qwen3.5-27b').map(({ body }) => body);
  assert.deepEqual(reloads, [{ model: 'qwen3.5-27b', context_length: 32768 }], 'reloaded once, with the context it had');
  assert.deepEqual(logs, [
    'Buddy unloaded qwen3-4b-instruct-2507 from LM Studio to free graphics memory.',
    'Buddy reloaded qwen3.5-27b in LM Studio, as it was before Buddy started.',
  ]);
});

test('without the saved setting Buddy asks before it reloads, and leaves the model unloaded without a yes', async t => {
  for (const [answer, reloaded] of [[undefined, false], ['', false], ['y', true]]) {
    const logs = [];
    const questions = [];
    const { requests, select } = replaceServers(t);
    const player = await (await select([])).replace.run({ report: () => {} });
    const ask = answer === undefined ? undefined : async question => { questions.push(question); return answer; };
    await player.restore({ report: line => logs.push(line), permitted: false, ask });
    assert.equal(requests.some(({ url, body }) => url.endsWith('/models/load') && body.model === 'qwen3.5-27b'), reloaded, String(answer));
    if (ask) assert.deepEqual(questions, ['Buddy unloaded qwen3.5-27b from LM Studio when it started. Reload it now? [y/N] ']);
    assert.deepEqual(logs, [reloaded
      ? 'Buddy reloaded qwen3.5-27b in LM Studio, as it was before Buddy started.'
      : 'Buddy left qwen3.5-27b unloaded. Load it again in LM Studio if another app needs it.']);
  }
});

test('if the replacement fails its sample turn, Buddy unloads its own model and reloads the other app\'s straight away', async t => {
  const logs = [];
  const { select, calls } = replaceServers(t, { chat: () => chatReply('A') });
  const selected = await select(logs);
  assert.equal(await selected.replace.run({ report: line => logs.push(line) }), undefined);
  assert.deepEqual(calls().filter(call => /load/.test(call)), [
    '/api/v1/models/unload codex-27b', '/api/v1/models/load qwen3-4b-instruct-2507', '/api/v1/models/unload buddy-4b', '/api/v1/models/load qwen3.5-27b',
  ]);
  assert.ok(logs.includes('Buddy reloaded qwen3.5-27b in LM Studio, because LM Studio qwen3-4b-instruct-2507 could not be used.'), logs.join('\n'));
});

test('an Ollama model another app loaded is replaced and reloaded through Ollama\'s own calls', async t => {
  const logs = [];
  const gemma = { name: 'gemma3:27b', model: 'gemma3:27b', size: 17000000000, details: { family: 'gemma3' } };
  let freed = false;
  const generated = [];
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [gemma, model] }),
    [ollama + '/api/ps']: () => ({ models: freed ? [] : [gemma] }),
    [ollama + '/api/generate']: body => {
      generated.push(body);
      if (body.keep_alive === 0) freed = true;
      return { response: '{"choice":"B"}' };
    },
  });
  const selected = await selectLocalPlayer({
    hardware: freeCard(2), resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail,
    measure: async () => (freed ? freeCard(18) : freeCard(2)), sleep: async () => {},
  });
  assert.deepEqual([selected.replace.provider, selected.replace.name, selected.replace.label], ['Ollama', 'gemma3:27b', `Ollama ${defaultModel}`]);
  const player = await selected.replace.run({ report: line => logs.push(line) });
  assert.equal(player.label, `Ollama ${defaultModel}`);
  assert.deepEqual(generated[0], { model: 'gemma3:27b', keep_alive: 0 });
  await player.restore({ report: line => logs.push(line), permitted: true });
  assert.deepEqual(generated.at(-1), { model: 'gemma3:27b' }, 'an empty request loads it again');
  assert.ok(logs.includes(`Buddy unloaded gemma3:27b from Ollama to make room for Ollama ${defaultModel}.`), logs.join('\n'));
  assert.ok(logs.includes('Buddy reloaded gemma3:27b in Ollama, as it was before Buddy started.'), logs.join('\n'));
});

test('no replacement is offered when unloading would not make room, or the model is in Unsloth Studio', async t => {
  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [{ ...model, name: 'qwen3:14b', size: 9000000000 }] }),
    [ollama + '/api/ps']: () => ({ models: [{ name: 'llama3.2:1b', size: 1000000000 }] }),
  });
  const small = await selectLocalPlayer({ hardware: freeCard(1), resources: defaultResources, confirmDownload: assert.fail });
  assert.equal(small?.replace, undefined, 'a 1 GB model makes too little room for a 9 GB one');

  mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [unsloth + '/api/inference/loaded-models']: () => ({ data: [{ id: 'unsloth/big-GGUF' }] }),
    [unsloth + '/v1/chat/completions']: () => chatReply('A'),
  });
  const unslothOnly = await selectLocalPlayer({ hardware: freeCard(1), resources: defaultResources, confirmDownload: assert.fail });
  assert.equal(unslothOnly?.replace, undefined);
});

// Freeing a model (The User's addendum, 2026-11-12): unload it with the provider's own call, read graphics memory
// again and say in one line how much was freed. All fakes.
test('a model Buddy dropped at start-up is unloaded, then graphics memory is read again and the line says how much was freed', async t => {
  const logs = [];
  const readings = [freeCard(10), freeCard(7), freeCard(7.2), freeCard(9)];
  const options = [];
  mockServers(t, {
    [lmStudio + '/api/v1/models']: () => ({ models: [lmModel] }),
    [lmStudio + '/api/v1/models/load']: () => ({ status: 'loaded', instance_id: 'buddy-instance-3' }),
    [lmStudio + '/v1/chat/completions']: () => chatReply('A'),
    [lmStudio + '/api/v1/models/unload']: body => ({ instance_id: body.instance_id }),
  });
  await selectLocalPlayer({
    hardware: freeCard(10), resources: defaultResources, report: line => logs.push(line), confirmDownload: assert.fail, sleep: async () => {},
    measure: async given => { options.push(given); return readings.shift() ?? freeCard(9); },
  });
  assert.ok(logs.includes('Buddy unloaded qwen3-4b-instruct-2507 from LM Studio. The graphics card has 9 GB free now, 2 GB more than before.'), logs.join('\n'));
  assert.ok(options.slice(1).every(given => given?.processorMs === 0), 'the readings around an unload take no processor sample');
});

test('a model that was already loaded and that Buddy tried is offered to free, and only free() unloads it', async t => {
  const logs = [];
  const requests = mockServers(t, {
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'player-instance', config: { context_length: 4096 } }] }] }),
    [lmStudio + '/v1/chat/completions']: () => chatReply('A'),
    [lmStudio + '/api/v1/models/unload']: body => ({ instance_id: body.instance_id }),
    [lmStudio + '/api/v1/models/load']: () => ({ status: 'loaded', instance_id: 'player-instance-again' }),
  });
  let free = 10;
  const result = await selectLocalPlayer({
    hardware: freeCard(10), resources: defaultResources, confirmDownload: assert.fail, sleep: async () => {},
    measure: async () => freeCard(free),
  });
  assert.equal(result.choose, undefined);
  assert.deepEqual(result.used.map(({ provider, name }) => [provider, name]), [['LM Studio', 'qwen3-4b-instruct-2507']]);
  assert.equal(requests.filter(({ url }) => url.endsWith('/unload')).length, 0, 'selection never unloads a model it did not load');

  const freeing = result.used[0].free({ report: line => logs.push(line), measure: async () => freeCard(free), sleep: async () => { free = 12; } });
  const restore = await freeing;
  assert.deepEqual(requests.filter(({ url }) => url.endsWith('/unload')).map(({ body }) => body), [{ instance_id: 'player-instance' }]);
  assert.deepEqual(logs, ['Buddy unloaded qwen3-4b-instruct-2507 from LM Studio. The graphics card has 12 GB free now, 2 GB more than before.']);
  await restore({ report: line => logs.push(line), permitted: true });
  assert.deepEqual(requests.find(({ url, body }) => url.endsWith('/models/load') && body.model === lmModel.key).body, { model: lmModel.key, context_length: 4096 });
});

test('a loaded model Buddy plays with can be freed later, and a failed unload says so and returns nothing to restore', async t => {
  const logs = [];
  mockServers(t, {
    [lmStudio + '/api/v1/models']: () => ({ models: [{ ...lmModel, loaded_instances: [{ id: 'player-instance' }] }] }),
    [lmStudio + '/v1/chat/completions']: okChat,
    [lmStudio + '/api/v1/models/unload']: () => new Response('busy', { status: 500 }),
  });
  const player = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, confirmDownload: assert.fail });
  assert.equal(player.release, undefined);
  assert.deepEqual([player.borrowed.provider, player.borrowed.name], ['LM Studio', 'qwen3-4b-instruct-2507']);
  assert.equal(await player.borrowed.free({ report: line => logs.push(line) }), undefined);
  assert.deepEqual(logs, ['Buddy could not unload qwen3-4b-instruct-2507 from LM Studio (HTTP 500). Unload it there yourself if you don\'t need it.']);

  mockServers(t, {
    [lmStudio + '/api/v1/models']: () => ({ models: [lmModel] }),
    [lmStudio + '/api/v1/models/load']: () => ({ status: 'loaded', instance_id: 'buddy-4b' }),
    [lmStudio + '/v1/chat/completions']: okChat,
  });
  const own = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, confirmDownload: assert.fail });
  assert.equal(own.borrowed, undefined, 'a model Buddy loaded is released, not borrowed');
});

test('no code path asks Unsloth Studio for /v1/models; Buddy reads its loaded models from the light endpoint', async t => {
  const unslothCalls = [];
  const loaded = (_body, options) => {
    unslothCalls.push(options.headers.authorization);
    return { data: [{ id: 'unsloth/loaded-GGUF' }] };
  };
  const requests = mockServers(t, {
    [ollama + '/api/tags']: () => ({ models: [model] }),
    [ollama + '/api/ps']: () => ({ models: [] }),
    [ollama + '/api/generate']: () => ({ response: '{"choice":"B"}' }),
    [unsloth + '/api/inference/loaded-models']: loaded,
    [unsloth + '/v1/chat/completions']: () => chatReply('A'),
  });
  await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, confirmDownload: assert.fail });
  assert.deepEqual(await listLoadedModels(), [{ provider: 'Unsloth Studio', name: 'unsloth/loaded-GGUF' }]);
  await checkPinnedModel({ model: defaultModel, baseUrl: ollama, hardware: freeCard(20), resources: defaultResources });
  assert.deepEqual(requests.filter(({ url }) => url.startsWith(unsloth) && !url.endsWith('/v1/chat/completions')).map(({ url }) => url.slice(unsloth.length)),
    ['/api/inference/loaded-models', '/api/inference/loaded-models'], 'discovery and the in-play listing, nothing else');
  assert.deepEqual(unslothCalls, ['Bearer lm-studio', 'Bearer lm-studio'], 'without a key, the dummy bearer keyless inference accepts');
});

test('a local model Buddy found can talk in the table chat, and chatting asks Unsloth Studio nothing but the chat itself', async t => {
  const requests = mockServers(t, {
    [unsloth + '/api/inference/loaded-models']: () => ({ data: [{ id: 'unsloth/loaded-GGUF' }] }),
    [unsloth + '/v1/chat/completions']: body => (body.messages[0].content.includes('{"say"')
      ? { choices: [{ message: { content: JSON.stringify({ say: 'Good luck!' }) } }] }
      : chatReply('B')),
  });
  const player = await selectLocalPlayer({ hardware: freeCard(20), resources: defaultResources, confirmDownload: assert.fail });
  assert.equal(player.label, 'Unsloth Studio unsloth/loaded-GGUF');
  assert.equal(typeof player.talk, 'function');
  assert.equal(await player.talk('Someone at the table said hello.'), 'Good luck!');
  assert.deepEqual(requests.map(({ url }) => url).filter(url => url.startsWith(unsloth)).map(url => url.slice(unsloth.length)),
    ['/api/inference/loaded-models', '/v1/chat/completions', '/v1/chat/completions']);
});
