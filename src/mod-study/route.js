// Who writes the study (docs/mod-study.md, step 2): a desktop assistant through the brain port, or a strong local
// model where the PC can spare it, following the resource rules (docs/resource-awareness.md). The study never loads
// or unloads a model: it uses one that is already loaded, at least about 14B, and only while Tabletop Simulator is
// not running, since a long study keeps the graphics card busy for minutes. With neither, Buddy keeps the scan alone.
import { execFile } from 'node:child_process';
import { GB } from '../resources.js';

export const ollamaUrl = 'http://127.0.0.1:11434';
export const lmStudioUrl = 'http://127.0.0.1:1234';
export const unslothUrl = 'http://127.0.0.1:8888';
// What a desktop assistant gets in one question, in characters.
export const assistantBudget = 60_000;
const studyTokens = 8192;
const minimumBillions = 14;

// A model's size in billions of parameters from its name (qwen3.5-27b, gpt-oss-20b, qwen3-coder-30b-a3b), or null.
export function billionsOf(name) {
  const found = [...String(name ?? '').matchAll(/(?:^|[^a-z0-9.])(\d+(?:\.\d+)?)b(?![a-z0-9])/gi)].map(match => Number(match[1]));
  return found.length ? Math.max(...found) : null;
}

export const strongEnough = model => (billionsOf(model.name) ?? 0) >= minimumBillions || (!billionsOf(model.name) && (model.size ?? 0) >= 9 * GB);

// How many characters of prompt fit a context of this many tokens, leaving room for the answer.
export function budgetFor(contextTokens) {
  const tokens = Number(contextTokens) || 0;
  return Math.max(0, Math.min(assistantBudget, Math.floor((tokens - studyTokens - 1024) * 3)));
}

async function getJson(fetchImpl, url, key) {
  try {
    const response = await fetchImpl(url, { headers: key ? { authorization: 'Bearer ' + key } : {}, signal: AbortSignal.timeout(3000), redirect: 'error' });
    return response.ok ? await response.json() : null;
  } catch {
    return null;
  }
}

// The models loaded now in Ollama and LM Studio, with their size and context length where the server says.
export async function loadedStudyModels({ fetchImpl = globalThis.fetch, lmStudioKey } = {}) {
  const [ps, lm] = await Promise.all([getJson(fetchImpl, ollamaUrl + '/api/ps'), getJson(fetchImpl, lmStudioUrl + '/api/v1/models', lmStudioKey)]);
  const models = [];
  for (const entry of ps?.models ?? []) {
    if (typeof entry?.name !== 'string') continue;
    models.push({ provider: 'Ollama', name: entry.name, size: Number(entry.size) || 0, context: Number(entry.context_length) || 32768 });
  }
  for (const entry of lm?.models ?? []) {
    if (entry?.type !== 'llm' || typeof entry.key !== 'string' || !entry.loaded_instances?.length) continue;
    const context = entry.loaded_instances.map(item => Number(item?.config?.context_length)).find(value => Number.isInteger(value) && value > 0);
    models.push({ provider: 'LM Studio', name: entry.key, size: Number(entry.size_bytes) || 0, context: context ?? 4096 });
  }
  return models;
}

// The strongest loaded model whose context leaves room for a useful chunk, or a reason there is none.
export function chooseLocalStudyModel(models) {
  const strong = models.filter(strongEnough);
  if (!strong.length) {
    return { model: null, reason: models.length
      ? `the loaded local models (${models.map(model => model.name).join(', ')}) are too small to study a mod's scripts well; it needs about ${minimumBillions}B or more`
      : 'no local model is loaded, and Buddy never loads one for a study' };
  }
  const roomy = strong.filter(model => budgetFor(model.context) >= 8000);
  if (!roomy.length) return { model: null, reason: `${strong[0].name} is loaded with too short a context for a study; load it with at least 16,384 tokens` };
  roomy.sort((a, b) => (billionsOf(b.name) ?? 0) - (billionsOf(a.name) ?? 0) || b.size - a.size);
  return { model: roomy[0], reason: null };
}

// Whether Tabletop Simulator is running on this PC (Windows only; elsewhere Buddy can't tell, and says no).
export function ttsRunning({ platform = process.platform } = {}) {
  if (platform !== 'win32') return Promise.resolve(false);
  return new Promise(resolve => {
    execFile('tasklist.exe', ['/FI', 'IMAGENAME eq Tabletop Simulator.exe', '/NH', '/FO', 'CSV'], { windowsHide: true, timeout: 5000 }, (failure, stdout) => {
      resolve(!failure && /Tabletop Simulator\.exe/i.test(String(stdout)));
    });
  });
}

// A desktop assistant through the brain port.
export function assistantStudyRoute(brain, { timeoutMs = 15 * 60_000 } = {}) {
  return {
    kind: 'assistant', label: 'desktop assistant', budget: assistantBudget,
    ask: (prompt, { part, of }) => brain.askStudy({ prompt, part, of }, { timeoutMs }),
  };
}

// A loaded local model, asked for JSON.
export function localStudyRoute(model, { fetchImpl = globalThis.fetch, timeoutMs = 20 * 60_000, lmStudioKey } = {}) {
  const budget = budgetFor(model.context);
  const post = async (url, body, key) => {
    const response = await fetchImpl(url, {
      method: 'POST', headers: { 'content-type': 'application/json', ...(key && { authorization: 'Bearer ' + key }) },
      body: JSON.stringify(body), signal: AbortSignal.timeout(timeoutMs), redirect: 'error',
    });
    if (!response.ok) throw Error(`${model.provider} answered ${response.status}.`);
    return response.json();
  };
  const ask = model.provider === 'Ollama'
    ? async prompt => (await post(ollamaUrl + '/api/generate', {
      model: model.name, prompt, stream: false, format: 'json', think: false,
      options: { temperature: 0, num_predict: studyTokens, num_ctx: model.context },
    })).response
    : async prompt => (await post(lmStudioUrl + '/v1/chat/completions', {
      model: model.name, messages: [{ role: 'user', content: prompt }], temperature: 0, max_tokens: studyTokens, stream: false,
    }, lmStudioKey)).choices?.[0]?.message?.content;
  return { kind: 'local', label: `${model.name} in ${model.provider}`, budget, ask };
}
