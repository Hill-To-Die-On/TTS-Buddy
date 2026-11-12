import { mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { writeFileAtomic } from './game-memory.js';

// Buddy's own settings, kept beside its game memory in settings.json (TTS_BUDDY_HOME moves both). Only settings
// the player chose are stored here, such as mayUnloadModels (docs/resource-awareness.md, "Making room").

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
  mkdirSync(home, { recursive: true });
  writeFileAtomic(settingsPath(home), JSON.stringify({ ...readSettings(home), [name]: value }, null, 2) + '\n');
}
