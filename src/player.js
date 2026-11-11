const cards = new Set(['Charge', 'Boost', 'Jam']);
const slug = /^[a-z][a-z-]{0,39}$/;

// A tutorial step as the table shows it. Only the lesson itself is kept, never feedback or earlier notes.
function validTutorial(t) {
  const text = (value, max) => typeof value === 'string' && value.length > 0 && value.length <= max;
  if (!t || !slug.test(t.game) || !text(t.id, 100) || !slug.test(t.stepId) ||
      !Number.isSafeInteger(t.total) || t.total < 1 || t.total > 100 ||
      !Number.isSafeInteger(t.step) || t.step < 1 || t.step > t.total ||
      !text(t.title, 100) || !text(t.text, 600) || (t.hint != null && !text(t.hint, 100)) ||
      typeof t.needsPractice !== 'boolean' || typeof t.practiceDone !== 'boolean') {
    throw Error('Invalid table snapshot');
  }
  return {
    game: t.game, id: t.id, stepId: t.stepId, step: t.step, total: t.total, title: t.title, text: t.text,
    hint: t.hint ?? null, needsPractice: t.needsPractice, practiceDone: t.practiceDone,
  };
}

export function validateSnapshot(snapshot) {
  if (snapshot?.hand && !Array.isArray(snapshot.hand) && Object.keys(snapshot.hand).length === 0) {
    snapshot = { ...snapshot, hand: [] };
  }
  if (snapshot?.legalActions && !Array.isArray(snapshot.legalActions) && Object.keys(snapshot.legalActions).length === 0) {
    snapshot = { ...snapshot, legalActions: [] };
  }
  if (snapshot?.previews && !Array.isArray(snapshot.previews) && Object.keys(snapshot.previews).length === 0) {
    snapshot = { ...snapshot, previews: [] };
  }
  if (!snapshot || snapshot.protocol !== 1 || typeof snapshot.matchId !== 'string' ||
      !Number.isSafeInteger(snapshot.revision) || !['playing', 'finished', 'setup'].includes(snapshot.phase) ||
      !['human', 'buddy'].includes(snapshot.activeSeat) || !snapshot.scores ||
      !Array.isArray(snapshot.hand) || !Array.isArray(snapshot.legalActions) ||
      !['running', 'paused', 'manual', 'complete', 'tutorial'].includes(snapshot.status)) {
    throw Error('Invalid table snapshot');
  }

  const hand = snapshot.hand.map(card => {
    if (!Number.isSafeInteger(card.slot) || !cards.has(card.card)) throw Error('Invalid table snapshot');
    return { slot: card.slot, card: card.card };
  });
  const legalActions = snapshot.legalActions.map(actionId => {
    if (typeof actionId !== 'string' || !/^\d+:\d+$/.test(actionId)) throw Error('Invalid table snapshot');
    return actionId;
  });
  const previews = (snapshot.previews ?? []).map(preview => {
    if (!legalActions.includes(preview.actionId) || !Number.isSafeInteger(preview.human) ||
        preview.human < 0 || !Number.isSafeInteger(preview.buddy) || preview.buddy < 0) {
      throw Error('Invalid table snapshot');
    }
    return { actionId: preview.actionId, human: preview.human, buddy: preview.buddy };
  });
  const lastAction = snapshot.lastAction && ['human', 'buddy'].includes(snapshot.lastAction.seat) && cards.has(snapshot.lastAction.card)
    ? { seat: snapshot.lastAction.seat, card: snapshot.lastAction.card, effect: String(snapshot.lastAction.effect || '').slice(0, 100) }
    : null;
  return {
    protocol: 1, matchId: snapshot.matchId, revision: snapshot.revision,
    phase: snapshot.phase, activeSeat: snapshot.activeSeat,
    scores: { human: Number(snapshot.scores.human), buddy: Number(snapshot.scores.buddy) },
    hand, legalActions, previews, status: snapshot.status, lastAction,
    winner: ['human', 'buddy', 'draw'].includes(snapshot.winner) ? snapshot.winner : null,
    ...(snapshot.status === 'tutorial' && { tutorial: validTutorial(snapshot.tutorial) }),
  };
}

export function chooseBaseline(snapshot) {
  const values = { Boost: 2, Jam: 1.5, Charge: 1 };
  const ranked = [...snapshot.hand].sort((a, b) => values[b.card] - values[a.card]);
  return ranked.map(card => `${snapshot.revision}:${card.slot}`).find(id => snapshot.legalActions.includes(id));
}

// Every game asks a local model the same kind of question: a prompt with lettered options, answered
// with JSON naming one of the offered letters.
export const optionLetters = count => Array.from({ length: count }, (_, index) => String.fromCharCode(65 + index));

function choiceSchema(letters) {
  return {
    type: 'object',
    properties: { choice: { type: 'string', enum: letters } },
    required: ['choice'],
    additionalProperties: false,
  };
}

export function parseChoice(text, letters) {
  let response;
  try {
    response = JSON.parse(text);
  } catch {
    throw Error('Invalid model response');
  }
  if (!response || typeof response.choice !== 'string' || !/^[A-Z]$/.test(response.choice) || !letters.includes(response.choice)) {
    throw Error('Invalid model response');
  }
  return response.choice;
}

export function parseModelChoice(text, snapshot) {
  const letter = parseChoice(text, optionLetters(snapshot.legalActions.length));
  return snapshot.legalActions[letter.charCodeAt(0) - 65];
}

export function publicDescription(snapshot) {
  const action = snapshot.lastAction;
  return action ? `${action.seat === 'buddy' ? 'Buddy' : 'Human'} played ${action.card}.${action.effect ? ' ' + action.effect : ''}` : '';
}

export async function generateOllama(baseUrl, timeoutMs, body) {
  const response = await fetch(`${baseUrl}/api/generate`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    signal: AbortSignal.timeout(timeoutMs),
    redirect: 'error',
    body: JSON.stringify({ ...body, stream: false }),
  });
  if (!response.ok) throw Object.assign(Error('Local model unavailable'), { status: response.status });
  return response.json();
}

export async function preloadOllama({ model, timeoutMs = 120000, baseUrl = 'http://127.0.0.1:11434' }) {
  if (!model) throw Error('Choose a local Ollama model');
  const result = await generateOllama(baseUrl, timeoutMs, { model });
  if (result?.done !== true) throw Error('Local model unavailable');
}

function modelTurn(snapshot) {
  if (snapshot.legalActions.length < 1 || snapshot.legalActions.length > 26) throw Error('Invalid table snapshot');

  const options = snapshot.legalActions.map((actionId, index) => {
    const slot = Number(actionId.split(':')[1]);
    const card = snapshot.hand.find(item => item.slot === slot);
    const preview = snapshot.previews.find(item => item.actionId === actionId);
    if (!card || !preview) throw Error('Invalid table snapshot');
    return { letter: String.fromCharCode(65 + index), card: card.card, ...preview };
  });
  const lines = options.map(option =>
    `${option.letter}: ${option.card} -> Buddy ${option.buddy}, Human ${option.human}${option.buddy >= 7 ? ' (Buddy wins)' : ''}`
  ).join('\n');
  const prompt = `You are Buddy in Signal Run. First to 7 points wins. Choose the best legal action; take an immediate win. Jam reduces the human score by 1, minimum zero. Current score: Buddy ${snapshot.scores.buddy}, Human ${snapshot.scores.human}. Results after each legal play:\n${lines}\nReturn JSON with choice equal to one letter.`;
  return { prompt, letters: options.map(option => option.letter), name: 'signal_run_turn' };
}

const actionFor = (snapshot, letter) => snapshot.legalActions[letter.charCodeAt(0) - 65];

// Asks an Ollama model to pick one of the question's letters.
export async function pickOllama({ prompt, letters }, {
  model, timeoutMs = 30000, baseUrl = 'http://127.0.0.1:11434', contextLength,
} = {}) {
  if (!model) throw Error('Choose a local Ollama model');
  const data = await generateOllama(baseUrl, timeoutMs, {
    model,
    format: choiceSchema(letters),
    options: { temperature: 0, num_predict: 40, ...(contextLength && { num_ctx: contextLength }) },
    ...(contextLength && { think: false }),
    prompt,
  });
  return parseChoice(data.response, letters);
}

export async function chooseOllama(snapshot, options = {}) {
  if (!options.model) throw Error('Choose a local Ollama model');
  return actionFor(snapshot, await pickOllama(modelTurn(snapshot), options));
}

// One OpenAI-style chat completion against a local server (LM Studio or Unsloth Studio).
export async function chatComplete({ model, baseUrl, key, timeoutMs = 30000, content, schema, name, structured, maxTokens }) {
  const response = await fetch(baseUrl + '/v1/chat/completions', {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      ...(key && { authorization: 'Bearer ' + key }),
    },
    signal: AbortSignal.timeout(timeoutMs),
    redirect: 'error',
    body: JSON.stringify({
      model,
      messages: [{ role: 'user', content }],
      temperature: 0,
      max_tokens: maxTokens,
      stream: false,
      ...(structured && { response_format: { type: 'json_schema', json_schema: { name, strict: true, schema } } }),
    }),
  });
  if (!response.ok) throw Object.assign(Error('Local model unavailable'), { status: response.status });
  const data = await response.json();
  return data.choices?.[0]?.message?.content;
}

// Asks an OpenAI-style local server (LM Studio or Unsloth Studio) to pick one of the question's letters.
export async function pickChat({ prompt, letters, name }, { model, baseUrl, key, timeoutMs = 30000, structured }) {
  const content = await chatComplete({
    model, baseUrl, key, timeoutMs, schema: choiceSchema(letters), structured, name, maxTokens: 96,
    content: prompt + '\nUse the exact format {"choice":"<letter>"}, replacing <letter> with your chosen option.',
  });
  return parseChoice(content, letters);
}

export async function chooseChatModel(snapshot, options) {
  return actionFor(snapshot, await pickChat(modelTurn(snapshot), options));
}

// The Signal Run turn as a lettered question, the form every provider answers.
export const signalRunQuestion = snapshot => modelTurn(snapshot);

// Start-up sample turns: each game adapter can supply turns with a known best answer, and a model must get them
// all right before Buddy trusts it. Signal Run's: B takes the immediate win. Games without their own use these.
const sampleSnapshot = {
  scores: { buddy: 5, human: 6 },
  hand: [{ slot: 1, card: 'Jam' }, { slot: 2, card: 'Boost' }],
  legalActions: ['1:1', '1:2'],
  previews: [
    { actionId: '1:1', buddy: 5, human: 5 },
    { actionId: '1:2', buddy: 7, human: 6 },
  ],
};
export const signalRunSampleTurns = Object.freeze([Object.freeze({ question: modelTurn(sampleSnapshot), answer: 'B' })]);

// A Signal Run move from any player that answers lettered questions (a local model or a desktop assistant).
export async function chooseWithPick(snapshot, pick) {
  return actionFor(snapshot, await pick(modelTurn(snapshot)));
}
