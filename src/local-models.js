import { spawn } from 'node:child_process';
import { chooseChatModel, chooseOllama, pickChat, pickOllama } from './player.js';
import {
  defaultResources, gbText, hardwareLine, noFitLine, noRoomAdvice, pinnedLines, planBudget, skipLine, systemShortText,
} from './resources.js';
import { explainChat, explainOllama } from './tutor.js';

// A prepared player chooses Signal Run moves, explains tutorial steps and answers any game's
// lettered question (pick) with the same model.
const prepared = (choose, explain, pick) => Object.assign(choose, { explain, pick });

const ollama = 'http://127.0.0.1:11434';
const lmStudio = 'http://127.0.0.1:1234';
const unsloth = 'http://127.0.0.1:8888';
const contextLength = 2048;
const maxModelBytes = 6_000_000_000;
const probeTimeout = 60_000;

export const defaultModel = 'qwen3:4b-instruct-2507-q4_K_M';
const downloads = [
  { model: defaultModel, size: '2.5 GB', bytes: 2_500_000_000 },
  { model: 'qwen2.5:1.5b', size: '986 MB', bytes: 986_000_000 },
];

const probe = {
  scores: { buddy: 5, human: 6 },
  hand: [{ slot: 1, card: 'Jam' }, { slot: 2, card: 'Boost' }],
  legalActions: ['1:1', '1:2'],
  previews: [
    { actionId: '1:1', buddy: 5, human: 5 },
    { actionId: '1:2', buddy: 7, human: 6 },
  ],
};

function problem(error) {
  if (error.name === 'TimeoutError') return 'timed out';
  if (error.status) return 'HTTP ' + error.status;
  if (error instanceof TypeError) return 'could not connect';
  return error.message;
}

async function request(url, { body, key, timeout = 2500 } = {}) {
  const response = await fetch(url, {
    method: body ? 'POST' : 'GET',
    headers: {
      ...(body && { 'content-type': 'application/json' }),
      ...(key && { authorization: 'Bearer ' + key }),
    },
    body: body && JSON.stringify(body),
    signal: AbortSignal.timeout(timeout),
    redirect: 'error',
  });
  if (!response.ok) throw Object.assign(Error('Local provider unavailable'), { status: response.status });
  return response.json();
}

async function inventory(provider, url, field, key, report) {
  try {
    const data = await request(url, { key });
    if (!Array.isArray(data[field])) throw Error('unexpected model list');
    return data[field];
  } catch (error) {
    report(provider + ' model list unavailable (' + problem(error) + ').');
    return undefined;
  }
}

function textModel(name) {
  return typeof name === 'string' && name.length > 0 && !/[\u0000-\u001f\u007f]/.test(name) &&
    !/(embed|rerank|whisper|speech|tts|guard|coder|:cloud\b|-cloud\b|^https?:)/i.test(name);
}

function smallEnough(size) {
  return Number.isFinite(size) && size > 0 && size <= maxModelBytes;
}

// Loading a second model while another is in memory can starve the game of graphics memory (seen live: loading
// Ollama's copy beside a large model already in LM Studio froze Tabletop Simulator). So a suitable model that is
// already loaded comes first: the Ollama default if it is loaded, then a loaded LM Studio model, and only then the
// Ollama default that would have to be loaded.
function ollamaCandidate(model, size, loaded = false) {
  return {
    label: 'Ollama ' + model,
    name: model,
    needsLoad: !loaded,
    priority: model !== defaultModel ? 3 : loaded ? 0 : 1.5,
    size,
    prepare: async () => prepared(
      (snapshot, timeoutMs) => chooseOllama(snapshot, { model, timeoutMs, contextLength }),
      step => explainOllama(step, { model, contextLength }),
      question => pickOllama(question, { model, contextLength }),
    ),
  };
}

function lmCandidate(model, key) {
  const instance = model.loaded_instances?.find(item => item?.id)?.id;
  return {
    label: 'LM Studio ' + model.key,
    name: model.key,
    needsLoad: !instance,
    priority: instance ? 1 : /(?:^|\/)qwen3-4b-instruct-2507$/i.test(model.key) ? 2 : 3,
    size: model.size_bytes,
    prepare: async () => {
      let id = instance;
      if (!id) {
        const loaded = await request(lmStudio + '/api/v1/models/load', {
          body: { model: model.key, context_length: contextLength }, key, timeout: probeTimeout,
        });
        if (loaded.status !== 'loaded' || !loaded.instance_id) throw Error('model did not load');
        id = loaded.instance_id;
      }
      return prepared(
        (snapshot, timeoutMs) => chooseChatModel(snapshot, { model: id, baseUrl: lmStudio, key, timeoutMs, structured: true }),
        step => explainChat(step, { model: id, baseUrl: lmStudio, key, structured: true }),
        question => pickChat(question, { model: id, baseUrl: lmStudio, key, structured: true }),
      );
    },
  };
}

function pullOllama(model) {
  return new Promise((resolve, reject) => {
    const command = process.platform === 'win32' ? 'ollama.exe' : 'ollama';
    const child = spawn(command, ['pull', model], {
      stdio: 'inherit',
      env: { ...process.env, OLLAMA_HOST: ollama },
    });
    child.once('error', () => reject(Error('could not start the Ollama command')));
    child.once('close', code => {
      if (code === 0) resolve();
      else reject(Error('Ollama did not complete the download'));
    });
  });
}

// Models already in memory in any provider, with names safe to print.
const plainName = value => String(value ?? '').replace(/[\u0000-\u001f\u007f]/g, '').slice(0, 100);
function loadedModels(ollamaLoaded = [], lmModels = [], unslothModels = []) {
  return [
    ...ollamaLoaded.map(entry => ({ provider: 'Ollama', name: plainName(entry?.name ?? entry?.model), size: Number(entry?.size) || 0 })),
    ...lmModels.filter(entry => entry?.loaded_instances?.some(item => item?.id))
      .map(entry => ({ provider: 'LM Studio', name: plainName(entry.key), size: Number(entry.size_bytes) || 0 })),
    ...unslothModels.filter(entry => entry?.loaded === true).map(entry => ({ provider: 'Unsloth Studio', name: plainName(entry.id), size: 0 })),
  ].filter(entry => entry.name);
}

const listed = (url, field, key) => request(url, { key }).then(data => Array.isArray(data[field]) ? data[field] : [], () => []);

// Returned when Buddy chose not to use a local model to keep the game running smoothly, rather than finding none.
const refused = Object.freeze({ refused: true });

// hardware is a measurement from measureHardware (null skips the hardware check, as in older callers), and
// resources is the loaded game's resources block.
export async function selectLocalPlayer({
  report = () => {}, progress = () => () => {}, confirmDownload, pull = pullOllama,
  lmStudioKey, unslothKey, hardware = null, resources = defaultResources,
} = {}) {
  const [ollamaModels, ollamaLoaded, lmModels, unslothModels] = await Promise.all([
    inventory('Ollama', ollama + '/api/tags', 'models', undefined, report),
    listed(ollama + '/api/ps', 'models'),
    inventory('LM Studio', lmStudio + '/api/v1/models', 'models', lmStudioKey, report),
    inventory('Unsloth Studio', unsloth + '/v1/models', 'data', unslothKey, report),
  ]);

  const candidates = [];
  for (const model of ollamaModels ?? []) {
    if (!textModel(model.name) || !smallEnough(model.size) || model.remote_host || model.remote_model ||
        !/^(?:qwen|llama|gemma|mistral|phi|granite|smollm)/i.test(model.details?.family ?? '')) continue;
    const loaded = ollamaLoaded.some(entry => entry?.name === model.name || entry?.model === model.name);
    candidates.push(ollamaCandidate(model.name, model.size, loaded));
  }
  for (const model of lmModels ?? []) {
    if (model.type !== 'llm' || !['gguf', 'mlx'].includes(model.format) ||
        !textModel(model.key)) continue;
    // Never a large model, even one already loaded: asking a loaded 27B model one sample turn froze Tabletop
    // Simulator (seen live).
    if (!smallEnough(model.size_bytes)) continue;
    candidates.push(lmCandidate(model, lmStudioKey));
  }
  for (const model of unslothModels ?? []) {
    if (model.loaded !== true || !textModel(model.id)) continue;
    candidates.push({
      label: 'Unsloth Studio ' + model.id,
      priority: 2,
      size: 0,
      prepare: async () => prepared(
        (snapshot, timeoutMs) => chooseChatModel(snapshot, { model: model.id, baseUrl: unsloth, key: unslothKey, timeoutMs }),
        step => explainChat(step, { model: model.id, baseUrl: unsloth, key: unslothKey }),
        question => pickChat(question, { model: model.id, baseUrl: unsloth, key: unslothKey }),
      ),
    });
  }

  async function tryModel(candidate) {
    report('Testing ' + candidate.label + ' on a sample turn.');
    const stop = progress();
    let failure;
    try {
      const choose = await candidate.prepare();
      if (await choose(probe, probeTimeout) !== '1:2') throw Error('missed the winning move');
      return { label: candidate.label, choose: snapshot => choose(snapshot), explain: choose.explain, pick: choose.pick };
    } catch (error) {
      failure = problem(error);
    } finally {
      stop();
    }
    report(candidate.label + ' failed the startup check (' + failure + ').');
  }

  // What is free on this PC (docs/resource-awareness.md). Buddy names the card, what is free and what is loaded.
  // If the card is already below the game's reserve, Buddy uses no local model at all, not even a loaded one.
  const inMemory = loadedModels(ollamaLoaded, lmModels ?? [], unslothModels ?? []);
  const plan = planBudget(hardware, resources);
  if (hardware) {
    report(hardwareLine(hardware, resources, inMemory));
    if (!plan.measured && plan.systemShort) report(systemShortText(hardware.system));
  }
  if (!plan.roomForGame) {
    report(noRoomAdvice(inMemory));
    return refused;
  }

  // Without a measurement Buddy keeps the cautious rule: a large model already in memory leaves no room for
  // another, because loading beside it can freeze Tabletop Simulator.
  const large = plan.measured ? undefined : inMemory.find(entry => entry.size > maxModelBytes);

  candidates.sort((a, b) => a.priority - b.priority || a.size - b.size);
  let tried = 0;
  let skipped = false;
  for (const candidate of candidates) {
    if (tried >= 3) break;
    if (candidate.needsLoad) {
      if (large) continue;
      // Buddy only loads a model if free memory covers its need and the reserve, and skips any that don't fit.
      if (!plan.fits(candidate.size)) {
        skipped = true;
        if (plan.measured && !plan.systemShort) report(skipLine(candidate.label, candidate.size, plan));
        continue;
      }
      const others = inMemory.filter(entry => entry.name !== candidate.name);
      if (!plan.measured && others.length) {
        report(`${others[0].provider} already has ${others[0].name} loaded. Loading ${candidate.label} as well can slow Tabletop Simulator down. If the game stutters, unload the other model.`);
      }
    }
    tried++;
    const player = await tryModel(candidate);
    if (player) return player;
  }
  if (large) {
    report(`${large.provider} has ${large.name} loaded (about ${gbText(large.size)}). Buddy won't load another model beside it, because that can freeze Tabletop Simulator.`);
    report('Unload that model, load a small one such as qwen3-4b-instruct-2507 yourself, or start with --baseline.');
    return refused;
  }

  let offer = ollamaModels && downloads.find(({ model }) => !ollamaModels.some(entry => entry.name === model));
  if (offer && !plan.fits(offer.bytes)) {
    offer = undefined;
    skipped = true;
  }
  if (!offer) {
    if (skipped && !tried) {
      if (!plan.systemShort) report(noFitLine);
      return refused;
    }
    return undefined;
  }
  if (await confirmDownload?.(offer) === true) {
    try {
      await pull(offer.model);
    } catch (error) {
      report('Download failed (' + problem(error) + ').');
      report('To retry manually, run ollama pull ' + offer.model);
      return undefined;
    }
    return tryModel(ollamaCandidate(offer.model, 0));
  }
  report('To install a suggested local model manually, run ollama pull ' + offer.model);
}

// A model pinned with TTS_BUDDY_MODEL is used as told, after the same findings and a clear warning if it doesn't
// fit (decision 7). It is looked up in the Ollama server Buddy will use.
export async function checkPinnedModel({ model, baseUrl = ollama, hardware, resources = defaultResources, report = () => {}, lmStudioKey } = {}) {
  if (!hardware) return;
  if (!hardware.graphics) {
    for (const line of pinnedLines(hardware, resources, [], model)) report(line);
    return;
  }
  const [tags, ps, lm] = await Promise.all([
    listed(baseUrl + '/api/tags', 'models'),
    listed(baseUrl + '/api/ps', 'models'),
    listed(lmStudio + '/api/v1/models', 'models', lmStudioKey),
  ]);
  const named = entry => entry?.name === model || entry?.model === model;
  const size = Number(tags.find(named)?.size);
  const lines = pinnedLines(hardware, resources, loadedModels(ps, lm), model, {
    isLoaded: ps.some(named), sizeBytes: Number.isFinite(size) && size > 0 ? size : undefined,
  });
  for (const line of lines) report(line);
}
