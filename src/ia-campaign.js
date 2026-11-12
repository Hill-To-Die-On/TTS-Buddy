// The Imperial Assault campaign record in game memory (docs/imperial-assault.md): one file per play group, in
// campaigns/ under Imperial Assault's game folder. The record itself is plain data made by the Lua campaign layer
// (tts/imperial-assault/campaign/record.lua); this side only keeps it safe. A file is written atomically; one that
// can't be read, or that a newer Buddy wrote, is moved aside with a timestamped name and reported, never overwritten.
// Resetting learnings leaves campaigns alone; forgetting the game deletes them with the rest of its folder.
import { existsSync, mkdirSync, readFileSync, readdirSync, renameSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { gameFolder, memoryHome, writeFileAtomic } from './game-memory.js';

export const campaignGame = 'imperial-assault';
export const campaignFileSchema = 1;
export const campaignRecordSchema = 1;

const reserved = /^(con|prn|aux|nul|com\d|lpt\d)$/;
export const isPlayGroup = id => typeof id === 'string' && /^[a-z0-9][a-z0-9-]{0,39}$/.test(id) && !reserved.test(id);

export function campaignFolder(home = memoryHome()) {
  return join(gameFolder(home, campaignGame), 'campaigns');
}

function fileFor(home, group) {
  if (!isPlayGroup(group)) throw Error('Not a play group name Buddy can keep a campaign for');
  return join(campaignFolder(home), `${group}.json`);
}

const isRecord = r => r && typeof r === 'object' && !Array.isArray(r) && Number.isInteger(r.schema) && r.schema >= 1 &&
  typeof r.campaign === 'string' && Number.isInteger(r.stage) && r.stage >= 1;

const stamp = date => date.toISOString().replace(/[:.]/g, '-');

export function saveCampaign({ home = memoryHome(), group, record, now = () => new Date() }) {
  const file = fileFor(home, group);
  if (!isRecord(record) || record.schema > campaignRecordSchema) throw Error('Not a campaign record Buddy can save');
  mkdirSync(campaignFolder(home), { recursive: true });
  const saved = { schema: campaignFileSchema, game: campaignGame, group, savedAt: now().toISOString(), record };
  writeFileAtomic(file, JSON.stringify(saved, null, 1) + '\n');
  return { file };
}

// 'ok', 'newer' or 'corrupt'.
function check(saved, group) {
  if (!saved || typeof saved !== 'object' || !Number.isInteger(saved.schema)) return 'corrupt';
  if (saved.schema > campaignFileSchema || saved.record?.schema > campaignRecordSchema) return 'newer';
  return saved.game === campaignGame && saved.group === group && isRecord(saved.record) ? 'ok' : 'corrupt';
}

function read(file, group) {
  let parsed;
  try { parsed = JSON.parse(readFileSync(file, 'utf8')); } catch (failure) {
    if (failure?.code === 'ENOENT') return { verdict: 'missing' };
    return { verdict: failure instanceof SyntaxError ? 'corrupt' : 'unreadable', failure };
  }
  return { verdict: check(parsed, group), saved: parsed };
}

// The play group's record, or null when it has none (or its file had to be moved aside).
export function loadCampaign({ home = memoryHome(), group, report = () => {}, now = () => new Date() }) {
  const file = fileFor(home, group);
  const { verdict, saved, failure } = read(file, group);
  if (verdict === 'ok') return saved.record;
  if (verdict === 'missing') return null;
  if (verdict === 'unreadable') {
    report(`Buddy could not read the Imperial Assault campaign for the play group ${group} (${failure?.code ?? failure?.message}), so it left the file as it is.`);
    return null;
  }
  const folder = campaignFolder(home);
  let aside = `${group}.${verdict}-${stamp(now())}.json`;
  for (let n = 2; existsSync(join(folder, aside)); n++) aside = `${group}.${verdict}-${stamp(now())}-${n}.json`;
  try {
    renameSync(file, join(folder, aside));
  } catch (moving) {
    report(`Buddy could not read the Imperial Assault campaign for the play group ${group} and could not move it aside (${moving?.code ?? moving?.message}), so it left the file as it is.`);
    return null;
  }
  report(verdict === 'newer'
    ? `The Imperial Assault campaign for the play group ${group} was written by a newer version of Buddy, so it moved it to ${aside} in ${folder}. Nothing was deleted.`
    : `Buddy could not read the Imperial Assault campaign for the play group ${group}, so it moved it to ${aside} in ${folder}. Nothing was deleted.`);
  return null;
}

// Every play group with a campaign, with where it stands.
export function listCampaigns({ home = memoryHome() } = {}) {
  let names;
  try { names = readdirSync(campaignFolder(home)); } catch { return []; }
  const out = [];
  for (const name of names.sort()) {
    const group = name.endsWith('.json') ? name.slice(0, -5) : null;
    if (!isPlayGroup(group)) continue;
    const { verdict, saved } = read(join(campaignFolder(home), name), group);
    if (verdict !== 'ok') continue;
    const r = saved.record;
    out.push({ group, campaign: r.campaign, stage: r.stage, step: r.step ?? null, winner: r.winner ?? null, savedAt: saved.savedAt ?? null });
  }
  return out;
}

export function forgetCampaign({ home = memoryHome(), group }) {
  const file = fileFor(home, group);
  try { unlinkSync(file); return true; } catch (failure) {
    if (failure?.code === 'ENOENT') return false;
    throw failure;
  }
}
