import { spawn } from 'node:child_process';
import { chooseChatModel, chooseOllama, pickChat, pickOllama, signalRunSampleTurns } from './player.js';
import {
  GB, defaultResources, gbText, hardwareLine, noFitLine, noRoomAdvice, pinnedLines, planBudget, skipLine, slowCallMs,
  systemShortText,
} from './resources.js';
import { explainChat, explainOllama } from './tutor.js';

// A prepared player chooses Signal Run moves, explains tutorial steps and answers any game's
// lettered question (pick) with the same model.
const prepared = (choose, explain, pick) => Object.assign(choose, { explain, pick });

const ollama = 'http://127.0.0.1:11434';
const lmStudio = 'http://127.0.0.1:1234';
const unsloth = 'http://127.0.0.1:8888';
const contextLength = 2048;
// The cautious fixed rule, only for a PC where graphics memory can't be measured (docs/resource-awareness.md).
// GB is 2^30 bytes, as in every message, so "over 6 GB" means what Buddy says.
const maxModelBytes = 6 * GB;
const probeTimeout = 60_000;
const unloadTimeout = 15_000;
const withTimeout = timeoutMs => (timeoutMs ? { timeoutMs } : {});

export const defaultModel = 'qwen3:4b-instruct-2507-q4_K_M';
const downloads = [
  { model: defaultModel, size: '2.5 GB', bytes: 2_500_000_000 },
  { model: 'qwen2.5:1.5b', size: '986 MB', bytes: 986_000_000 },
];

function problem(error) {
  if (error.name === 'TimeoutError') return 'timed out';
  if (error.status) return 'HTTP ' + error.status;
  if (error instanceof TypeError) return 'could not connect';
  return error.message;
}

async function request(url, { body, key, timeout = 2500, json = true } = {}) {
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
  return json ? response.json() : null;
}

// Buddy unloads a model it loaded itself, and only such a model, with the provider's own call: when start-up
// drops it, and when Buddy stops. A failed unload is one plain line and never stops Buddy.
async function unloadOllama(model, baseUrl = ollama) {
  const data = await request(baseUrl + '/api/ps');
  const loaded = Array.isArray(data.models) ? data.models : [];
  // Nothing to do once Ollama's own keep-alive has unloaded it.
  if (!loaded.some(entry => entry?.name === model || entry?.model === model)) return false;
  await request(baseUrl + '/api/generate', { body: { model, keep_alive: 0 }, timeout: unloadTimeout });
  return true;
}

async function unloadLmStudio(instanceId, key) {
  await request(lmStudio + '/api/v1/models/unload', { body: { instance_id: instanceId }, key, timeout: unloadTimeout, json: false });
  return true;
}

// One release per model Buddy loaded. It runs at most once and reports what happened in one line.
function releaser(name, provider, unload) {
  let done = false;
  return async (report = () => {}) => {
    if (done) return;
    done = true;
    try {
      if (await unload()) report(`Buddy unloaded ${name} from ${provider} to free graphics memory.`);
    } catch (error) {
      report(`Buddy could not unload ${name} from ${provider} (${problem(error)}). Unload it there yourself if you don't need it.`);
    }
  };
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

const knownSize = size => Number.isFinite(size) && size > 0;
const smallEnough = size => knownSize(size) && size <= maxModelBytes;

// Preference among the models that fit: one the player already has loaded (the Ollama default first, then
// LM Studio, then Unsloth Studio), then the models this game has been tested with (best first, from its resources
// block, which a later benchmark will fill), then the Ollama default, then LM Studio's copy of it, then the rest,
// smaller first.
function rank(candidate, testedModels = []) {
  if (!candidate.needsLoad) return candidate.loadedRank;
  const tested = testedModels.indexOf(candidate.name);
  if (tested >= 0) return 1 + tested / 1000;
  if (candidate.name === defaultModel) return 2;
  return candidate.defaultCopy ? 2.5 : 3;
}

function ollamaCandidate(model, size, loaded = false) {
  return {
    label: 'Ollama ' + model,
    name: model,
    needsLoad: !loaded,
    loadedRank: model === defaultModel ? 0 : 0.4,
    size,
    // Ollama loads a model on its first request, so Buddy loaded it only if it wasn't loaded already.
    release: loaded ? undefined : releaser(model, 'Ollama', () => unloadOllama(model)),
    prepare: async () => prepared(
      (snapshot, timeoutMs) => chooseOllama(snapshot, { model, contextLength, ...withTimeout(timeoutMs) }),
      step => explainOllama(step, { model, contextLength }),
      (question, timeoutMs) => pickOllama(question, { model, contextLength, ...withTimeout(timeoutMs) }),
    ),
  };
}

function lmCandidate(model, key) {
  const instance = model.loaded_instances?.find(item => item?.id)?.id;
  let loadedId;
  return {
    label: 'LM Studio ' + model.key,
    name: model.key,
    needsLoad: !instance,
    loadedRank: 0.5,
    defaultCopy: /(?:^|\/)qwen3-4b-instruct-2507$/i.test(model.key),
    size: Number(model.size_bytes) || 0,
    // Only the instance Buddy's own load returned is ever unloaded.
    release: instance ? undefined : releaser(model.key, 'LM Studio', () => (loadedId ? unloadLmStudio(loadedId, key) : false)),
    prepare: async () => {
      let id = instance;
      if (!id) {
        const loaded = await request(lmStudio + '/api/v1/models/load', {
          body: { model: model.key, context_length: contextLength }, key, timeout: probeTimeout,
        });
        if (loaded.status !== 'loaded' || !loaded.instance_id) throw Error('model did not load');
        id = loaded.instance_id;
        loadedId = id;
      }
      return prepared(
        (snapshot, timeoutMs) => chooseChatModel(snapshot, { model: id, baseUrl: lmStudio, key, structured: true, ...withTimeout(timeoutMs) }),
        step => explainChat(step, { model: id, baseUrl: lmStudio, key, structured: true }),
        (question, timeoutMs) => pickChat(question, { model: id, baseUrl: lmStudio, key, structured: true, ...withTimeout(timeoutMs) }),
      );
    },
  };
}

function unslothCandidate(model, key) {
  return {
    label: 'Unsloth Studio ' + model.id,
    name: model.id,
    needsLoad: false,
    loadedRank: 0.6,
    size: 0,
    prepare: async () => prepared(
      (snapshot, timeoutMs) => chooseChatModel(snapshot, { model: model.id, baseUrl: unsloth, key, ...withTimeout(timeoutMs) }),
      step => explainChat(step, { model: model.id, baseUrl: unsloth, key }),
      (question, timeoutMs) => pickChat(question, { model: model.id, baseUrl: unsloth, key, ...withTimeout(timeoutMs) }),
    ),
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

// Chooses a local model that fits on this PC and passes the game's sample turns (docs/resource-awareness.md).
// - hardware: the start-up measurement from measureHardware. null skips the hardware check, so the cautious
//   fixed rule applies, as for a PC whose graphics memory can't be measured.
// - measure: takes a fresh measurement before each model load (decision 9).
// - resources: the loaded game's resources block (its reserve, and later the models it has been tested with).
// - watchTable: starts timing the table's answers while a model takes its sample turns (decision 8), and returns
//   { stop() } that resolves to { slow }.
// - sampleTurns: the game's sample turns, each a lettered question with its best answer.
export async function selectLocalPlayer({
  report = () => {}, progress = () => () => {}, confirmDownload, pull = pullOllama,
  lmStudioKey, unslothKey, hardware = null, resources = defaultResources, measure, watchTable,
  sampleTurns = signalRunSampleTurns,
} = {}) {
  const [ollamaModels, ollamaLoaded, lmModels, unslothModels] = await Promise.all([
    inventory('Ollama', ollama + '/api/tags', 'models', undefined, report),
    listed(ollama + '/api/ps', 'models'),
    inventory('LM Studio', lmStudio + '/api/v1/models', 'models', lmStudioKey, report),
    inventory('Unsloth Studio', unsloth + '/v1/models', 'data', unslothKey, report),
  ]);

  // There is no fixed size limit when graphics memory can be measured: a model of any size is a candidate if it
  // fits with the reserve to spare. The 6 GB limit only applies when memory can't be measured.
  const start = planBudget(hardware, resources);
  const sizeAllowed = (size, loaded) => (start.measured ? loaded || knownSize(size) : smallEnough(size));

  const candidates = [];
  for (const model of ollamaModels ?? []) {
    if (!textModel(model.name) || model.remote_host || model.remote_model ||
        !/^(?:qwen|llama|gemma|mistral|phi|granite|smollm)/i.test(model.details?.family ?? '')) continue;
    const loaded = ollamaLoaded.some(entry => entry?.name === model.name || entry?.model === model.name);
    if (!sizeAllowed(model.size, false)) continue;
    candidates.push(ollamaCandidate(model.name, model.size, loaded));
  }
  for (const model of lmModels ?? []) {
    if (model.type !== 'llm' || !['gguf', 'mlx'].includes(model.format) || !textModel(model.key)) continue;
    // Without a measurement, never a large model, even one already loaded: asking a loaded 27B model one sample
    // turn froze Tabletop Simulator (seen live).
    if (!sizeAllowed(model.size_bytes, model.loaded_instances?.some(item => item?.id))) continue;
    candidates.push(lmCandidate(model, lmStudioKey));
  }
  for (const model of unslothModels ?? []) {
    if (model.loaded === true && textModel(model.id)) candidates.push(unslothCandidate(model, unslothKey));
  }

  async function tryModel(candidate) {
    report('Testing ' + candidate.label + ' on a sample turn.');
    const stop = progress();
    const watch = watchTable?.();
    let failure;
    let player;
    try {
      const ready = await candidate.prepare();
      for (const sample of sampleTurns) {
        if (await ready.pick(sample.question, probeTimeout) !== sample.answer) throw Error('missed the best answer');
      }
      player = {
        label: candidate.label, choose: snapshot => ready(snapshot), explain: ready.explain, pick: question => ready.pick(question),
        ...(candidate.release && { release: candidate.release }),
      };
    } catch (error) {
      failure = problem(error);
    } finally {
      stop();
    }
    // A model that slows the table while it thinks is too heavy for this PC right now, whatever the figures say.
    if ((await watch?.stop())?.slow) {
      report(`Buddy won't use ${candidate.label}: the table took more than ${slowCallMs / 1000} seconds to answer twice in a row ` +
        'while it was thinking, so it is too heavy for this PC right now.');
    } else if (player) {
      return player;
    } else {
      report(candidate.label + ' failed the startup check (' + failure + ').');
    }
    // A dropped model Buddy loaded is unloaded before the next is tried, so two are never in memory together.
    await candidate.release?.(report);
    return undefined;
  }

  // What is free on this PC. Buddy names the card, what is free and what is loaded. If the card is already below
  // the game's reserve, Buddy uses no local model at all, not even a loaded one.
  const inMemory = loadedModels(ollamaLoaded, lmModels ?? [], unslothModels ?? []);
  if (hardware) {
    report(hardwareLine(hardware, resources, inMemory));
    if (!start.measured && start.systemShort) report(systemShortText(hardware.system));
  }
  if (!start.roomForGame) {
    report(noRoomAdvice(inMemory));
    return refused;
  }

  // Before each load Buddy measures again (decision 9) and loads only if free memory covers the model's need and
  // the reserve. Without a measurement the cautious rule applies: nothing over 6 GB, nothing beside another model.
  let besideLoaded = false;
  let skipped = false;
  async function mayLoad(label, size) {
    const plan = measure ? planBudget(await measure().catch(() => null), resources) : start;
    if (!plan.measured) {
      if (inMemory.length) besideLoaded = true;
      if (!inMemory.length && smallEnough(size) && !plan.systemShort) return true;
    } else if (plan.fits(size)) {
      return true;
    } else if (plan.roomForGame && !plan.systemShort) {
      report(skipLine(label, size, plan));
    }
    skipped = true;
    return false;
  }

  candidates.sort((a, b) => rank(a, resources?.testedModels) - rank(b, resources?.testedModels) || a.size - b.size);
  let tried = 0;
  for (const candidate of candidates) {
    if (tried >= 3) break;
    if (candidate.needsLoad && !await mayLoad(candidate.label, candidate.size)) continue;
    tried++;
    const player = await tryModel(candidate);
    if (player) return player;
  }
  let offer = ollamaModels && downloads.find(({ model }) => !ollamaModels.some(entry => entry.name === model));
  if (offer && !besideLoaded && !await mayLoad('Ollama ' + offer.model, offer.bytes)) offer = undefined;
  if (besideLoaded) {
    const named = inMemory.reduce((largest, entry) => (entry.size > largest.size ? entry : largest));
    report(`${named.provider} has ${named.name} loaded (about ${gbText(named.size)}). Buddy won't load another model beside it, because that can freeze Tabletop Simulator.`);
    report('Unload that model, load a small one such as qwen3-4b-instruct-2507 yourself, or start with --baseline.');
    return refused;
  }
  if (!offer) {
    if (skipped && !tried) {
      if (!start.systemShort) report(noFitLine);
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
    return tryModel(ollamaCandidate(offer.model, offer.bytes));
  }
  report('To install a suggested local model manually, run ollama pull ' + offer.model);
}

// A model pinned with TTS_BUDDY_MODEL is unloaded when Buddy stops only if it wasn't loaded when Buddy started,
// so Buddy's own request loaded it. If Buddy can't tell, it leaves the model alone.
export async function pinnedRelease({ model, baseUrl = ollama } = {}) {
  let loaded;
  try {
    const data = await request(baseUrl + '/api/ps');
    if (Array.isArray(data.models)) loaded = data.models;
  } catch {
    return undefined;
  }
  if (!loaded || loaded.some(entry => entry?.name === model || entry?.model === model)) return undefined;
  return releaser(model, 'Ollama', () => unloadOllama(model, baseUrl));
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
