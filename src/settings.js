import { mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { writeFileAtomic } from './game-memory.js';

// Buddy's own settings, kept beside its game memory in settings.json (TTS_BUDDY_HOME moves both). Only settings
// the player chose are stored here: mayUnloadModels (docs/resource-awareness.md, "Making room"), and what the
// settings page saves (docs/settings-page.md): assistantWhenShort, the player choice and each game's defaults.
// Start-up reads them as defaults; a flag given at start-up always wins.

export const settingsPath = home => join(home, 'settings.json');

// A missing or unreadable file is no settings at all, so Buddy behaves as if nothing was chosen.
export function readSettings(home) {
  try {
    const saved = JSON.parse(readFileSync(settingsPath(home), 'utf8'));
    return saved && typeof saved === 'object' && !Array.isArray(saved) ? saved : {};
  } catch {
    return {};
  }
}

export function saveSetting(home, name, value) {
  writeSettings(home, { [name]: value });
}

// Merges the given top-level settings over the saved ones, keeping any it does not name. Returns the result.
export function writeSettings(home, changes) {
  mkdirSync(home, { recursive: true });
  const next = { ...readSettings(home), ...changes };
  writeFileAtomic(settingsPath(home), JSON.stringify(next, null, 2) + '\n');
  return next;
}

// The player choice (docs/settings-page.md). primary is one of:
// - auto: Buddy's usual order (docs/desktop-assistants.md, "Choosing the player"); fallbacks are not used.
// - rules: the rules-based player.
// - model: one local model, named by provider and name.
// - local: any local model that fits.
// - assistant: a desktop assistant.
// fallbacks are tried in order after the primary: local, assistant or rules, each once.
export const playerPrimaries = ['auto', 'rules', 'model', 'local', 'assistant'];
export const playerFallbacks = ['local', 'assistant', 'rules'];
export const modelProviders = ['Ollama', 'LM Studio', 'Unsloth Studio'];
export const defaultPlayer = Object.freeze({ primary: 'auto', model: null, fallbacks: Object.freeze([]) });

const plainText = (value, max) => typeof value === 'string' && value.length > 0 && value.length <= max && !/[\u0000-\u001f\u007f]/.test(value);

// A checked copy of a player choice, or an Error saying what is wrong.
export function checkPlayer(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw Error('The player choice is not one Buddy can use.');
  const { primary } = value;
  if (!playerPrimaries.includes(primary)) throw Error(`Choose the player as one of ${playerPrimaries.join(', ')}.`);
  let model = null;
  if (primary === 'model') {
    const given = value.model;
    if (!given || !modelProviders.includes(given.provider)) throw Error(`Choose the model's provider: ${modelProviders.join(', ')}.`);
    if (!plainText(given.name, 200)) throw Error('Choose which local model Buddy plays with.');
    model = { provider: given.provider, name: given.name };
  }
  if (primary === 'auto' || primary === 'rules') return { primary, model, fallbacks: [] };
  const fallbacks = value.fallbacks ?? [];
  if (!Array.isArray(fallbacks)) throw Error('The fallbacks must be a list.');
  for (const step of fallbacks) {
    if (!playerFallbacks.includes(step) || step === primary) throw Error(`Each fallback is one of ${playerFallbacks.filter(step => step !== primary).join(', ')}.`);
  }
  if (new Set(fallbacks).size !== fallbacks.length) throw Error('Each fallback can be chosen once.');
  return { primary, model, fallbacks: [...fallbacks] };
}

// What start-up does with the saved choice: an order of steps (null for Buddy's usual order), the saved model, and
// whether a short graphics card moves Buddy onto a desktop assistant. A saved choice that is not valid is ignored.
export function playerChoice(settings = {}) {
  const assistantWhenShort = settings.assistantWhenShort !== false;
  let player;
  try {
    player = checkPlayer(settings.player);
  } catch {
    return { order: null, model: null, assistantWhenShort };
  }
  if (player.primary === 'auto') return { order: null, model: null, assistantWhenShort };
  const order = [player.primary, ...player.fallbacks];
  const rules = order.indexOf('rules');
  return { order: rules >= 0 ? order.slice(0, rules + 1) : order, model: player.model, assistantWhenShort };
}
