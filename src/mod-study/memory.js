// The table interaction part of a game's memory (docs/mod-study.md, docs/game-memory.md): the mod scan and the
// model-written study, kept together as one learned part per Workshop ID in the game's folder, next to its profile
// and rule sheet. It is always drafted: the scan is exact, but the study is a model's reading of the scripts and is
// trusted only once a person has checked it and it has been played. A reset of the game's learnings removes it like
// any other learned part, and forgetting the game deletes it with the folder.
import { existsSync } from 'node:fs';
import { GameMemory, dayText, gameFolder, isGameId } from '../game-memory.js';
import { knownPacks, packFor } from '../game-packs.js';
import { decisions, studySchema } from './study.js';
import { isWorkshopId, scanSchema } from './scan.js';

export const tableKind = 'table-interaction';
const dataSchema = 1;

// Games Buddy knows by their Workshop ID: the game packs, and Imperial Assault 3D, whose table agent has its own
// profile (tts/imperial-assault/profile.lua) but no pack yet.
const workshopGames = {
  ...Object.fromEntries(Object.values(knownPacks).filter(pack => pack.workshopId).map(pack => [pack.workshopId, { game: pack.game, title: pack.title }])),
  1595192931: { game: 'imperial-assault', title: 'Imperial Assault' },
};

// The game a Workshop ID belongs to. A mod Buddy has no game for gets a memory of its own, workshop-<id>.
export function gameForWorkshop(workshopId, { saveName } = {}) {
  if (!isWorkshopId(workshopId)) throw Error('A Workshop ID is a number, such as 1595192931.');
  const known = workshopGames[workshopId];
  if (known) return { ...known };
  const title = typeof saveName === 'string' && saveName.trim() ? saveName.trim().slice(0, 100) : `Workshop ${workshopId}`;
  return { game: `workshop-${workshopId}`, title };
}

export const tablePartId = workshopId => `table-${workshopId}`;

export function openTableMemory({ home, workshopId, saveName, report }) {
  const { game, title } = gameForWorkshop(workshopId, { saveName });
  return GameMemory.open({ home, pack: packFor(game, knownPacks[game]?.title ?? title), report });
}

const counts = scan => {
  const summary = scan.summary ?? {};
  return `${summary.scripts ?? 0} scripts, ${summary.buttons ?? 0} buttons`;
};

// Saves the scan, with the study or what is missing instead. keepStudy keeps the study already saved when the save
// file is the same one it was written from.
export function saveTableInteraction(memory, { scan, study = null, missing = null, keepStudy = false, notebook = null }) {
  if (!scan || scan.schema !== scanSchema || !isWorkshopId(scan.workshopId)) throw Error('Not a mod scan Buddy can keep');
  let kept = study;
  let why = missing;
  if (!kept && keepStudy) {
    const before = loadTableInteraction(memory, scan.workshopId);
    if (before?.study && before.scan?.source?.sha256 && before.scan.source.sha256 === scan.source?.sha256) {
      kept = before.study;
      why = null;
    } else if (before?.study) {
      why = 'The cached save has changed since the study was written, so the old study was set aside. Run the study again.';
    }
  }
  const scanned = dayText(scan.scannedAt);
  const studied = kept
    ? ` Study written by the ${kept.model?.label ?? 'model'} on ${dayText(kept.writtenAt)}; not yet checked by a person.`
    : ' No study yet.';
  const basis = `Scanned from the cached save of Workshop ${scan.workshopId} on ${scanned} (${counts(scan)}).${studied}`;
  return memory.save({
    id: tablePartId(scan.workshopId), kind: tableKind, title: `Table interaction (Workshop ${scan.workshopId})`, trust: 'drafted',
    basis: basis.slice(0, 400),
    // The Notebook's text is the mod author's work: it stays here, on this PC, and is never copied into Git.
    data: { schema: dataSchema, workshopId: scan.workshopId, saveName: scan.saveName ?? null, scan, study: kept, missing: kept ? null : why, notebook: cleanTabs(notebook) },
  });
}

const cleanTabs = tabs => (Array.isArray(tabs)
  ? tabs.filter(tab => tab && typeof tab.body === 'string').map(tab => ({
    title: String(tab.title ?? '').slice(0, 80), colour: String(tab.colour ?? 'Grey').slice(0, 20), private: tab.private === true, body: tab.body.slice(0, 100_000),
  }))
  : []);

// The table interaction for a Workshop ID in an open memory, or null if there is none or it can't be read.
export function loadTableInteraction(memory, workshopId) {
  if (!memory || !isWorkshopId(workshopId)) return null;
  const part = memory.part(tablePartId(workshopId));
  if (!part || part.kind !== tableKind) return null;
  const data = memory.read(part.id);
  if (data?.schema !== dataSchema || data.workshopId !== workshopId || data.scan?.schema !== scanSchema) return null;
  const study = data.study?.schema === studySchema && Array.isArray(data.study.features) ? data.study : null;
  return {
    part, trust: part.trust, workshopId, game: memory.index.game, title: memory.title, saveName: data.saveName, scan: data.scan, study,
    missing: data.missing ?? null, notebook: cleanTabs(data.notebook),
  };
}

// The same, without opening (and so creating) a folder that is not there yet.
export function readTableInteraction({ home, workshopId }) {
  if (!isWorkshopId(workshopId)) return null;
  const { game } = gameForWorkshop(workshopId);
  if (!isGameId(game) || !existsSync(gameFolder(home, game))) return null;
  return loadTableInteraction(openTableMemory({ home, workshopId }), workshopId);
}

// Every table interaction kept for a game.
export function tableInteractionsOf(memory) {
  if (!memory) return [];
  return memory.parts.filter(part => part.kind === tableKind).map(part => loadTableInteraction(memory, part.id.slice('table-'.length))).filter(Boolean);
}

export function forgetTableInteraction(memory, workshopId) {
  return memory.forgetPart(tablePartId(workshopId));
}

// Helpers for the table agents: a feature by name, the play flow and the checklist.
export function featureFor(entry, name) {
  const wanted = String(name ?? '').toLowerCase();
  return entry?.study?.features.find(feature => feature.name.toLowerCase() === wanted) ?? null;
}
export const flowOf = entry => entry?.study?.playFlow ?? [];
// The Notebook tabs a seat may read: the public ones, and that colour's own. A colour-private tab, such as the
// games master's notes for Black, never reaches another seat's view.
export const notebookFor = (entry, colour) => (entry?.notebook ?? []).filter(tab => !tab.private || (colour && tab.colour === colour));
// The study's reading of the Notebook for a seat: the public guidance, and that colour's private guidance.
export const guidanceFor = (entry, colour) => [...(entry?.study?.notebook ?? []), ...((colour && entry?.study?.privateNotes?.[colour]) || [])];
export const checklistOf = entry => entry?.study?.checklist ?? [];

const decisionCounts = study => Object.fromEntries(decisions.map(decision => [decision, (study?.features ?? []).filter(f => f.decision === decision).length]));
const plural = (count, one, many = one + 's') => `${count} ${count === 1 ? one : many}`;

// One line for the Buddy window's status and the settings page's status.
export function studyLine(entry) {
  if (!entry) return 'Study: none yet for this table. Start Buddy with --study <Workshop ID> to scan its scripts.';
  const scan = `scanned ${dayText(entry.scan.scannedAt)}`;
  if (!entry.study) return `Study: ${scan}, ${counts(entry.scan)}; no model-written study yet (${entry.trust}).`;
  const d = decisionCounts(entry.study);
  return `Study: ${scan}; ${plural(entry.study.features.length, 'feature')} (${d.use} use, ${d.wrap} wrap, ${d.own} own), ` +
    `${plural(entry.study.playFlow.length, 'step')}, ${entry.trust}.`;
}

// What --study-show prints.
export function describeTableInteraction(entry) {
  const scan = entry.scan;
  const summary = scan.summary ?? {};
  const lines = [
    `What Buddy knows about the table ${entry.saveName ?? scan.saveName ?? ''} (Workshop ${entry.workshopId}), kept in ${entry.title}'s memory, ${entry.trust}:`,
    `Scan, ${dayText(scan.scannedAt)}: ${plural(summary.scripts ?? 0, 'script')} on ${plural(summary.scriptedObjects ?? 0, 'object')}, ` +
      `${plural(summary.functions ?? 0, 'global function')}, ${plural(summary.buttons ?? 0, 'button')} (${summary.tinyButtons ?? 0} tiny), ` +
      `${plural(summary.colourChecks ?? 0, 'player colour check')}, ${plural(summary.events ?? 0, 'event handler')}, ${plural(summary.xmlHandlers ?? 0, 'UI handler')}.`,
  ];
  if (!entry.study) {
    lines.push(`No model-written study yet. ${entry.missing ?? ''}`.trim());
  } else {
    const d = decisionCounts(entry.study);
    lines.push(`Study by the ${entry.study.model.label}, ${dayText(entry.study.writtenAt)}: ${plural(entry.study.features.length, 'feature')} ` +
      `(${d.use} use, ${d.wrap} wrap, ${d.own} own), ${plural(entry.study.playFlow.length, 'step')} of play and ${plural(entry.study.checklist.length, 'check')}.`);
    for (const feature of entry.study.features) lines.push(`  ${feature.decision.toUpperCase()} ${feature.name}: ${feature.does}${feature.control ? ` (${feature.control})` : ''}`);
    lines.push('Play flow:');
    for (const step of entry.study.playFlow) {
      lines.push(`  ${step.step}. ${step.who}: ${step.control ? step.control + '. ' : ''}${step.modDoes}${step.oddities.length ? ` Oddities: ${step.oddities.join('; ')}.` : ''}`);
    }
    const notes = entry.study.notebook ?? [];
    if (notes.length) {
      lines.push("The mod author's Notebook, as the study reads it (public tabs only):");
      for (const n of notes) lines.push(`  ${n.tab}: ${n.says} Scripts: ${n.scripts}.${n.changesPlay ? ` Changes play: ${n.how || 'yes'}` : ''}`);
    }
    lines.push('Checklist:');
    for (const check of entry.study.checklist) {
      lines.push(`  ${check.n}. After step ${check.afterStep}: ${check.tableHas}${check.modHasDone ? ` The mod has ${check.modHasDone.replace(/^the mod has /i, '')}` : ''}` +
        `${check.buddyPressed ? ` Buddy pressed: ${check.buddyPressed}` : ''}`);
    }
  }
  const hidden = (entry.notebook ?? []).filter(tab => tab.private);
  const publicTabs = (entry.notebook ?? []).filter(tab => !tab.private);
  if (entry.notebook?.length) {
    lines.push(`Notebook kept on this PC: ${plural(publicTabs.length, 'public tab')}` +
      `${hidden.length ? `, and ${plural(hidden.length, 'private tab')} kept for ${[...new Set(hidden.map(tab => tab.colour))].join(' and ')} only` : ''}.`);
  }
  lines.push('A drafted study is checked by a person, and on the table, before Buddy relies on it.',
    `To study it again, start Buddy with --study ${entry.workshopId}. To forget it, --study-forget ${entry.workshopId}.`);
  return lines;
}

// What the settings page shows: a summary, never the whole scan.
export function tableInteractionView(entry) {
  const summary = entry.scan.summary ?? {};
  return {
    workshopId: entry.workshopId, game: entry.game, saveName: entry.saveName ?? entry.scan.saveName ?? null, trust: entry.trust,
    scannedAt: entry.scan.scannedAt,
    scan: {
      scripts: summary.scripts ?? 0, buttons: summary.buttons ?? 0, tinyButtons: summary.tinyButtons ?? 0, colourChecks: summary.colourChecks ?? 0,
      events: summary.events ?? 0, xmlHandlers: summary.xmlHandlers ?? 0,
    },
    study: entry.study ? { writtenAt: entry.study.writtenAt, model: entry.study.model.label, features: entry.study.features.length, checks: entry.study.checklist.length } : null,
    missing: entry.study ? null : entry.missing,
    decisions: decisionCounts(entry.study),
    features: (entry.study?.features ?? []).slice(0, 80).map(f => ({ name: f.name, decision: f.decision, control: f.control })),
    steps: (entry.study?.playFlow ?? []).map(step => ({ step: step.step, who: step.who, control: step.control, oddities: step.oddities })),
    // Public Notebook guidance only; a private tab shows as a count, never its title or words.
    notebook: {
      tabs: (entry.notebook ?? []).filter(tab => !tab.private).map(tab => tab.title),
      privateTabs: (entry.notebook ?? []).filter(tab => tab.private).length,
      guidance: (entry.study?.notebook ?? []).map(n => ({ tab: n.tab, scripts: n.scripts, changesPlay: n.changesPlay, how: n.how })),
    },
    line: studyLine(entry),
  };
}
