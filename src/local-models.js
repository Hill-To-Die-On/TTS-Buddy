import { spawn } from 'node:child_process';
import { setTimeout as delay } from 'node:timers/promises';
import { chooseChatModel, chooseOllama, pickChat, pickOllama, signalRunSampleTurns } from './player.js';
import {
  GB, defaultResources, gbText, hardwareLine, highProcessorLoad, largeModelBytes, modelNeed, noFitLine, noRoomAdvice, pinnedLines,
  planBudget, processorLine, skipLine, slowCallMs, systemShortText,
} from './resources.js';
import { talkChat, talkOllama } from './table-chat.js';
import { explainChat, explainOllama } from './tutor.js';

// A prepared player chooses Signal Run moves, explains tutorial steps and answers any game's
// lettered question (pick) with the same model, and talks in the table chat (talk, one stateless request each).
const prepared = (choose, explain, pick, talk) => Object.assign(choose, { explain, pick, talk });

const ollama = 'http://127.0.0.1:11434';
const lmStudio = 'http://127.0.0.1:1234';
const unsloth = 'http://127.0.0.1:8888';
const contextLength = 2048;
// The cautious fixed rule, only for a PC where graphics memory can't be measured (docs/resource-awareness.md).
// GB is 2^30 bytes, as in every message, so "over 6 GB" means what Buddy says.
const maxModelBytes = largeModelBytes;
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

// A model another app loaded, unloaded only with the player's permission to make room (docs/resource-awareness.md,
// "Making room"), and reloaded the same way: with the provider's own calls.
async function unloadEntry(entry, lmStudioKey) {
  if (entry.provider === 'LM Studio') {
    for (const id of entry.instances) await unloadLmStudio(id, lmStudioKey);
    return true;
  }
  return unloadOllama(entry.key, entry.baseUrl);
}

async function reloadEntry(entry, lmStudioKey) {
  if (entry.provider === 'LM Studio') {
    const loaded = await request(lmStudio + '/api/v1/models/load', {
      body: { model: entry.key, ...(entry.contextLength && { context_length: entry.contextLength }) }, key: lmStudioKey, timeout: probeTimeout,
    });
    if (loaded?.status !== 'loaded') throw Error('model did not load');
    return;
  }
  // Ollama loads a model on a request with no prompt.
  await request((entry.baseUrl ?? ollama) + '/api/generate', { body: { model: entry.key }, timeout: probeTimeout });
}

// Puts back a model Buddy unloaded to make room, at most once. When Buddy stops it reloads it with the player's
// permission (the saved setting) or after a yes; now() reloads it at once, when the replacement could not be used.
function restorer(entry, lmStudioKey) {
  let done = false;
  const reload = async (say, why) => {
    try {
      await reloadEntry(entry, lmStudioKey);
      say(`Buddy reloaded ${entry.name} in ${entry.provider}, ${why}.`);
    } catch (error) {
      say(`Buddy could not reload ${entry.name} in ${entry.provider} (${problem(error)}). Load it again there yourself if another app needs it.`);
    }
  };
  const restore = async ({ report: say = () => {}, permitted = false, ask } = {}) => {
    if (done) return;
    done = true;
    let yes = permitted === true;
    if (!yes && ask) {
      const answer = await ask(`Buddy unloaded ${entry.name} from ${entry.provider} when it started. Reload it now? [y/N] `);
      yes = /^(y|yes)$/i.test(String(answer ?? '').trim());
    }
    if (yes) await reload(say, 'as it was before Buddy started');
    else say(`Buddy left ${entry.name} unloaded. Load it again in ${entry.provider} if another app needs it.`);
  };
  restore.now = async (say, why) => {
    if (done) return;
    done = true;
    await reload(say, why);
  };
  return restore;
}

// Freeing a model (docs/resource-awareness.md, "Moving to an assistant"): unload it with the provider's own call,
// read graphics memory again and say in one line how much was freed. The provider can take a moment to free the
// memory, so Buddy reads it up to three times a second apart until it has grown. Without a reading the line just
// says what was unloaded. A failed unload is one plain line and never stops Buddy. Returns whether it unloaded.
const freeBytes = async measure => {
  if (!measure) return undefined;
  try {
    const free = (await measure())?.graphics?.freeBytes;
    return Number.isFinite(free) ? free : undefined;
  } catch {
    return undefined;
  }
};

export async function freeModel({ name, provider, unload, measure, sleep = delay, report = () => {} }) {
  const before = await freeBytes(measure);
  try {
    if (await unload() === false) return false;
  } catch (error) {
    report(`Buddy could not unload ${name} from ${provider} (${problem(error)}). Unload it there yourself if you don't need it.`);
    return false;
  }
  let after = await freeBytes(measure);
  for (let reading = 1; reading < 3 && before !== undefined && after !== undefined && after - before < GB / 2; reading++) {
    await sleep(1000);
    after = await freeBytes(measure) ?? after;
  }
  report(before === undefined || after === undefined
    ? `Buddy unloaded ${name} from ${provider} to free graphics memory.`
    : `Buddy unloaded ${name} from ${provider}. The graphics card has ${gbText(after)} free now, ${gbText(Math.max(0, after - before))} more than before.`);
  return true;
}

// One release per model Buddy loaded. It runs at most once and reports what happened in one line. With a measure
// (when Buddy moves to an assistant or drops a model at start-up) the line says how much was freed.
function releaser(name, provider, unload) {
  let done = false;
  return async (report = () => {}, { measure, sleep } = {}) => {
    if (done) return;
    done = true;
    await freeModel({ name, provider, unload, measure, sleep, report });
  };
}

// A model that was already loaded when Buddy started and that Buddy used or tried. Buddy may free it when it
// moves to an assistant, but only with the player's permission (the saved setting or a yes): another app may be
// using it. free() unloads it as freeModel does and returns the restore that offers it back when Buddy stops.
function borrowed(entry, lmStudioKey) {
  return {
    provider: entry.provider,
    name: entry.name,
    free: async ({ report, measure, sleep } = {}) => (await freeModel({
      name: entry.name, provider: entry.provider, unload: () => unloadEntry(entry, lmStudioKey), measure, sleep, report,
    })) ? restorer(entry, lmStudioKey) : undefined,
  };
}

// The same for a model pinned with TTS_BUDDY_MODEL that was loaded before Buddy started.
export function borrowOllama({ model, baseUrl = ollama }) {
  return borrowed({ provider: 'Ollama', name: plainName(model), key: model, baseUrl }, undefined);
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
// LM Studio, then Unsloth Studio), then the models this game has been tested with (best first, from its game
// memory), then the rest, larger first, because a larger model is usually the stronger player. Between models of
// the same size, the Ollama default comes first, then LM Studio's copy of it.
function rank(candidate, testedModels = []) {
  if (!candidate.needsLoad) return candidate.loadedRank;
  const tested = testedModels.indexOf(candidate.name);
  return tested >= 0 ? 1 + tested / 1000 : 2;
}
const sameSizePreference = candidate => (candidate.name === defaultModel ? 0 : candidate.defaultCopy ? 1 : 2);

function ollamaCandidate(model, size, loaded = false) {
  return {
    label: 'Ollama ' + model,
    provider: 'Ollama',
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
      prompt => talkOllama(prompt, { model, contextLength }),
    ),
  };
}

function lmCandidate(model, key) {
  const instance = model.loaded_instances?.find(item => item?.id)?.id;
  let loadedId;
  return {
    label: 'LM Studio ' + model.key,
    provider: 'LM Studio',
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
        prompt => talkChat(prompt, { model: id, baseUrl: lmStudio, key, structured: true }),
      );
    },
  };
}

function unslothCandidate(model, key) {
  return {
    label: 'Unsloth Studio ' + model.id,
    provider: 'Unsloth Studio',
    name: model.id,
    needsLoad: false,
    loadedRank: 0.6,
    size: 0,
    prepare: async () => prepared(
      (snapshot, timeoutMs) => chooseChatModel(snapshot, { model: model.id, baseUrl: unsloth, key, ...withTimeout(timeoutMs) }),
      step => explainChat(step, { model: model.id, baseUrl: unsloth, key }),
      (question, timeoutMs) => pickChat(question, { model: model.id, baseUrl: unsloth, key, ...withTimeout(timeoutMs) }),
      prompt => talkChat(prompt, { model: model.id, baseUrl: unsloth, key }),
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
// Each keeps what its provider needs to unload and reload it: the model's own name (key), LM Studio's instance ids
// and the context it was loaded with.
function loadedModels(ollamaLoaded = [], lmModels = [], unslothModels = []) {
  const contextOf = entry => entry.loaded_instances.map(item => Number(item?.config?.context_length)).find(value => Number.isInteger(value) && value > 0);
  return [
    ...ollamaLoaded.map(entry => ({
      provider: 'Ollama', name: plainName(entry?.name ?? entry?.model), key: entry?.name ?? entry?.model, size: Number(entry?.size) || 0,
    })),
    ...lmModels.filter(entry => entry?.loaded_instances?.some(item => item?.id))
      .map(entry => ({
        provider: 'LM Studio', name: plainName(entry.key), key: entry.key, size: Number(entry.size_bytes) || 0,
        instances: entry.loaded_instances.map(item => item?.id).filter(id => typeof id === 'string' && id),
        contextLength: contextOf(entry),
      })),
    ...unslothModels.filter(entry => entry?.loaded === true).map(entry => ({ provider: 'Unsloth Studio', name: plainName(entry.id), size: 0 })),
  ].filter(entry => entry.name);
}

const listed = (url, field, key) => request(url, { key }).then(data => Array.isArray(data[field]) ? data[field] : [], () => []);

// Unsloth Studio's loaded models come from its light endpoint, never from /v1/models, which scans the whole model
// folder on disk and can hang its backend (The User's rule, as in ~/.claude/local-worker/Get-LocalModelStatus.ps1).
// Every entry it lists is loaded. Without a key Buddy sends the dummy bearer that keyless inference accepts.
const unslothLoadedUrl = unsloth + '/api/inference/loaded-models';
const unslothBearer = key => key || 'lm-studio';
const markLoaded = models => models?.map(entry => ({ ...entry, loaded: true }));

// The models loaded in each local provider now, as { provider, name }. Read-only; a provider that doesn't answer
// lists nothing. The mid-game hand-over (src/handover.js) uses it to see a model another app loads.
export async function listLoadedModels({ lmStudioKey, unslothKey } = {}) {
  const [ps, lm, studio] = await Promise.all([
    listed(ollama + '/api/ps', 'models'),
    listed(lmStudio + '/api/v1/models', 'models', lmStudioKey),
    listed(unslothLoadedUrl, 'data', unslothBearer(unslothKey)),
  ]);
  return loadedModels(ps, lm, markLoaded(studio)).map(({ provider, name }) => ({ provider, name }));
}

// Every text model each local provider offers, loaded or not, for the settings page (docs/settings-page.md), and
// a plain line for each provider that did not answer. Read-only, and Unsloth Studio lists only its loaded models
// through its light endpoint, never /v1/models.
export async function listLocalModels({ lmStudioKey, unslothKey } = {}) {
  const problems = [];
  const report = line => problems.push(line);
  const [tags, ps, lm, studio] = await Promise.all([
    inventory('Ollama', ollama + '/api/tags', 'models', undefined, report),
    listed(ollama + '/api/ps', 'models'),
    inventory('LM Studio', lmStudio + '/api/v1/models', 'models', lmStudioKey, report),
    inventory('Unsloth Studio', unslothLoadedUrl, 'data', unslothBearer(unslothKey), report),
  ]);
  const models = [
    ...(tags ?? []).filter(model => textModel(model?.name) && !model.remote_host && !model.remote_model).map(model => ({
      provider: 'Ollama', name: plainName(model.name), size: Number(model.size) || 0,
      loaded: ps.some(entry => entry?.name === model.name || entry?.model === model.name),
    })),
    ...(lm ?? []).filter(model => model?.type === 'llm' && textModel(model.key)).map(model => ({
      provider: 'LM Studio', name: plainName(model.key), size: Number(model.size_bytes) || 0,
      loaded: Boolean(model.loaded_instances?.some(item => item?.id)),
    })),
    ...(studio ?? []).filter(model => textModel(model?.id)).map(model => ({ provider: 'Unsloth Studio', name: plainName(model.id), size: 0, loaded: true })),
  ];
  return { models, problems };
}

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
//
// It never unloads a model it did not load. When no model can be used and another app's model takes the room a
// model would need, the result (refused or not) carries replace: { provider, name, label, run() }. The launcher
// runs it only with the player's permission: run() unloads that model, loads the one named by label and returns
// the player, whose restore() puts the other app's model back when Buddy stops.
export async function selectLocalPlayer({
  report = () => {}, progress = () => () => {}, confirmDownload, pull = pullOllama,
  lmStudioKey, unslothKey, hardware = null, resources = defaultResources, measure, watchTable,
  sampleTurns = signalRunSampleTurns, sleep = delay,
  // The settings page's saved model (docs/settings-page.md): only tries that one model ({ provider, name }), and
  // skip leaves out models already tried. With only, Buddy never offers a download in its place.
  only, skip = [],
} = {}) {
  const [ollamaModels, ollamaLoaded, lmModels, unslothModels] = await Promise.all([
    inventory('Ollama', ollama + '/api/tags', 'models', undefined, report),
    listed(ollama + '/api/ps', 'models'),
    inventory('LM Studio', lmStudio + '/api/v1/models', 'models', lmStudioKey, report),
    inventory('Unsloth Studio', unslothLoadedUrl, 'data', unslothBearer(unslothKey), report).then(markLoaded),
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
  const named = (candidate, model) => candidate.provider === model?.provider && candidate.name === model?.name;
  for (let at = candidates.length - 1; at >= 0; at--) {
    if ((only && !named(candidates[at], only)) || skip.some(model => named(candidates[at], model))) candidates.splice(at, 1);
  }
  if (only && !candidates.length) report(`${plainName(only.provider)} ${plainName(only.name)} is not available to Buddy now, so it was not tried.`);

  // A busy processor rules out a large model (docs/resource-awareness.md). Buddy says so once.
  let processorSaid = false;
  const sayProcessor = plan => {
    if (processorSaid || !plan.processorBusy) return;
    processorSaid = true;
    report(processorLine(plan.hardware.processor));
  };
  const attempted = new Set();
  // Models that were already loaded, that Buddy tried and dropped. The launcher may free them when it moves to an
  // assistant (with permission).
  const used = [];
  const quietMeasure = measure && (() => measure({ processorMs: 0 }));
  const borrowable = candidate => {
    if (candidate.needsLoad) return undefined;
    const entry = inMemory.find(item => item.provider === candidate.provider && item.key === candidate.name && item.provider !== 'Unsloth Studio');
    return entry ? borrowed(entry, lmStudioKey) : undefined;
  };

  const order = (a, b) => rank(a, resources?.testedModels) - rank(b, resources?.testedModels) ||
    (a.needsLoad && b.needsLoad ? b.size - a.size : 0) || sameSizePreference(a) - sameSizePreference(b);

  async function tryModel(candidate) {
    attempted.add(candidate);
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
        label: candidate.label, provider: candidate.provider, name: candidate.name,
        choose: snapshot => ready(snapshot), explain: ready.explain, pick: question => ready.pick(question),
        // Table chat (src/table-chat.js) uses the same model: one chat request each, never a model listing.
        ...(ready.talk && { talk: prompt => ready.talk(prompt) }),
        ...(candidate.release && { release: candidate.release }),
        ...(borrowable(candidate) && { borrowed: borrowable(candidate) }),
      };
    } catch (error) {
      failure = problem(error);
    } finally {
      stop();
    }
    // A model that slows the table while it thinks is too heavy for this PC right now, whatever the figures say. So is
    // a large model that keeps the processor busy.
    const verdict = await watch?.stop();
    if (verdict?.slow) {
      report(`Buddy won't use ${candidate.label}: the table took more than ${slowCallMs / 1000} seconds to answer twice in a row ` +
        'while it was thinking, so it is too heavy for this PC right now.');
    } else if (verdict?.busy && candidate.size > largeModelBytes) {
      report(`Buddy won't use ${candidate.label}: the processor stayed above ${Math.round(highProcessorLoad * 100)}% while it was thinking, ` +
        'so it is too heavy for this PC right now.');
    } else if (player) {
      return player;
    } else {
      report(candidate.label + ' failed the startup check (' + failure + ').');
    }
    // A dropped model Buddy loaded is unloaded before the next is tried, so two are never in memory together.
    await candidate.release?.(report, { measure: quietMeasure, sleep });
    const lent = borrowable(candidate);
    if (lent) used.push(lent);
    return undefined;
  }

  // What is free on this PC. Buddy names the card, what is free and what is loaded. If the card is already below
  // the game's reserve, Buddy uses no local model at all, not even a loaded one.
  const inMemory = loadedModels(ollamaLoaded, lmModels ?? [], unslothModels ?? []);
  if (hardware) {
    report(hardwareLine(hardware, resources, inMemory));
    if (!start.measured && start.systemShort) report(systemShortText(hardware.system));
    sayProcessor({ ...start, hardware });
  }

  // Making room: the smallest model another app loaded in Ollama or LM Studio whose memory would let the best
  // untried model fit. Unsloth Studio has no unload call Buddy uses. Without a measurement the cautious rule
  // applies: only when that model is the one model loaded, and only for a small model.
  let latest = { ...start, hardware };
  const replaceable = inMemory.filter(entry => entry.provider !== 'Unsloth Studio' && entry.size > 0 && entry.key);
  const roomAfter = (entry, size) => (latest.measured
    ? !latest.systemShort && !latest.heavy(size) && latest.spare + entry.size >= modelNeed(size)
    : inMemory.length === 1 && smallEnough(size) && !latest.systemShort);
  function replacement() {
    for (const candidate of candidates) {
      if (!candidate.needsLoad || attempted.has(candidate) || (latest.measured && latest.fits(candidate.size))) continue;
      const entry = replaceable.filter(item => roomAfter(item, candidate.size)).sort((a, b) => a.size - b.size)[0];
      if (entry) return replacementFor(entry, candidate);
    }
    return undefined;
  }
  const fitsNow = async size => {
    const plan = measure ? planBudget(await measure().catch(() => null), resources) : latest;
    return plan.measured ? plan.fits(size) : smallEnough(size) && !plan.systemShort;
  };
  function replacementFor(entry, candidate) {
    return {
      provider: entry.provider,
      name: entry.name,
      label: candidate.label,
      run: async () => {
        try {
          await unloadEntry(entry, lmStudioKey);
        } catch (error) {
          report(`Buddy could not unload ${entry.name} from ${entry.provider} (${problem(error)}), so it left it as it was.`);
          return undefined;
        }
        report(`Buddy unloaded ${entry.name} from ${entry.provider} to make room for ${candidate.label}.`);
        const restore = restorer(entry, lmStudioKey);
        // The provider can take a moment to free the memory, so Buddy reads it a few times.
        let room = false;
        for (let reading = 0; reading < 5 && !room; reading++) {
          if (reading) await sleep(1000);
          room = await fitsNow(candidate.size);
        }
        const player = room ? await tryModel(candidate) : undefined;
        if (player) return { ...player, restore };
        if (!room) report(`${candidate.label} still does not fit after Buddy unloaded ${entry.name}.`);
        await restore.now(report, `because ${candidate.label} could not be used`);
        return undefined;
      },
    };
  }
  // A failed search carries the replacement offer, when there is one.
  const fail = result => {
    const replace = replacement();
    return replace || used.length ? { refused: result === refused, ...(replace && { replace }), ...(used.length && { used }) } : result;
  };

  if (!start.roomForGame) {
    report(noRoomAdvice(inMemory));
    candidates.sort(order);
    return fail(refused);
  }

  // Before each load Buddy measures again (decision 9) and loads only if free memory covers the model's need and
  // the reserve. Without a measurement the cautious rule applies: nothing over 6 GB, nothing beside another model.
  let besideLoaded = false;
  let skipped = false;
  async function mayLoad(label, size) {
    let plan = start;
    if (measure) {
      const reading = await measure().catch(() => null);
      plan = planBudget(reading, resources);
      latest = { ...plan, hardware: reading };
    }
    if (plan.heavy(size)) {
      sayProcessor(latest);
      skipped = true;
      return false;
    }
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

  candidates.sort(order);
  let tried = 0;
  for (const candidate of candidates) {
    if (tried >= 3) break;
    // A large model that is already loaded is still unsuitable while the processor is busy.
    if (!candidate.needsLoad && start.heavy(candidate.size)) {
      skipped = true;
      continue;
    }
    if (candidate.needsLoad && !await mayLoad(candidate.label, candidate.size)) continue;
    tried++;
    const player = await tryModel(candidate);
    if (player) return player;
  }
  let offer = !only && ollamaModels && downloads.find(({ model }) => !ollamaModels.some(entry => entry.name === model));
  if (offer && !besideLoaded && !await mayLoad('Ollama ' + offer.model, offer.bytes)) offer = undefined;
  if (besideLoaded) {
    const named = inMemory.reduce((largest, entry) => (entry.size > largest.size ? entry : largest));
    report(`${named.provider} has ${named.name} loaded (about ${gbText(named.size)}). Buddy won't load another model beside it, because that can freeze Tabletop Simulator.`);
    report('Unload that model, load a small one such as qwen3-4b-instruct-2507 yourself, or start with --baseline.');
    return fail(refused);
  }
  if (!offer) {
    if (skipped && !tried) {
      if (!start.systemShort && !start.processorBusy) report(noFitLine);
      return fail(refused);
    }
    return fail(undefined);
  }
  if (await confirmDownload?.(offer) === true) {
    try {
      await pull(offer.model);
    } catch (error) {
      report('Download failed (' + problem(error) + ').');
      report('To retry manually, run ollama pull ' + offer.model);
      return fail(undefined);
    }
    return await tryModel(ollamaCandidate(offer.model, offer.bytes)) ?? fail(undefined);
  }
  report('To install a suggested local model manually, run ollama pull ' + offer.model);
  return fail(undefined);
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
