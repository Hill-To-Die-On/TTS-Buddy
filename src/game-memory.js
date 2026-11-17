// Each game's memory on this PC (docs/game-memory.md): one folder per game under the memory home, holding a small
// index of the game's parts and the files of the parts Buddy learned. The built-in pack in the repository is
// always the truth for built-in parts; learned parts are added on top. The memory never goes into Git.
//
// The index is written atomically. One that can't be read, or that a newer version of Buddy wrote, is moved aside
// with a timestamped name and reported, and a new index is started: nothing is ever overwritten silently, and a
// broken memory never stops Buddy from playing.
import { appendFileSync, existsSync, mkdirSync, readFileSync, renameSync, rmSync, unlinkSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, posix, win32 } from 'node:path';

export const memorySchema = 1;
export const trustLevels = ['drafted', 'tested', 'played', 'reviewed'];
const sources = ['built-in', 'learned'];
export const oldHistoryName = 'tts-buddy-history.jsonl';

export const isGameId = id => typeof id === 'string' && /^[a-z0-9][a-z0-9-]{0,62}$/.test(id);
const isPartId = id => typeof id === 'string' && /^[a-z0-9][a-z0-9-]{0,39}$/.test(id);
const isText = (value, max) => typeof value === 'string' && value.length <= max;
const isDate = value => typeof value === 'string' && /^\d{4}-\d\d-\d\d(T[\d:.]+Z)?$/.test(value);

// The base folder: TTS_BUDDY_HOME if set, otherwise Buddy's folder in local app data (the same place as the
// connection file for a desktop assistant), or the XDG state folder away from Windows.
export function memoryHome({ platform = process.platform, env = process.env } = {}) {
  if (env.TTS_BUDDY_HOME) return env.TTS_BUDDY_HOME;
  if (platform === 'win32') return win32.join(env.LOCALAPPDATA || win32.join(env.USERPROFILE || homedir(), 'AppData', 'Local'), 'TTS Buddy');
  return posix.join(env.XDG_STATE_HOME || posix.join(env.HOME || homedir(), '.local', 'state'), 'tts-buddy');
}

export function gameFolder(home, game) {
  if (!isGameId(game)) throw Error('Not a game name Buddy can keep a memory for');
  return join(home, 'games', game);
}

// Write to a temporary file beside the target, then rename it over the target, so a reader never sees half a file.
export function writeFileAtomic(file, text) {
  const temporary = `${file}.${process.pid}.${Date.now()}.tmp`;
  try {
    writeFileSync(temporary, text, { encoding: 'utf8', mode: 0o600 });
    renameSync(temporary, file);
  } catch (failure) {
    try { unlinkSync(temporary); } catch {}
    throw failure;
  }
}

function checkPart(part) {
  return part && typeof part === 'object' && !Array.isArray(part) && isPartId(part.id) && isText(part.kind, 40) &&
    isText(part.title, 60) && sources.includes(part.source) && trustLevels.includes(part.trust) && isDate(part.createdAt) &&
    isText(part.basis, 400) &&
    (part.file === undefined || (typeof part.file === 'string' && /^[a-z0-9][a-z0-9-]{0,39}\.jsonl?$/.test(part.file))) &&
    (part.paths === undefined || (Array.isArray(part.paths) && part.paths.every(path => isText(path, 200))));
}

// 'ok', 'newer' or 'corrupt'.
function checkIndex(index, game) {
  if (!index || typeof index !== 'object' || Array.isArray(index) || !Number.isInteger(index.schema) || index.schema < 1) return 'corrupt';
  if (index.schema > memorySchema) return 'newer';
  const ids = new Set();
  const ok = index.game === game && isText(index.title, 100) && isDate(index.createdAt) &&
    (index.workshopId === null || isText(index.workshopId, 40)) &&
    (index.fingerprint === null || (typeof index.fingerprint === 'object' && !Array.isArray(index.fingerprint))) &&
    Array.isArray(index.parts) && index.parts.every(part => checkPart(part) && !ids.has(part.id) && ids.add(part.id));
  return ok ? 'ok' : 'corrupt';
}

const stamp = date => date.toISOString().replace(/[:.]/g, '-');
const problemOf = failure => failure?.code ?? failure?.message ?? String(failure);

// A part of a game pack in the repository: built in and reviewed, unless the pack says it was learned (drafted by
// Buddy with its tools, as Horrified's parts were). Either way it lives in the repository and a reset never removes it.
function builtInPart(part) {
  return {
    id: part.id, kind: part.kind, title: part.title, source: part.source ?? 'built-in', trust: part.trust ?? 'reviewed',
    createdAt: part.createdAt, basis: part.basis, paths: [...part.paths],
  };
}

export class GameMemory {
  // Opens (or starts) a game's memory. Returns null, after one plain line, if the folder can't be used.
  static open({ home, pack, report = () => {}, now = () => new Date() }) {
    const folder = gameFolder(home, pack.game);
    const indexFile = join(folder, 'index.json');
    try {
      mkdirSync(folder, { recursive: true });
    } catch (failure) {
      report(`Buddy could not open its memory folder for ${pack.title} (${problemOf(failure)}), so it will not remember this game this time.`);
      return null;
    }

    let saved = null;
    let text = null;
    try {
      text = readFileSync(indexFile, 'utf8');
    } catch (failure) {
      if (failure?.code !== 'ENOENT') {
        report(`Buddy could not read its memory index for ${pack.title} (${problemOf(failure)}), so it will not use or change this game's memory this time.`);
        return null;
      }
    }
    if (text !== null) {
      let parsed;
      try { parsed = JSON.parse(text); } catch { parsed = undefined; }
      const verdict = checkIndex(parsed, pack.game);
      if (verdict === 'ok') {
        saved = parsed;
      } else {
        let aside = `index.${verdict}-${stamp(now())}.json`;
        for (let n = 2; existsSync(join(folder, aside)); n++) aside = `index.${verdict}-${stamp(now())}-${n}.json`;
        try {
          renameSync(indexFile, join(folder, aside));
        } catch (failure) {
          report(`Buddy could not read its memory index for ${pack.title} and could not move it aside (${problemOf(failure)}), so it will not use or change this game's memory this time.`);
          return null;
        }
        report(verdict === 'newer'
          ? `Buddy's memory index for ${pack.title} was written by a newer version of Buddy, so it moved it to ${aside} in ${folder} and started a new one. Nothing was deleted.`
          : `Buddy could not read its memory index for ${pack.title}, so it moved it to ${aside} in ${folder} and started a new one. Nothing was deleted.`);
      }
    }

    // The built-in pack is always the truth for its own parts; learned parts are kept while their files exist.
    const learned = (saved?.parts ?? []).filter(part => part.source === 'learned' && part.file && existsSync(join(folder, part.file)));
    const index = {
      schema: memorySchema, game: pack.game, title: pack.title, workshopId: pack.workshopId ?? null, fingerprint: pack.fingerprint ?? null,
      createdAt: saved?.createdAt ?? now().toISOString(),
      parts: [...pack.parts.map(builtInPart), ...learned],
    };
    const memory = new GameMemory({ folder, indexFile, index, pack, now });
    if (!saved || JSON.stringify(saved) !== JSON.stringify(index)) {
      try {
        memory.writeIndex();
      } catch (failure) {
        report(`Buddy could not write its memory index for ${pack.title} (${problemOf(failure)}), so it will not remember this game this time.`);
        return null;
      }
    }
    return memory;
  }

  // Deletes a game's whole memory folder. Built-in packs live in the repository and are never touched.
  static forget({ home, game }) {
    const folder = gameFolder(home, game);
    if (!existsSync(folder)) return false;
    rmSync(folder, { recursive: true, force: true });
    return true;
  }

  constructor({ folder, indexFile, index, pack, now }) {
    this.folder = folder;
    this.indexFile = indexFile;
    this.index = index;
    this.pack = pack;
    this.now = now;
  }

  get title() { return this.index.title; }
  get parts() { return this.index.parts; }
  get historyFile() { return join(this.folder, 'history.jsonl'); }
  part(id) { return this.index.parts.find(part => part.id === id) ?? null; }
  // What Buddy learned on this PC and a reset removes: not the history, and not a pack's parts.
  learnedParts() { return this.index.parts.filter(part => part.source === 'learned' && part.file && part.kind !== 'records'); }

  writeIndex() {
    writeFileAtomic(this.indexFile, JSON.stringify(this.index, null, 1) + '\n');
  }

  // The data of a learned part, or null if it is missing or unreadable.
  read(id) {
    const part = this.part(id);
    if (!part?.file || part.source !== 'learned') return null;
    try {
      return JSON.parse(readFileSync(join(this.folder, part.file), 'utf8'));
    } catch {
      return null;
    }
  }

  // Writes a learned part's data, then lists it in the index with its trust and basis.
  save({ id, kind, title, trust, basis, data }) {
    const part = { id, kind, title, source: 'learned', trust, createdAt: this.now().toISOString(), basis, file: `${id}.json` };
    if (!trustLevels.includes(trust)) throw Error('Unknown trust level');
    if (!checkPart(part) || this.pack.parts.some(builtIn => builtIn.id === id) || id === 'history') throw Error('Not a part Buddy can learn');
    writeFileAtomic(join(this.folder, part.file), JSON.stringify(data, null, 1) + '\n');
    this.index.parts = [...this.index.parts.filter(other => other.id !== id), part];
    this.writeIndex();
    return part;
  }

  // Public records of play, one JSON line each. The part is listed the first time a record is written.
  appendHistory(entry) {
    appendFileSync(this.historyFile, JSON.stringify(entry) + '\n', 'utf8');
    if (!this.part('history')) {
      this.index.parts = [...this.index.parts, {
        id: 'history', kind: 'records', title: 'History', source: 'learned', trust: 'played', createdAt: this.now().toISOString(),
        basis: 'Public moves and results of games played at the table.', file: 'history.jsonl',
      }];
      this.writeIndex();
    }
  }

  historyCount() {
    return countLines(this.historyFile, () => true);
  }

  // Removes one learned part, such as tuned settings reset to the built-in ones. Never the history or a pack's part.
  // Returns whether there was one to remove.
  forgetPart(id) {
    if (id === 'history') throw Error('The history is not removed this way');
    if (this.pack.parts.some(builtIn => builtIn.id === id)) throw Error('A built-in part is never removed');
    const part = this.part(id);
    if (!part) return false;
    if (part.file) {
      try { unlinkSync(join(this.folder, part.file)); } catch (failure) { if (failure?.code !== 'ENOENT') throw failure; }
    }
    this.index.parts = this.index.parts.filter(other => other !== part);
    this.writeIndex();
    return true;
  }

  // Removes every learned part except the history. Returns the parts removed.
  reset() {
    const removed = this.learnedParts();
    for (const part of removed) {
      try { unlinkSync(join(this.folder, part.file)); } catch (failure) { if (failure?.code !== 'ENOENT') throw failure; }
    }
    this.index.parts = this.index.parts.filter(part => !removed.includes(part));
    this.writeIndex();
    return removed;
  }
}

function countLines(file, keep) {
  let text;
  try {
    text = readFileSync(file, 'utf8');
  } catch {
    return 0;
  }
  let count = 0;
  for (const line of text.split('\n')) {
    if (!line.trim()) continue;
    try {
      if (keep(JSON.parse(line))) count++;
    } catch {}
  }
  return count;
}

// The old shared history file is still read, but no longer written. Signal Run's old records have no game field.
export function countOldHistory(file, game) {
  return countLines(file, entry => entry && typeof entry === 'object' && (entry.game ?? 'signal-run') === game);
}

const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
export function dayText(iso) {
  const [year, month, day] = iso.slice(0, 10).split('-').map(Number);
  return `${day} ${months[month - 1]} ${year}`;
}

// What the memory command shows: every part, where it came from and how far it is trusted.
export function describeMemory(memory, { oldHistory = 0, title } = {}) {
  if (!memory) return [`Buddy has no memory of ${title ?? 'this game'} open this time.`];
  const lines = [`What Buddy knows about ${memory.title}, kept in ${memory.folder}:`];
  for (const part of memory.parts) {
    const where = part.source === 'built-in' ? 'built in' : part.paths ? 'learned, in the game pack' : `learned on this PC on ${dayText(part.createdAt)}`;
    let basis = part.basis;
    if (part.kind === 'records') {
      const count = memory.historyCount();
      basis = `${count} ${count === 1 ? 'record' : 'records'} in this folder${oldHistory ? `, plus ${oldHistory} in the old ${oldHistoryName}` : ''}.`;
    }
    lines.push(`${part.title}: ${where}, ${part.trust}. ${basis}`);
  }
  if (!memory.part('history') && oldHistory) lines.push(`History: ${oldHistory} records in the old ${oldHistoryName}, none in this folder yet.`);
  lines.push('Trust goes from drafted to tested, played and reviewed.',
    `To clear what Buddy learned, start it with --reset-learnings ${memory.index.game}.`,
    `To delete this folder, start it with --forget-game ${memory.index.game}.`);
  return lines;
}
