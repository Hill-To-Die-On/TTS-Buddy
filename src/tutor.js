import { chatComplete, generateOllama } from './player.js';

// Tutorial mode: the table owns the lessons and checks every practice move with the game's rules.
// The model only rephrases the step on screen in friendlier words, shown beside the lesson text. A guided game's
// pause (kind guide) is explained the same way, from the pause's own text.
export const NOTE_LIMIT = 240;
const gameNames = { 'signal-run': 'Signal Run', 'flamme-rouge': 'Flamme Rouge', horrified: 'Horrified' };

export function tutorPrompt(step) {
  const facts = [
    `${step.title}.`,
    step.text,
    step.needsPractice && step.hint ? `Next, the player will try this: ${step.hint}.` : '',
  ].filter(Boolean).join('\n');
  const game = gameNames[step.game] || 'a tabletop game';
  const added = step.names ? 'rules, numbers, names, tactics' : 'rules, numbers, tactics';
  const opening = step.kind === 'guide'
    ? `You are Buddy, a friendly player teaching a new player ${game} during their first game. The game is paused so they can see what comes next. `
    : `You are Buddy, a friendly opponent teaching a new player ${game}, one step at a time. This is step ${step.step} of ${step.total}. `;
  const prompt = opening + 'Explain it in one or two short sentences of plain British English. ' +
    `Use only the facts below. Don't add ${added} or anything else that isn't in them.\n` +
    `Facts:\n${facts}\nReturn JSON with note set to your explanation.`;
  const schema = {
    type: 'object',
    properties: { note: { type: 'string', maxLength: NOTE_LIMIT } },
    required: ['note'],
    additionalProperties: false,
  };
  return { prompt, schema };
}

// Game words a note may use whatever the step says: they name parts of the game, not facts about this moment.
const gameWords = new Set(['Buddy', 'I', 'Hero', 'Heroes', 'Monster', 'Monsters', 'Phase', 'Item', 'Items', 'Perk', 'Perks', 'Terror',
  'Frenzy', 'Villager', 'Villagers', 'Next', 'OK']);
const escaped = word => word.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const mentions = (text, name) => new RegExp(`(^|[^A-Za-z])${escaped(name)}(?![A-Za-z])`).test(text);
const plainWord = word => word.replace(/'s$/, '').toLowerCase();

// For a game that lists its names (places, people, Monsters, Items): the note may only use those found in the step's
// own text, and any other capitalised word after the start of a sentence must be in the text too.
function namesGrounded(note, step) {
  const own = `${step.title ?? ''} ${step.text ?? ''} ${step.hint ?? ''}`;
  if (step.names.some(name => mentions(note, name) && !mentions(own, name))) return false;
  const ownWords = new Set((own.match(/[A-Za-z]+(?:'[a-z]+)?/g) ?? []).map(plainWord));
  for (const sentence of note.split(/(?<=[.!?:;])\s+/)) {
    const words = sentence.match(/[A-Za-z]+(?:'[a-z]+)?/g) ?? [];
    if (words.slice(1).some(word => /^[A-Z]/.test(word) && !gameWords.has(word.replace(/'s$/, '')) && !ownWords.has(plainWord(word)))) return false;
  }
  return true;
}

// A note is one line of bounded plain text. As a cheap check against invented rules,
// it may only use numbers that already appear in the lesson, and names too for a game that lists them.
export function groundedNote(text, step) {
  if (typeof text !== 'string') return null;
  const note = text.replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, NOTE_LIMIT).trim();
  if (!note) return null;
  const known = new Set(`${step.title} ${step.text} ${step.hint ?? ''}`.match(/\d+/g) ?? []);
  if ((note.match(/\d+/g) ?? []).some(number => !known.has(number))) return null;
  if (Array.isArray(step.names) && !namesGrounded(note, step)) return null;
  return note;
}

function parseNote(raw, step) {
  let note;
  try {
    note = JSON.parse(raw)?.note;
  } catch {
    throw Error('Invalid tutorial note');
  }
  const grounded = groundedNote(note, step);
  if (!grounded) throw Error('Ungrounded tutorial note');
  return grounded;
}

export async function explainOllama(step, { model, baseUrl = 'http://127.0.0.1:11434', timeoutMs = 30000, contextLength } = {}) {
  if (!model) throw Error('Choose a local Ollama model');
  const { prompt, schema } = tutorPrompt(step);
  const data = await generateOllama(baseUrl, timeoutMs, {
    model,
    format: schema,
    options: { temperature: 0, num_predict: 120, ...(contextLength && { num_ctx: contextLength }) },
    ...(contextLength && { think: false }),
    prompt,
  });
  return parseNote(data.response, step);
}

export async function explainChat(step, { model, baseUrl, key, timeoutMs = 30000, structured }) {
  const { prompt, schema } = tutorPrompt(step);
  const content = await chatComplete({
    model, baseUrl, key, timeoutMs, schema, structured, name: 'tutorial_note', maxTokens: 160,
    content: prompt + '\nUse the exact format {"note":"<your explanation>"}.',
  });
  return parseNote(content, step);
}
