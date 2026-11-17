// The model-written study (docs/mod-study.md, How Buddy makes it, step 2). A capable model reads the mod's scripts
// through the scan and writes three parts in a fixed JSON shape: the feature map (use, wrap or own), the play flow,
// step by step with its oddities, and a numbered checklist. The scripts are sent in chunks that fit the model: each
// chunk asks for the features in its sections, then one last question asks for the flow and the checklist from the
// whole feature map. Every reply is checked against the shape; a bad one is asked again once, with the problem.
// What is kept is the model's own words, cut to fixed lengths: never the mod's code.
import { lexLua, notebookTabs, scriptId, walkObjects } from './scan.js';

export const studySchema = 1;
export const decisions = ['use', 'wrap', 'own'];
// A small object script goes to the model whole.
const wholeScriptUnder = 6000;
const maxFeaturesPerReply = 300;
const maxFeatures = 600;
const maxSteps = 80;
const maxChecks = 120;
const maxNotes = 80;
// Public Notebook text up to this long goes to every feature question; longer, only to the first.
const notebookEverywhere = 8000;
export const notebookVerdicts = ['agrees', 'disagrees', 'not in scripts'];

// ---------------------------------------------------------------------------------------------------------------
// The script sections the study reads

const ownerLabel = script => {
  if (script.id === 'global') return 'Global';
  const first = script.owners[0] ?? {};
  const name = first.nickname || first.name || 'object';
  const others = script.owners.length - 1;
  return `${name} (${first.guid ?? 'no GUID'})${others ? `, and ${others} other ${others === 1 ? 'object' : 'objects'} with the same script` : ''}`;
};

// The source of every script in the index, by its id.
function sources(save) {
  const found = new Map();
  if (typeof save.LuaScript === 'string' && save.LuaScript.trim()) found.set('global', save.LuaScript);
  for (const { object } of walkObjects(save.ObjectStates)) {
    if (typeof object.LuaScript === 'string' && object.LuaScript.trim()) {
      const id = scriptId(object.LuaScript);
      if (!found.has(id)) found.set(id, object.LuaScript);
    }
  }
  return found;
}

// A handler named in XML or a call: 'Global/clearmap', '78932d/Done' or 'removeDie(D1)' all name one function.
const handlerName = value => String(value).replace(/\(.*$/, '').replace(/^.*\//, '').trim();

// The names the scan says a control, a handler or a call reaches.
function wantedNames(index) {
  const names = new Set();
  for (const script of index.scripts) {
    for (const button of script.buttons) if (button.click && button.click !== 'Null' && button.click !== '…') names.add(button.click);
    for (const call of script.calls) if (call.name) names.add(call.name);
  }
  for (const entry of index.xml) for (const element of entry.handlers) for (const value of Object.values(element.handlers)) names.add(handlerName(value));
  return names;
}

// The sections the study reads, in index order: for each script, the functions behind its controls, handlers and
// events, and the functions they call in the same script. A small object script goes in whole.
export function studySections({ index, save }) {
  const texts = sources(save);
  const wanted = wantedNames(index);
  const sections = [];
  for (const script of index.scripts) {
    const source = texts.get(script.id);
    if (!source) continue;
    const lines = source.split('\n');
    const label = ownerLabel(script);
    if (script.id !== 'global' && source.length < wholeScriptUnder) {
      sections.push({ script: script.id, title: `${label}, whole script`, from: 1, to: lines.length, text: source });
      continue;
    }
    const events = new Set(script.events.map(event => event.name));
    const byName = new Map(script.functions.map(f => [f.name, f]));
    const chosen = new Map();
    for (const f of script.functions) if (wanted.has(f.name) || events.has(f.name)) chosen.set(f.name, f);
    // One level of callees: names in a chosen function's body that are functions of this script.
    for (const f of [...chosen.values()]) {
      const body = lines.slice(f.line - 1, f.endLine).join('\n');
      for (const token of lexLua(body)) {
        if (token.type === 'name' && byName.has(token.value) && !chosen.has(token.value)) chosen.set(token.value, byName.get(token.value));
      }
    }
    for (const f of [...chosen.values()].sort((a, b) => a.line - b.line)) {
      sections.push({ script: script.id, title: `${label}, lines ${f.line} to ${f.endLine}: ${f.name}`, from: f.line, to: f.endLine, text: lines.slice(f.line - 1, f.endLine).join('\n') });
    }
  }
  return sections;
}

// ---------------------------------------------------------------------------------------------------------------
// The prompts

const size = button => (button.width === null && button.height === null ? '' : ` (${button.width ?? '?'} by ${button.height ?? '?'}${button.tiny ? ', tiny' : ''}${button.labelOnly ? ', a label, not clickable' : ''})`);

// What the scan found in one script, as short lines with no code.
function digest(script, { limit = 60 } = {}) {
  const lines = [`Script: ${ownerLabel(script)}, ${script.lines} lines.`];
  const buttons = script.buttons.filter(button => !button.labelOnly);
  if (buttons.length) {
    lines.push('Buttons: ' + buttons.slice(0, limit).map(button => `"${button.label ?? '?'}" runs ${button.click ?? '?'}${size(button)}${button.fn ? ` [made in ${button.fn}]` : ''}`).join('; ') +
      (buttons.length > limit ? `; and ${buttons.length - limit} more` : '') + '.');
  }
  if (script.colourChecks.length) {
    lines.push('Player colour checks: ' + script.colourChecks.slice(0, limit).map(check => `${check.fn ?? 'top level'}: ${check.subject} ${check.op} ${check.colour}`).join('; ') + '.');
  }
  if (script.events.length) lines.push('Event handlers: ' + script.events.map(event => event.name).join(', ') + '.');
  const calls = script.calls.filter(call => call.kind !== 'setPositionSmooth');
  if (calls.length) {
    lines.push('Calls that change the table: ' + calls.slice(0, limit).map(call => `${call.fn ?? 'top level'}: ${call.kind}${call.name ? ' ' + call.name : ''}${call.count > 1 ? ` x${call.count}` : ''}`).join('; ') + '.');
  }
  return lines.join('\n');
}

function xmlDigest(index, { limit = 80 } = {}) {
  return index.xml.map(entry => {
    const owner = entry.owner === 'global' ? 'Global UI' : `UI on ${entry.nickname ?? ''} (${entry.owner})`;
    const handlers = entry.handlers.slice(0, limit).map(element => `${element.tag}${element.id ? ' ' + element.id : ''}${element.count > 1 ? ` x${element.count}` : ''}: ` +
      Object.entries(element.handlers).map(([name, value]) => `${name} ${value}`).join(', '));
    return `${owner}: ${handlers.join('; ')}${entry.handlers.length > limit ? `; and ${entry.handlers.length - limit} more` : ''}.`;
  }).join('\n');
}

const decisionWords = 'decision is one of "use" (Buddy calls the mod\'s feature and trusts it), "wrap" (Buddy calls it, then checks the result ' +
  'or works round a known trap) or "own" (Buddy does it itself, because the mod has nothing for it or gets the rules wrong)';

// The Notebook as the model reads it: each tab's title and the author's text.
const notebookText = (tabs, max = Infinity) => {
  const text = tabs.map(tab => `[${tab.title}]\n${tab.body.trim()}`).join('\n\n');
  return text.length > max ? text.slice(0, max) + '\n[The rest of the Notebook is left out here.]' : text;
};

const notebookShape = '"notebook":[{"tab":"the tab title","says":"what the author tells players, in your words","scripts":"agrees",' +
  '"changesPlay":true,"how":"how it should change what Buddy does, or empty"}]';
const notebookWords = 'For each piece of the author\'s guidance in the Notebook, scripts is one of "agrees" (the scripts do what it says), ' +
  '"disagrees" (the scripts do something else; say what in how) or "not in scripts" (nothing scripted does it, so players or Buddy do it ' +
  'by hand), and changesPlay says whether it should change how Buddy plays.';

const featureShape = '{"features":[{"name":"short name","control":"the button, UI element or event that starts it, and where it is",' +
  '"colour":"the player colour it expects or refuses, or any","does":"what it does to the table","reads":"what it reads",' +
  '"writes":"what it changes or destroys","call":"how a script can call it safely, with its arguments","traps":["each trap or oddity"],' +
  '"decision":"use","why":"why that decision"}]}';

const flowShape = '{"playFlow":[{"step":1,"who":"which seat or role acts","control":"what they press or do","modDoes":"what the mod does",' +
  '"tableAfter":"what the table looks like afterwards","byHand":"what players tidy or decide by hand","oddities":["tiny or colour-only ' +
  'buttons, irreversible actions, waits, double presses"]}],"checklist":[{"n":1,"afterStep":1,"tableHas":"what is on the table",' +
  '"modHasDone":"what the mod has done","buddyPressed":"what Buddy must have pressed"}]}';

const rules = 'Write in plain British English, in your own words. Do not copy the mod\'s code: name its handlers, GUIDs and labels, but never ' +
  'quote its script. Keep each text short: one or two sentences. Answer with JSON only, nothing before or after it.';

// The feature questions, one per chunk of sections, each within about budget characters.
export function studyChunks({ index, save, budget = 60_000 }) {
  const sections = studySections({ index, save });
  // The author's public notes, as a source beside the scripts. Never a colour-private tab.
  const publicNotes = notebookText(notebookTabs(save).filter(tab => !tab.private));
  const notesEverywhere = publicNotes.length <= notebookEverywhere;
  const byScript = new Map(index.scripts.map(script => [script.id, script]));
  const groups = [];
  let current = [];
  let used = 0;
  // About 1,500 characters of instructions and shape, plus the scan's digest, go round the sections.
  const digestRoom = Math.min(2000, Math.floor(budget / 5));
  const notesRoom = publicNotes ? Math.min(publicNotes.length + 200, Math.floor(budget / 3)) : 0;
  const room = Math.max(300, budget - 1500 - digestRoom - (notesEverywhere ? notesRoom : 0));
  const flush = () => {
    if (current.length) groups.push(current);
    current = [];
    used = 0;
  };
  for (const section of sections) {
    // A section longer than a whole chunk is cut into pieces by lines.
    const pieces = [];
    if (section.text.length > room) {
      const lines = section.text.split('\n');
      let start = 0;
      while (start < lines.length) {
        let end = start;
        let length = 0;
        while (end < lines.length && (length + lines[end].length + 1 <= room || end === start)) length += lines[end++].length + 1;
        pieces.push({ ...section, title: `${section.title} (lines ${section.from + start} to ${section.from + end - 1})`, text: lines.slice(start, end).join('\n') });
        start = end;
      }
    } else {
      pieces.push(section);
    }
    for (const piece of pieces) {
      const cost = piece.text.length + piece.title.length + 20;
      if (used + cost > room) flush();
      current.push(piece);
      used += cost;
    }
  }
  flush();
  if (!groups.length) groups.push([]);
  return groups.map((group, at) => {
    const scripts = [...new Set(group.map(section => section.script))].map(id => byScript.get(id)).filter(Boolean);
    const found = scripts.map(script => digest(script, { limit: 30 })).join('\n');
    const ui = at === 0 && index.xml.length ? `\n${xmlDigest(index, { limit: 40 })}` : '';
    const prompt = [
      `You are studying the scripts of the Tabletop Simulator Workshop mod "${index.saveName ?? index.workshopId}" (Workshop ID ${index.workshopId ?? 'unknown'}), ` +
        `so that Buddy, a computer player, can play through the mod's own controls in the order a group uses them. This is part ${at + 1} of ${groups.length}.`,
      'Buddy\'s scan of these scripts found:',
      (found + ui).slice(0, digestRoom),
      ...(publicNotes && (notesEverywhere || at === 0)
        ? ["The mod author's Notebook, the guidance players see in the game. Use it to understand the scripts, but describe what the scripts do:",
          notebookText(notebookTabs(save).filter(tab => !tab.private), notesRoom)]
        : []),
      'The script sections:',
      ...group.map(section => `--- ${section.title}\n${section.text}`),
      '---',
      `List every scripted feature these sections give the players: what it does, the control that starts it, the colour it expects, ` +
        `what it reads and changes, how a script can call it safely, and its traps. The ${decisionWords}.`,
      rules,
      `The shape: ${featureShape}`,
    ].join('\n');
    return { part: at + 1, of: groups.length, prompt, sections: group.map(section => section.title) };
  });
}

// The last question: the play flow and the checklist, from the whole feature map and the scan.
export function flowPrompt({ index, features, notebook = [], budget = 60_000 }) {
  const notes = notebook.filter(tab => !tab.private);
  const map = JSON.stringify(features.map(f => ({ name: f.name, control: f.control, colour: f.colour, does: f.does, decision: f.decision, traps: f.traps })));
  const scan = [index.scripts.map(script => digest(script, { limit: 20 })).join('\n'), xmlDigest(index, { limit: 30 })].filter(Boolean).join('\n');
  const room = Math.max(2000, budget - map.length - 3000);
  return [
    `You studied the scripts of the Tabletop Simulator Workshop mod "${index.saveName ?? index.workshopId}" (Workshop ID ${index.workshopId ?? 'unknown'}) ` +
      'for Buddy, a computer player. Here is the feature map you wrote:',
    map,
    'And what Buddy\'s scan found in the scripts:',
    scan.slice(0, room),
    ...(notes.length ? ["The mod author's Notebook, which every player can read:", notebookText(notes, Math.floor(budget / 3))] : []),
    'Now write the play flow: step by step, from loading the table to the start of the second game or mission. For each step say who acts, ' +
      'the control, what the mod does, what the table looks like afterwards, what players tidy or decide by hand, and the oddities, such as tiny ' +
      'or colour-only buttons, irreversible actions, waits and double presses. Then a numbered checklist: after step N the table has X, the mod ' +
      'has done Y, and Buddy must have pressed Z. Number the steps from 1 in order, and give each check the step it follows.',
    ...(notes.length ? [`Then go through the Notebook. ${notebookWords}`] : []),
    rules,
    `The shape: ${notes.length ? flowShape.replace(/\}$/, `,${notebookShape}}`) : flowShape}`,
  ].join('\n');
}

// A question about the Notebook tabs private to one colour, such as a games master's notes for Black. Its answer is
// kept for that colour alone, so these words never reach the feature map, the play flow or another seat.
export function privatePrompt({ index, features, colour, tabs, budget = 60_000 }) {
  const map = JSON.stringify(features.map(f => ({ name: f.name, control: f.control, decision: f.decision })));
  return [
    `You studied the scripts of the Tabletop Simulator Workshop mod "${index.saveName ?? index.workshopId}" for Buddy, a computer player. ` +
      `The mod's Notebook also has tabs that show only to the ${colour} seat. What you write here is kept for that seat only, never shown to another.`,
    'The feature map you wrote:',
    map.slice(0, Math.floor(budget / 2)),
    `The ${colour} seat's private Notebook tabs:`,
    notebookText(tabs, Math.floor(budget / 3)),
    notebookWords,
    rules,
    `The shape: {${notebookShape}}`,
  ].join('\n');
}

// ---------------------------------------------------------------------------------------------------------------
// Reading and checking the replies

// The JSON object in a reply, with or without a code fence or a line around it.
export function parseJsonAnswer(text) {
  const raw = String(text ?? '');
  const fenced = /```(?:json)?\s*([\s\S]*?)```/i.exec(raw)?.[1];
  const candidate = fenced ?? raw;
  const start = candidate.indexOf('{');
  const end = candidate.lastIndexOf('}');
  if (start < 0 || end <= start) throw Error('The reply had no JSON object in it.');
  try {
    return JSON.parse(candidate.slice(start, end + 1));
  } catch {
    throw Error('The reply was not valid JSON.');
  }
}

const clean = value => String(value).replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/[ \t]+/g, ' ').trim();

function text(entry, field, max, { required = false, where }) {
  const value = entry[field];
  if (value === undefined || value === null || value === '') {
    if (required) throw Error(`${where}: ${field} is missing.`);
    return '';
  }
  if (typeof value !== 'string' && typeof value !== 'number') throw Error(`${where}: ${field} must be text.`);
  const plain = clean(value);
  if (required && !plain) throw Error(`${where}: ${field} is missing.`);
  if (plain.length > max) throw Error(`${where}: ${field} is longer than ${max} characters.`);
  return plain;
}

function list(entry, field, { where, items = 12, max = 300 }) {
  const value = entry[field];
  if (value === undefined || value === null) return [];
  if (!Array.isArray(value)) throw Error(`${where}: ${field} must be a list of short texts.`);
  if (value.length > items) throw Error(`${where}: ${field} has more than ${items} entries.`);
  return value.map((item, at) => text({ item }, 'item', max, { required: true, where: `${where}, ${field} ${at + 1}` }));
}

const whole = (entry, field, where) => {
  const value = entry[field];
  if (!Number.isInteger(value) || value < 1) throw Error(`${where}: ${field} must be a whole number from 1.`);
  return value;
};

const isObject = value => value && typeof value === 'object' && !Array.isArray(value);

export function checkFeatures(reply) {
  if (!isObject(reply) || !Array.isArray(reply.features)) throw Error('The reply needs a features list.');
  if (reply.features.length > maxFeaturesPerReply) throw Error(`The features list has more than ${maxFeaturesPerReply} entries.`);
  const features = reply.features.map((entry, at) => {
    const where = `Feature ${at + 1}`;
    if (!isObject(entry)) throw Error(`${where} is not an object.`);
    const decision = String(entry.decision ?? '').trim().toLowerCase();
    if (!decisions.includes(decision)) throw Error(`${where}: decision must be use, wrap or own.`);
    return {
      name: text(entry, 'name', 80, { required: true, where }),
      control: text(entry, 'control', 200, { where }),
      colour: text(entry, 'colour', 60, { where }),
      does: text(entry, 'does', 600, { required: true, where }),
      reads: text(entry, 'reads', 400, { where }),
      writes: text(entry, 'writes', 400, { where }),
      call: text(entry, 'call', 300, { where }),
      traps: list(entry, 'traps', { where }),
      decision,
      why: text(entry, 'why', 400, { where }),
    };
  });
  return { features };
}

export function checkNotebook(reply) {
  if (!isObject(reply) || !Array.isArray(reply.notebook)) throw Error('The reply needs a notebook list.');
  if (reply.notebook.length > maxNotes) throw Error(`The notebook list has more than ${maxNotes} entries.`);
  const notebook = reply.notebook.map((entry, at) => {
    const where = `Notebook entry ${at + 1}`;
    if (!isObject(entry)) throw Error(`${where} is not an object.`);
    const scripts = String(entry.scripts ?? '').trim().toLowerCase();
    if (!notebookVerdicts.includes(scripts)) throw Error(`${where}: scripts must be agrees, disagrees or not in scripts.`);
    if (typeof entry.changesPlay !== 'boolean') throw Error(`${where}: changesPlay must be true or false.`);
    return {
      tab: text(entry, 'tab', 80, { required: true, where }),
      says: text(entry, 'says', 600, { required: true, where }),
      scripts, changesPlay: entry.changesPlay,
      how: text(entry, 'how', 400, { where }),
    };
  });
  return { notebook };
}

export function checkFlow(reply, { notebook = false } = {}) {
  if (!isObject(reply) || !Array.isArray(reply.playFlow) || !reply.playFlow.length) throw Error('The reply needs a playFlow list with at least one step.');
  if (!Array.isArray(reply.checklist)) throw Error('The reply needs a checklist list.');
  if (reply.playFlow.length > maxSteps) throw Error(`The playFlow has more than ${maxSteps} steps.`);
  if (reply.checklist.length > maxChecks) throw Error(`The checklist has more than ${maxChecks} entries.`);
  const playFlow = reply.playFlow.map((entry, at) => {
    const where = `Step ${at + 1}`;
    if (!isObject(entry)) throw Error(`${where} is not an object.`);
    const number = whole(entry, 'step', where);
    if (number !== at + 1) throw Error(`${where}: the steps must be numbered 1, 2, 3 in order.`);
    return {
      step: number,
      who: text(entry, 'who', 80, { required: true, where }),
      control: text(entry, 'control', 200, { where }),
      modDoes: text(entry, 'modDoes', 600, { required: true, where }),
      tableAfter: text(entry, 'tableAfter', 400, { where }),
      byHand: text(entry, 'byHand', 400, { where }),
      oddities: list(entry, 'oddities', { where }),
    };
  });
  const checklist = reply.checklist.map((entry, at) => {
    const where = `Check ${at + 1}`;
    if (!isObject(entry)) throw Error(`${where} is not an object.`);
    const n = whole(entry, 'n', where);
    if (n !== at + 1) throw Error(`${where}: the checks must be numbered 1, 2, 3 in order.`);
    const afterStep = whole(entry, 'afterStep', where);
    if (afterStep > playFlow.length) throw Error(`${where}: afterStep ${afterStep} is not a step of the play flow.`);
    return {
      n, afterStep,
      tableHas: text(entry, 'tableHas', 400, { required: true, where }),
      modHasDone: text(entry, 'modHasDone', 400, { where }),
      buddyPressed: text(entry, 'buddyPressed', 300, { where }),
    };
  });
  if (notebook || reply.notebook !== undefined) return { playFlow, checklist, ...checkNotebook(reply) };
  return { playFlow, checklist };
}

// ---------------------------------------------------------------------------------------------------------------
// Running the study

// Asks one question, checks the reply, and asks again once with the problem if it is not right.
async function askChecked(ask, prompt, check, meta) {
  let problem = null;
  for (let attempt = 1; attempt <= 2; attempt++) {
    const question = problem
      ? `${prompt}\n\nYour last answer could not be used: ${problem} Answer again, with JSON only, in exactly the shape above.`
      : prompt;
    const reply = await ask(question, { ...meta, attempt });
    try {
      return check(parseJsonAnswer(reply));
    } catch (failure) {
      problem = failure.message;
    }
  }
  throw Error(`The study stopped at ${meta.stage === 'flow' ? 'the play flow' : `part ${meta.part} of ${meta.of}`}: ${problem}`);
}

// Writes the study. ask(prompt, { stage, part, of, attempt }) resolves to the model's reply text.
export async function writeStudy({ index, save, ask, budget = 60_000, model, now = () => new Date(), report = () => {} }) {
  const chunks = studyChunks({ index, save, budget });
  const features = [];
  const seen = new Set();
  for (const chunk of chunks) {
    report(`Buddy is asking the ${model?.label ?? 'model'} about part ${chunk.part} of ${chunk.of} of the scripts.`);
    const { features: found } = await askChecked(ask, chunk.prompt, checkFeatures, { stage: 'features', part: chunk.part, of: chunk.of });
    for (const feature of found) {
      const key = feature.name.toLowerCase();
      if (seen.has(key) || features.length >= maxFeatures) continue;
      seen.add(key);
      features.push(feature);
    }
  }
  const tabs = notebookTabs(save);
  const publicTabs = tabs.filter(tab => !tab.private);
  const colours = [...new Set(tabs.filter(tab => tab.private).map(tab => tab.colour))];
  const total = chunks.length + 1 + colours.length;
  report(`Buddy is asking the ${model?.label ?? 'model'} for the play flow and the checklist${publicTabs.length ? ', and about the Notebook' : ''}.`);
  const { playFlow, checklist, notebook = [] } = await askChecked(ask, flowPrompt({ index, features, notebook: publicTabs, budget }),
    reply => checkFlow(reply, { notebook: publicTabs.length > 0 }), { stage: 'flow', part: chunks.length + 1, of: total });
  const privateNotes = {};
  for (const [at, colour] of colours.entries()) {
    report(`Buddy is asking the ${model?.label ?? 'model'} about the Notebook tabs only ${colour} can see.`);
    const prompt = privatePrompt({ index, features, colour, tabs: tabs.filter(tab => tab.colour === colour), budget });
    privateNotes[colour] = (await askChecked(ask, prompt, checkNotebook, { stage: 'private', colour, part: chunks.length + 2 + at, of: total })).notebook;
  }
  return {
    schema: studySchema, workshopId: index.workshopId, saveName: index.saveName, scannedAt: index.scannedAt,
    writtenAt: now().toISOString(), model: { kind: model?.kind ?? 'unknown', label: model?.label ?? 'unknown' }, chunks: chunks.length,
    features, playFlow, checklist, notebook, privateNotes,
  };
}
