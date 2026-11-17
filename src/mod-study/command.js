// start-buddy.cmd --study <Workshop ID> (docs/mod-study.md): scans the mod's cached save, asks a desktop assistant or
// a strong local model for the study, and keeps both in the game's memory as a drafted table interaction part.
//   --study <id>                 scan, then study with whichever writer is available (an assistant first)
//   --study <id> --scan-only     scan only, keeping an earlier study if the save has not changed
//   --study-with assistant|local choose the writer
//   --study-file <path>          read this save instead of finding it in Tabletop Simulator's mods folder
//   --study-show <id>            print what Buddy knows about the table
//   --study-forget <id>          remove it, after a typed yes
// With no writer, the scan is still kept, and Buddy says what is missing.
import { existsSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { BrainPort, brainFilePath, defaultBrainPort, readConnection } from '../brain.js';
import { gameFolder, memoryHome as memoryHomePath } from '../game-memory.js';
import {
  describeTableInteraction, forgetTableInteraction, gameForWorkshop, loadTableInteraction, openTableMemory, saveTableInteraction, studyLine,
} from './memory.js';
import { assistantStudyRoute, chooseLocalStudyModel, loadedStudyModels, localStudyRoute, ttsRunning as ttsRunningNow } from './route.js';
import { findCachedSave, isWorkshopId, loadSave, modsFolders, notebookTabs, scanSave } from './scan.js';
import { writeStudy } from './study.js';

export const studyFlags = ['--study', '--study-show', '--study-forget'];
export const isStudyCommand = argv => studyFlags.some(flag => argv.includes(flag));

const alive = pid => {
  try {
    process.kill(pid, 0);
    return true;
  } catch (failure) {
    return failure?.code === 'EPERM';
  }
};

const minutes = ms => {
  const value = Math.round(ms / 60_000);
  return value >= 1 ? `${value} ${value === 1 ? 'minute' : 'minutes'}` : `${Math.max(1, Math.round(ms / 1000))} seconds`;
};

function readAnswer(stdin) {
  return new Promise(resolve => {
    const reader = createInterface({ input: stdin });
    let answered = false;
    reader.once('line', line => {
      answered = true;
      reader.close();
      resolve(line);
    });
    reader.once('close', () => { if (!answered) resolve(''); });
  });
}

const valueAfter = (argv, flag) => {
  const at = argv.indexOf(flag);
  if (at < 0) return undefined;
  const value = argv[at + 1];
  return value === undefined || value.startsWith('--') ? null : value;
};

export async function runStudyCommand({
  argv = process.argv.slice(2), env = process.env, home = memoryHomePath({ env }), log = console.log, error = console.error, stdin = process.stdin,
  folders = modsFolders({ env }), brainFile = brainFilePath({ env }), brainPort = defaultBrainPort, fetchImpl = globalThis.fetch,
  listModels = () => loadedStudyModels({ fetchImpl, lmStudioKey: env.TTS_BUDDY_LM_STUDIO_API_KEY }), ttsRunning = () => ttsRunningNow(),
  waitMs = 120_000, studyTimeoutMs = 15 * 60_000, now = () => new Date(),
} = {}) {
  const flag = studyFlags.find(name => argv.includes(name));
  const workshopId = valueAfter(argv, flag);
  if (!workshopId || !isWorkshopId(workshopId)) {
    error(`Say which mod by its Workshop ID, for example ${flag} 1595192931. The Workshop ID is the number in the mod's Steam Workshop address.`);
    return 1;
  }
  const { game, title } = gameForWorkshop(workshopId);

  if (flag === '--study-show' || flag === '--study-forget') {
    if (!existsSync(gameFolder(home, game))) {
      log(`Buddy knows nothing about the table of Workshop ${workshopId} on this PC yet. Start it with --study ${workshopId} to scan its scripts.`);
      return 0;
    }
    const memory = openTableMemory({ home, workshopId, report: log });
    if (!memory) return 1;
    const entry = loadTableInteraction(memory, workshopId);
    if (!entry) {
      log(`Buddy knows nothing about the table of Workshop ${workshopId} on this PC yet. Start it with --study ${workshopId} to scan its scripts.`);
      return 0;
    }
    if (flag === '--study-show') {
      for (const line of describeTableInteraction(entry)) log(line);
      return 0;
    }
    log(`This removes what Buddy knows about the table of Workshop ${workshopId} (the scan${entry.study ? ' and the study' : ''}) from ${memory.title}'s memory. ` +
      'The rest of that memory stays.');
    log('Type yes to go ahead, or anything else to leave it as it is.');
    if ((await readAnswer(stdin)).trim().toLowerCase() !== 'yes') {
      log('Nothing was changed.');
      return 0;
    }
    forgetTableInteraction(memory, workshopId);
    log(`Buddy forgot the table of Workshop ${workshopId}.`);
    return 0;
  }

  // --study: find and scan the save.
  const given = valueAfter(argv, '--study-file');
  let file = given ?? null;
  if (given === null) {
    error('Give the path of the save after --study-file.');
    return 1;
  }
  if (!file) file = findCachedSave(workshopId, { folders });
  if (!file || !existsSync(file)) {
    error(`Buddy could not find the cached save of Workshop ${workshopId}. Load the mod once in Tabletop Simulator so it is downloaded, ` +
      `or give the save's path with --study-file. Buddy looked in: ${folders.map(folder => folder + '\\Workshop').join('; ')}.`);
    return 1;
  }
  let loaded;
  let scan;
  try {
    loaded = loadSave(file);
    scan = scanSave({ file, workshopId, now, loaded });
  } catch (failure) {
    error(failure.message);
    return 1;
  }
  const memory = openTableMemory({ home, workshopId, saveName: scan.saveName, report: log });
  if (!memory) return 1;
  const s = scan.summary;
  const n = (count, one) => `${count} ${count === 1 ? one : one + 's'}`;
  log(`Buddy scanned ${scan.saveName ?? `Workshop ${workshopId}`} (${file}): ${n(s.scripts, 'script')} on ${n(s.scriptedObjects, 'object')}, ` +
    `${n(s.functions, 'global function')}, ${n(s.buttons, 'button')} (${s.tinyButtons} tiny), ${n(s.colourChecks, 'player colour check')}, ` +
    `${n(s.events, 'event handler')}, ${n(s.xmlHandlers, 'UI handler')} and ${n(s.notebookTabs, 'Notebook tab')}` +
    `${s.privateNotebookTabs ? ` (${s.privateNotebookTabs} private to one colour)` : ''}.`);

  if (argv.includes('--scan-only')) {
    saveTableInteraction(memory, { scan, keepStudy: true, missing: 'Scanned only (--scan-only); no model was asked for the study.', notebook: notebookTabs(loaded.save) });
    const entry = loadTableInteraction(memory, workshopId);
    log(`Buddy kept the scan in ${memory.title}'s memory, drafted. ${entry.study ? 'The study from before still applies to this save.' : `For the study, run --study ${workshopId} without --scan-only.`}`);
    return 0;
  }

  const want = valueAfter(argv, '--study-with') ?? 'auto';
  if (!['auto', 'assistant', 'local'].includes(want)) {
    error('Choose who writes the study: --study-with assistant or --study-with local.');
    return 1;
  }
  const reasons = [];
  let route = null;
  let brain = null;
  try {
    if (want !== 'local') {
      const running = readConnection(brainFile);
      if (running && Number.isInteger(running.pid) && alive(running.pid)) {
        reasons.push('Buddy is already running in another window with its connection for a desktop assistant; stop it first, or study with --study-with local');
      } else {
        try {
          brain = await BrainPort.open({ port: brainPort, file: brainFile });
          brain.setGame(`studying ${scan.saveName ?? `Workshop ${workshopId}`}`);
          log(`Buddy is waiting up to ${minutes(waitMs)} for a desktop assistant on ${brain.url}. Connect it through Buddy's tool helper ` +
            '(docs/desktop-assistants.md) and ask it to call wait_for_decision. It receives the mod\'s scripts in parts, and nothing of yours.');
          const stopAt = Date.now() + waitMs;
          if (await brain.waitForConnection({ stopped: () => Date.now() >= stopAt, everyMs: Math.min(500, Math.max(20, waitMs / 10)) })) {
            route = assistantStudyRoute(brain, { timeoutMs: studyTimeoutMs });
          } else {
            reasons.push(`no desktop assistant connected within ${minutes(waitMs)}`);
          }
        } catch {
          reasons.push('Buddy could not open its connection for a desktop assistant on 127.0.0.1');
        }
      }
    }
    if (!route && want !== 'assistant') {
      if (await ttsRunning()) {
        reasons.push('Tabletop Simulator is running, so Buddy leaves the graphics card to it rather than run a long study on a local model');
      } else {
        let models = [];
        try { models = await listModels(); } catch {}
        const { model, reason } = chooseLocalStudyModel(models);
        if (model) route = localStudyRoute(model, { fetchImpl, lmStudioKey: env.TTS_BUDDY_LM_STUDIO_API_KEY });
        else reasons.push(reason);
      }
    }

    let study = null;
    let missing = null;
    if (route) {
      log(`Buddy is asking the ${route.label} to study the scripts.`);
      try {
        study = await writeStudy({ index: scan, save: loaded.save, ask: route.ask, budget: route.budget, model: { kind: route.kind, label: route.label }, now, report: log });
      } catch (failure) {
        missing = `The ${route.label} did not finish the study: ${failure.message}`;
      }
    } else {
      missing = `No model-written study yet: ${reasons.join('; and ')}.`;
    }
    saveTableInteraction(memory, { scan, study, missing, keepStudy: !study, notebook: notebookTabs(loaded.save) });
    const entry = loadTableInteraction(memory, workshopId);
    if (entry.study && study) {
      log(`Buddy kept the scan and the study in ${title}'s memory, drafted: a person checks it, and it is tried on the table, before Buddy relies on it.`);
    } else {
      log(`Buddy kept the scan in ${title}'s memory, drafted, with no model-written study. ${missing}`);
    }
    log(studyLine(entry));
    log(`To see it: --study-show ${workshopId}.`);
    return 0;
  } finally {
    await brain?.close();
  }
}
