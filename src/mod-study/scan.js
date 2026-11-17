// The deterministic mod scan (docs/mod-study.md, How Buddy makes it, step 1). Given a Workshop ID, Buddy reads the
// mod's cached save from Tabletop Simulator's mods folder and lists, with no model: every Lua script (global and per
// object), every button, player-colour checks, XML UI elements with handlers, event handlers, the calls that change
// the table, and the global function names. The index holds names, GUIDs, line numbers and short labels only: never
// the mod's code. Lua is read with a small lexer that knows strings, comments and long brackets, then simple token
// patterns; it needs no full parser. Node built-ins only.
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, posix, win32 } from 'node:path';

export const scanSchema = 1;
const labelMax = 60;
const nameMax = 80;
// A clickable area under this many units across, in either direction, is easy to miss with the mouse.
export const tinyUnder = 50;

export const isWorkshopId = id => typeof id === 'string' && /^\d{1,20}$/.test(id);

// ---------------------------------------------------------------------------------------------------------------
// Finding the cached save

// The Documents folder Windows really uses (it may be moved, for example into OneDrive), read from the registry.
function windowsDocuments(env) {
  try {
    const text = execFileSync('reg.exe', ['query', 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\User Shell Folders', '/v', 'Personal'],
      { encoding: 'utf8', windowsHide: true, timeout: 5000, stdio: ['ignore', 'pipe', 'ignore'] });
    const raw = /Personal\s+REG_\w+\s+(.+)/.exec(text)?.[1]?.trim();
    return raw ? raw.replace(/%([^%]+)%/g, (whole, name) => env[name] ?? env[name.toUpperCase()] ?? whole) : null;
  } catch {
    return null;
  }
}

// Where Tabletop Simulator may keep its mods, most likely first: TTS_BUDDY_TTS_MODS, the Documents folder from the
// registry, the usual Documents folders, then the game's own data folder (TTS's "game data" mods location).
export function modsFolders({ platform = process.platform, env = process.env, documents } = {}) {
  const path = platform === 'win32' ? win32 : posix;
  const home = env.USERPROFILE || env.HOME || homedir();
  const ttsUnder = folder => path.join(folder, 'My Games', 'Tabletop Simulator', 'Mods');
  const found = [];
  if (env.TTS_BUDDY_TTS_MODS) found.push(env.TTS_BUDDY_TTS_MODS);
  const fromRegistry = documents ? documents() : platform === 'win32' ? windowsDocuments(env) : null;
  if (fromRegistry) found.push(ttsUnder(fromRegistry));
  found.push(ttsUnder(path.join(home, 'Documents')));
  if (env.OneDrive) found.push(ttsUnder(path.join(env.OneDrive, 'Documents')));
  if (platform === 'win32') {
    const programs = env['ProgramFiles(x86)'] || 'C:\\Program Files (x86)';
    found.push(win32.join(programs, 'Steam', 'steamapps', 'common', 'Tabletop Simulator', 'Tabletop Simulator_Data', 'Mods'));
  } else {
    found.push(posix.join(home, '.local', 'share', 'Tabletop Simulator', 'Mods'));
  }
  return [...new Set(found)];
}

// The cached save of a Workshop mod, or null if no mods folder has it.
export function findCachedSave(workshopId, { folders = modsFolders() } = {}) {
  if (!isWorkshopId(workshopId)) throw Error('A Workshop ID is a number, such as 1595192931.');
  for (const folder of folders) {
    const file = join(folder, 'Workshop', `${workshopId}.json`);
    if (existsSync(file)) return file;
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------
// The Lua lexer

const longOpen = /\[(=*)\[/y;

// Tokens: { type: 'name' | 'string' | 'number' | 'op', value, line }. Comments are dropped. A string's value is its
// text with simple escapes undone; a long string's value is its body.
export function lexLua(source) {
  const text = String(source ?? '');
  const tokens = [];
  let at = 0;
  let line = 1;
  const count = (from, to) => {
    for (let i = from; i < to; i++) if (text.charCodeAt(i) === 10) line++;
  };
  const longBracket = start => {
    longOpen.lastIndex = start;
    const open = longOpen.exec(text);
    if (!open) return null;
    const close = `]${open[1]}]`;
    const end = text.indexOf(close, start + open[0].length);
    const stop = end < 0 ? text.length : end;
    return { body: text.slice(start + open[0].length, stop).replace(/^\r?\n/, ''), next: end < 0 ? text.length : end + close.length };
  };
  while (at < text.length) {
    const ch = text[at];
    if (ch === '\n') { line++; at++; continue; }
    if (ch === ' ' || ch === '\t' || ch === '\r' || ch === '\f' || ch === '\v') { at++; continue; }
    if (ch === '-' && text[at + 1] === '-') {
      const long = text[at + 2] === '[' ? longBracket(at + 2) : null;
      if (long) {
        count(at, long.next);
        at = long.next;
      } else {
        const end = text.indexOf('\n', at);
        at = end < 0 ? text.length : end;
      }
      continue;
    }
    if (ch === '[' && (text[at + 1] === '[' || text[at + 1] === '=')) {
      const long = longBracket(at);
      if (long) {
        tokens.push({ type: 'string', value: long.body, line });
        count(at, long.next);
        at = long.next;
        continue;
      }
    }
    if (ch === '"' || ch === "'") {
      const startLine = line;
      let value = '';
      let i = at + 1;
      while (i < text.length && text[i] !== ch) {
        if (text[i] === '\\' && i + 1 < text.length) {
          const next = text[i + 1];
          value += next === 'n' ? '\n' : next === 't' ? '\t' : next;
          if (next === '\n') line++;
          i += 2;
        } else if (text[i] === '\n') {
          break;
        } else {
          value += text[i++];
        }
      }
      tokens.push({ type: 'string', value, line: startLine });
      at = i + 1;
      continue;
    }
    if (/[A-Za-z_]/.test(ch)) {
      let i = at + 1;
      while (i < text.length && /[A-Za-z0-9_]/.test(text[i])) i++;
      tokens.push({ type: 'name', value: text.slice(at, i), line });
      at = i;
      continue;
    }
    if (/[0-9]/.test(ch) || (ch === '.' && /[0-9]/.test(text[at + 1] ?? ''))) {
      const match = /0[xX][0-9a-fA-F.]+(?:[pP][+-]?\d+)?|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?/y;
      match.lastIndex = at;
      const found = match.exec(text);
      const value = found ? found[0] : ch;
      tokens.push({ type: 'number', value, line });
      at += value.length;
      continue;
    }
    const three = text.slice(at, at + 3);
    const two = text.slice(at, at + 2);
    const op = three === '...' ? three : ['==', '~=', '<=', '>=', '..', '::', '!=', '//', '<<', '>>'].includes(two) ? two : ch;
    tokens.push({ type: 'op', value: op, line });
    at += op.length;
  }
  return tokens;
}

// ---------------------------------------------------------------------------------------------------------------
// Scanning one Lua script

const keywords = new Set(['and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function', 'goto', 'if', 'in', 'local', 'nil', 'not',
  'or', 'repeat', 'return', 'then', 'true', 'until', 'while']);

// Tabletop Simulator's event handlers, by lower-case name (old mods write onload and onsave).
const eventNames = new Set([
  'onload', 'onsave', 'onupdate', 'onfixedupdate', 'onchat', 'onexternalmessage', 'onscriptingbuttondown', 'onscriptingbuttonup',
  'onobjectdrop', 'onobjectpickup', 'onobjectspawn', 'onobjectdestroy', 'onobjectdestroyed', 'onobjectentercontainer', 'onobjectleavecontainer',
  'onobjectenterzone', 'onobjectleavezone', 'onobjectenterscriptingzone', 'onobjectleavescriptingzone', 'onobjectrandomize', 'onobjectrotate',
  'onobjectflick', 'onobjecthover', 'onobjectnumbertyped', 'onobjectsearchstart', 'onobjectsearchend', 'onobjectstatechange', 'onobjectpeek',
  'onobjecttriggereffect', 'onobjectcollisionenter', 'onobjectcollisionexit', 'onplayerturn', 'onplayerturnstart', 'onplayerturnend',
  'onplayerchangecolor', 'onplayerchangeteam', 'onplayerconnect', 'onplayerdisconnect', 'onplayeraction', 'onplayerping', 'onplayerhandchange',
  'onblindfold', 'onplayerchattyping', 'oncollisionenter', 'oncollisionexit', 'oncollisionstay', 'ondestroy', 'ondrop', 'onpickup',
  'onrandomize', 'onstatechange', 'onnumbertyped', 'onsearchstart', 'onsearchend', 'onhover', 'onpeek', 'onflick', 'onrotate', 'onplayerjoin',
]);

const colourNames = new Set(['White', 'Brown', 'Red', 'Orange', 'Yellow', 'Green', 'Teal', 'Blue', 'Purple', 'Pink', 'Grey', 'Gray', 'Black']);

const short = (value, max = labelMax) => {
  const plain = String(value).replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim();
  return plain.length > max ? plain.slice(0, max - 1) + '…' : plain;
};

// The end of an expression that starts at token i, stopping at a comma, a semicolon or a closing bracket at depth 0.
function expressionEnd(tokens, i) {
  let depth = 0;
  for (let j = i; j < tokens.length; j++) {
    const { type, value } = tokens[j];
    if (type === 'op' && (value === '(' || value === '{' || value === '[')) depth++;
    else if (type === 'op' && (value === ')' || value === '}' || value === ']')) {
      if (depth === 0) return j;
      depth--;
    } else if (depth === 0 && type === 'op' && (value === ',' || value === ';')) return j;
    else if (depth === 0 && type === 'name' && keywords.has(value) && !['and', 'or', 'not', 'nil', 'true', 'false', 'function'].includes(value)) return j;
  }
  return tokens.length;
}

// What an expression shows, without its code: a string or number literal as it is; a concatenation as its literal
// pieces with … for the rest; anything else as …. dynamic says whether any part was not a literal.
function describeExpression(tokens, from, to) {
  const slice = tokens.slice(from, to);
  if (slice.length === 1 && slice[0].type === 'string') return { text: short(slice[0].value), dynamic: false, value: slice[0].value };
  if (slice.length === 1 && slice[0].type === 'number') return { text: slice[0].value, dynamic: false, number: Number(slice[0].value) };
  if (slice.length === 2 && slice[0].value === '-' && slice[1].type === 'number') return { text: '-' + slice[1].value, dynamic: false, number: -Number(slice[1].value) };
  if (slice.length === 1 && slice[0].type === 'name') return { text: slice[0].value, dynamic: true, name: slice[0].value };
  // A concatenation at depth 0: literal pieces kept, everything else shown as one …
  const pieces = [];
  let depth = 0;
  let current = [];
  for (const token of slice) {
    if (token.type === 'op' && ['(', '{', '['].includes(token.value)) depth++;
    if (token.type === 'op' && [')', '}', ']'].includes(token.value)) depth--;
    if (depth === 0 && token.type === 'op' && token.value === '..') {
      pieces.push(current);
      current = [];
    } else {
      current.push(token);
    }
  }
  pieces.push(current);
  if (pieces.length > 1) {
    let text = '';
    for (const piece of pieces) {
      const literal = piece.length === 1 && piece[0].type === 'string' ? piece[0].value : null;
      if (literal !== null) text += literal;
      else if (!text.endsWith('…')) text += '…';
    }
    return { text: short(text), dynamic: true };
  }
  return { text: '…', dynamic: true };
}

// Reads a table constructor starting at the token after '{'. Returns its named fields (as token ranges) and the
// index of its closing brace.
function readTable(tokens, open) {
  const fields = {};
  let i = open + 1;
  while (i < tokens.length && !(tokens[i].type === 'op' && tokens[i].value === '}')) {
    if (tokens[i].type === 'name' && tokens[i + 1]?.value === '=' && tokens[i + 1].type === 'op') {
      const end = expressionEnd(tokens, i + 2);
      fields[tokens[i].value] = [i + 2, end];
      i = end;
    } else {
      const end = expressionEnd(tokens, i);
      i = end === i ? i + 1 : end;
    }
    if (tokens[i]?.type === 'op' && (tokens[i].value === ',' || tokens[i].value === ';')) i++;
  }
  return { fields, close: i };
}

// A plain name used as a size (width = w) takes the last number assigned to it earlier in the same function.
function numberBefore(tokens, name, from, to) {
  for (let k = to - 1; k >= from; k--) {
    if (tokens[k].type === 'name' && tokens[k].value === name && tokens[k + 1]?.value === '=' && tokens[k + 1].type === 'op') {
      const value = tokens[k + 2];
      return value?.type === 'number' && tokens[k + 3]?.value !== '..' ? Number(value.value) : null;
    }
  }
  return null;
}

function buttonFrom(tokens, fields, extra, scope = null) {
  const field = name => {
    if (!fields[name]) return null;
    const described = describeExpression(tokens, ...fields[name]);
    if (described.name && scope && (name === 'width' || name === 'height')) {
      const number = numberBefore(tokens, described.name, scope[0], scope[1]);
      if (number !== null) return { ...described, number };
    }
    return described;
  };
  const label = field('label');
  const click = field('click_function');
  const owner = field('function_owner');
  const width = field('width');
  const height = field('height');
  const w = width?.number ?? null;
  const h = height?.number ?? null;
  const labelOnly = (w !== null && w === 0) || (h !== null && h === 0);
  return {
    ...extra,
    label: label ? label.text : null,
    labelDynamic: label ? label.dynamic : false,
    click: click ? (click.value !== undefined ? short(click.value, nameMax) : click.text) : null,
    clickDynamic: click ? click.dynamic : false,
    functionOwner: owner ? short(owner.text, 40) : null,
    width: w,
    height: h,
    tiny: !labelOnly && ((w !== null && w < tinyUnder) || (h !== null && h < tinyUnder)),
    labelOnly,
  };
}

// The name chain ending just before token i (as a.b.c), or null if what precedes is not a plain chain.
function chainBefore(tokens, i) {
  const parts = [];
  let j = i - 1;
  while (j >= 0 && tokens[j].type === 'name' && !keywords.has(tokens[j].value)) {
    parts.unshift(tokens[j].value);
    if (tokens[j - 1]?.type === 'op' && (tokens[j - 1].value === '.' || tokens[j - 1].value === ':')) {
      parts.unshift(tokens[j - 1].value);
      j -= 2;
    } else {
      break;
    }
  }
  if (!parts.length || parts[0] === '.' || parts[0] === ':') return null;
  return { text: parts.join(''), start: j };
}

// The name chain starting at token i, and the index just after it.
function chainAt(tokens, i) {
  if (tokens[i]?.type !== 'name' || keywords.has(tokens[i].value)) return null;
  let text = tokens[i].value;
  let j = i + 1;
  while (tokens[j]?.type === 'op' && (tokens[j].value === '.' || tokens[j].value === ':') && tokens[j + 1]?.type === 'name') {
    text += tokens[j].value + tokens[j + 1].value;
    j += 2;
  }
  return { text, next: j };
}

const watchedMethods = new Map([
  ['destruct', 'destruct'], ['destroy', 'destroy'], ['shuffle', 'shuffle'], ['takeObject', 'takeObject'], ['setPositionSmooth', 'setPositionSmooth'],
]);

// Scans one script. Every list is in source order.
export function scanLua(source) {
  const tokens = lexLua(source);
  const functions = [];
  const buttons = [];
  const colourChecks = [];
  const calls = [];
  let unresolvedButtons = 0;
  const consumedTables = new Set();

  // Pass 1: blocks and named functions, with their extents.
  const stack = [];
  const named = [];
  for (let i = 0; i < tokens.length; i++) {
    const { type, value, line } = tokens[i];
    if (type !== 'name') continue;
    if (value === 'function') {
      let name = null;
      let dynamic = false;
      const prev = tokens[i - 1];
      const after = chainAt(tokens, i + 1);
      if (after && tokens[after.next]?.value === '(') {
        if (prev?.value !== 'local') name = after.text;
      } else if (prev?.type === 'op' && prev.value === '=' && tokens[i - 2]) {
        // Name = function / a.b = function / _G['x' .. i] = function
        const before = tokens[i - 2];
        if (before.type === 'op' && before.value === ']') {
          let depth = 0;
          let k = i - 2;
          for (; k >= 0; k--) {
            if (tokens[k].value === ']' && tokens[k].type === 'op') depth++;
            if (tokens[k].value === '[' && tokens[k].type === 'op' && --depth === 0) break;
          }
          if (tokens[k - 1]?.value === '_G') {
            const described = describeExpression(tokens, k + 1, i - 2);
            name = described.value !== undefined ? short(described.value, nameMax) : described.text;
            dynamic = described.dynamic;
          }
        } else {
          const chain = chainBefore(tokens, i - 1);
          const lead = chain ? tokens[chain.start - 1] : null;
          if (chain && !(lead && (lead.value === 'local' || lead.value === ',' || lead.value === '{' || lead.value === '.'))) {
            name = chain.text.startsWith('_G.') ? chain.text.slice(3) : chain.text;
          }
        }
      }
      const entry = { name, dynamic, line, endLine: line, start: i };
      stack.push(entry);
      if (name) named.push(entry);
    } else if (value === 'do' || value === 'if' || value === 'repeat') {
      stack.push(null);
    } else if (value === 'end' || value === 'until') {
      const closed = stack.pop();
      if (closed) {
        closed.endLine = line;
        closed.end = i;
      }
    }
  }
  for (const entry of named) {
    functions.push({ name: entry.name, line: entry.line, endLine: entry.endLine, ...(entry.dynamic && { dynamic: true }) });
  }
  // The innermost named function around a token.
  const enclosing = index => {
    let best = null;
    for (const entry of named) {
      if (entry.start <= index && (entry.end ?? tokens.length) >= index && (!best || entry.start > best.start)) best = entry;
    }
    return best?.name ?? null;
  };
  const scopeOf = index => {
    let best = null;
    for (const entry of named) {
      if (entry.start <= index && (entry.end ?? tokens.length) >= index && (!best || entry.start > best.start)) best = entry;
    }
    return [best ? best.start : 0, index];
  };

  // Table constructors assigned to a name: name -> [{ open, fieldsAfter }], for buttons built in a variable.
  const assigned = new Map();
  for (let i = 0; i < tokens.length; i++) {
    if (tokens[i].type === 'op' && tokens[i].value === '{' && tokens[i - 1]?.value === '=' && tokens[i - 1].type === 'op' && tokens[i - 2]?.type === 'name') {
      const chain = chainBefore(tokens, i - 1);
      if (chain) {
        const list = assigned.get(chain.text) ?? [];
        list.push(i);
        assigned.set(chain.text, list);
      }
    }
  }

  // Pass 2: buttons, colour checks and calls.
  for (let i = 0; i < tokens.length; i++) {
    const token = tokens[i];
    if (token.type === 'name' && (token.value === 'createButton' || token.value === 'editButton') &&
        tokens[i - 1]?.type === 'op' && (tokens[i - 1].value === '.' || tokens[i - 1].value === ':') && tokens[i + 1]?.value === '(') {
      const extra = { call: token.value, line: token.line, fn: enclosing(i) };
      const arg = tokens[i + 2];
      if (arg?.type === 'op' && arg.value === '{') {
        const { fields } = readTable(tokens, i + 2);
        consumedTables.add(i + 2);
        buttons.push(buttonFrom(tokens, fields, extra, scopeOf(i)));
      } else if (arg?.type === 'name' && tokens[i + 3]?.value === ')') {
        // A table built in a variable: the last constructor assigned to that name before the call, plus any
        // fields set on the name in between (params.label = ...).
        const opens = (assigned.get(arg.value) ?? []).filter(open => open < i);
        const open = opens.at(-1);
        if (open === undefined) {
          unresolvedButtons++;
          continue;
        }
        const { fields, close } = readTable(tokens, open);
        for (let k = close; k < i; k++) {
          if (tokens[k].value === arg.value && tokens[k].type === 'name' && tokens[k + 1]?.value === '.' && tokens[k + 2]?.type === 'name' &&
              tokens[k + 3]?.value === '=' && tokens[k + 3].type === 'op' && tokens[k + 4]?.value !== '=') {
            fields[tokens[k + 2].value] = [k + 4, expressionEnd(tokens, k + 4)];
          }
        }
        consumedTables.add(open);
        buttons.push(buttonFrom(tokens, fields, extra, scopeOf(i)));
      } else {
        unresolvedButtons++;
      }
      continue;
    }

    if (token.type === 'op' && (token.value === '==' || token.value === '~=' || token.value === '!=')) {
      const op = token.value === '!=' ? '~=' : token.value;
      const right = tokens[i + 1];
      const left = tokens[i - 1];
      let colour = null;
      let subject = null;
      if (right?.type === 'string' && colourNames.has(right.value)) {
        colour = right.value;
        subject = chainBefore(tokens, i)?.text ?? null;
      } else if (left?.type === 'string' && colourNames.has(left.value)) {
        colour = left.value;
        subject = chainAt(tokens, i + 1)?.text ?? null;
        const after = chainAt(tokens, i + 1);
        if (after && tokens[after.next]?.value === '(') subject = null;
      }
      // The player's colour, not a die's or a token's: playerColor, player.color, obj.color, or a bare color argument.
      if (colour && subject && (/player/i.test(subject) || /(^|\.)(colou?r|col|clicker|seat)$/i.test(subject))) {
        colourChecks.push({ subject: short(subject, 40), op, colour: colour === 'Gray' ? 'Grey' : colour, line: token.line, fn: enclosing(i) });
      }
      continue;
    }

    if (token.type === 'name' && tokens[i + 1]?.value === '(' && tokens[i + 1].type === 'op') {
      const dotted = tokens[i - 1]?.type === 'op' && (tokens[i - 1].value === '.' || tokens[i - 1].value === ':');
      if (dotted && watchedMethods.has(token.value)) {
        calls.push({ kind: watchedMethods.get(token.value), line: token.line, fn: enclosing(i) });
      } else if (!dotted && token.value === 'destroyObject') {
        calls.push({ kind: 'destroy', line: token.line, fn: enclosing(i) });
      } else if (dotted && token.value === 'call') {
        const owner = tokens[i - 2];
        const first = tokens[i + 2];
        const name = first?.type === 'string' ? short(first.value, nameMax) : undefined;
        calls.push({ kind: owner?.value === 'Global' && owner.type === 'name' ? 'Global.call' : 'object.call', ...(name !== undefined && { name }), line: token.line, fn: enclosing(i) });
      }
    }
  }

  // Button tables kept for later (in a list, say) that no createButton call above read.
  for (let i = 0; i < tokens.length; i++) {
    if (tokens[i].type !== 'op' || tokens[i].value !== '{' || consumedTables.has(i)) continue;
    const { fields } = readTable(tokens, i);
    if (!fields.click_function) continue;
    // A table nested in a consumed one belongs to that button.
    buttons.push(buttonFrom(tokens, fields, { call: 'table', line: tokens[i].line, fn: enclosing(i) }));
  }
  buttons.sort((a, b) => a.line - b.line);

  // Calls of one kind, naming the same thing, in the same function, are one entry with a count.
  const grouped = [];
  const seen = new Map();
  for (const call of calls) {
    const key = `${call.kind}|${call.name ?? ''}|${call.fn ?? ''}`;
    const known = seen.get(key);
    if (known) {
      known.count++;
      continue;
    }
    const entry = { ...call, count: 1 };
    seen.set(key, entry);
    grouped.push(entry);
  }

  const events = functions.filter(f => !f.name.includes('.') && !f.name.includes(':') && eventNames.has(f.name.toLowerCase()))
    .map(f => ({ name: f.name, line: f.line }));
  // XML UI kept in a Lua string (often a long string handed to UI.setXml): its elements and handlers count as UI.
  const xmlText = tokens.filter(token => token.type === 'string' && /<[A-Za-z][\w.-]*\s[^>]*\bon[A-Z]\w*\s*=/.test(token.value)).map(token => token.value).join('\n');
  const xmlInLua = xmlText ? scanXml(xmlText) : null;
  return { functions, events, buttons, colourChecks, calls: grouped, unresolvedButtons, ...(xmlInLua?.handlers.length && { xmlInLua }) };
}

// ---------------------------------------------------------------------------------------------------------------
// XML UI

// Elements with event handlers (onClick, onValueChanged and the rest), and a count of every element by tag.
export function scanXml(xml) {
  const text = String(xml ?? '').replace(/<!--[\s\S]*?-->/g, '');
  const tags = {};
  const handlers = [];
  const groups = new Map();
  for (const match of text.matchAll(/<([A-Za-z][\w.-]*)((?:\s+[\w:.-]+\s*=\s*(?:"[^"]*"|'[^']*'))*)\s*\/?>/g)) {
    const tag = match[1];
    tags[tag] = (tags[tag] ?? 0) + 1;
    const attributes = {};
    for (const attribute of match[2].matchAll(/([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/g)) attributes[attribute[1]] = attribute[2] ?? attribute[3];
    const on = Object.entries(attributes).filter(([name]) => /^on[A-Z]\w*$/.test(name));
    if (!on.length) continue;
    const id = attributes.id ? short(attributes.id, nameMax) : null;
    const given = Object.fromEntries(on.map(([name, value]) => [name, short(value, nameMax)]));
    // Repeated elements (a bar's sixteen rows, say) are one entry with a count: same tag, same handler functions,
    // whatever argument each passes in brackets.
    const key = tag + JSON.stringify(Object.entries(given).map(([name, value]) => [name, value.replace(/\(.*$/, '')]));
    const known = groups.get(key);
    if (known) {
      known.count++;
      if (id && known.ids.length < 12) known.ids.push(id);
      continue;
    }
    const entry = {
      tag, id, handlers: given, count: 1, ids: id ? [id] : [],
      ...(attributes.text || attributes.tooltip ? { label: short(attributes.text ?? attributes.tooltip) } : {}),
    };
    groups.set(key, entry);
    handlers.push(entry);
  }
  return { tags, handlers };
}

// ---------------------------------------------------------------------------------------------------------------
// A whole save

const hash = text => createHash('sha256').update(text).digest('hex');
// The id an object script has in the index: the same for every object that carries the same text.
export const scriptId = source => 's' + hash(source).slice(0, 10);

// Every object in the save, with the bag it sits in and the state it is, depth first.
export function* walkObjects(objects, inside = null, state = null) {
  for (const object of objects ?? []) {
    if (!object || typeof object !== 'object') continue;
    yield { object, inside, state };
    yield* walkObjects(object.ContainedObjects, object.GUID ?? inside, null);
    for (const [key, other] of Object.entries(object.States ?? {})) yield* walkObjects([other], inside, Number(key));
  }
}

const ownerOf = ({ object, inside, state }) => ({
  guid: typeof object.GUID === 'string' ? object.GUID.slice(0, 12) : null,
  nickname: object.Nickname ? short(object.Nickname) : null,
  name: typeof object.Name === 'string' ? object.Name.slice(0, 40) : null,
  ...(inside && { inside }),
  ...(state !== null && { state }),
});

// The Notebook (TabStates): the author's notes. A Grey tab is for everyone; a tab of any other colour is private to
// that colour, such as a games master's notes for Black. Each tab's text is returned for the study and for game
// memory on this PC; the index keeps only titles, colours and lengths.
const notebookColour = value => (typeof value === 'string' && colourNames.has(value) ? (value === 'Gray' ? 'Grey' : value) : 'Grey');
function allTabs(save) {
  return Object.entries(save?.TabStates ?? {})
    .filter(([, tab]) => tab && typeof tab === 'object')
    .sort(([a], [b]) => Number(a) - Number(b))
    .map(([, tab]) => {
      const colour = notebookColour(tab.color);
      return { title: short(tab.title ?? 'Untitled', 80), colour, private: colour !== 'Grey', body: typeof tab.body === 'string' ? tab.body : '' };
    });
}
// The tabs with any text in them, with their text.
export const notebookTabs = save => allTabs(save).filter(tab => tab.body.trim());

// Scans a parsed save. Scripts with the same text are scanned once and list every object that carries them.
export function scanSaveData(save, { workshopId = null, file = null, bytes = null, sha256 = null, now = () => new Date() } = {}) {
  const scripts = [];
  const byHash = new Map();
  const xml = [];
  const counts = { total: 0, scripted: 0, withXml: 0 };

  const addScript = (source, owner, id) => {
    const key = hash(source);
    const known = byHash.get(key);
    if (known) {
      known.owners.push(owner);
      return;
    }
    const { xmlInLua, ...scan } = scanLua(source);
    const entry = {
      id: id ?? scriptId(source), owners: owner ? [owner] : [], size: source.length, lines: source.split('\n').length, ...scan,
    };
    if (xmlInLua) {
      xml.push({ owner: owner?.guid ?? 'global', nickname: owner?.nickname ?? null, ...(owner?.inside && { inside: owner.inside }), inLua: true, size: 0, ...xmlInLua });
    }
    byHash.set(key, entry);
    scripts.push(entry);
  };

  if (typeof save.LuaScript === 'string' && save.LuaScript.trim()) addScript(save.LuaScript, null, 'global');
  if (typeof save.XmlUI === 'string' && save.XmlUI.trim()) xml.push({ owner: 'global', nickname: null, size: save.XmlUI.length, ...scanXml(save.XmlUI) });
  for (const found of walkObjects(save.ObjectStates)) {
    counts.total++;
    const { object } = found;
    if (typeof object.LuaScript === 'string' && object.LuaScript.trim()) {
      counts.scripted++;
      addScript(object.LuaScript, ownerOf(found));
    }
    if (typeof object.XmlUI === 'string' && object.XmlUI.trim()) {
      counts.withXml++;
      const owner = ownerOf(found);
      xml.push({ owner: owner.guid, nickname: owner.nickname, ...(owner.inside && { inside: owner.inside }), size: object.XmlUI.length, ...scanXml(object.XmlUI) });
    }
  }

  const all = key => scripts.flatMap(script => script[key]);
  const callCounts = {};
  for (const call of all('calls')) callCounts[call.kind] = (callCounts[call.kind] ?? 0) + call.count;
  return {
    schema: scanSchema, kind: 'mod-scan', workshopId,
    saveName: typeof save.SaveName === 'string' ? short(save.SaveName, 100) : null,
    savedOn: typeof save.Date === 'string' ? save.Date.slice(0, 40) : null,
    ttsVersion: typeof save.VersionNumber === 'string' ? save.VersionNumber.slice(0, 20) : null,
    scannedAt: now().toISOString(),
    source: { file, bytes, sha256 },
    objects: counts,
    summary: {
      scripts: scripts.length,
      scriptedObjects: counts.scripted,
      functions: all('functions').length,
      buttons: all('buttons').length,
      tinyButtons: all('buttons').filter(button => button.tiny).length,
      colourChecks: all('colourChecks').length,
      events: all('events').length,
      xmlElements: xml.reduce((sum, entry) => sum + Object.values(entry.tags).reduce((a, b) => a + b, 0), 0),
      xmlHandlers: xml.reduce((sum, entry) => sum + entry.handlers.reduce((count, handler) => count + handler.count, 0), 0),
      calls: callCounts,
      notebookTabs: notebookTabs(save).length,
      privateNotebookTabs: notebookTabs(save).filter(tab => tab.private).length,
    },
    scripts,
    xml,
    notebook: allTabs(save).map(({ title, colour, private: hidden, body }) => ({ title, colour, length: body.length, private: hidden })),
  };
}

// Reads a cached save file: the parsed save, with its size and a short hash of its text.
export function loadSave(file) {
  const text = readFileSync(file, 'utf8');
  let save;
  try {
    save = JSON.parse(text.charCodeAt(0) === 0xfeff ? text.slice(1) : text);
  } catch {
    throw Error(`Buddy could not read the cached save ${file}: it is not a Tabletop Simulator save.`);
  }
  if (!save || typeof save !== 'object' || !Array.isArray(save.ObjectStates)) throw Error(`The file ${file} is not a Tabletop Simulator save.`);
  return { save, bytes: statSync(file).size, sha256: hash(text).slice(0, 16) };
}

// Reads and scans a cached save file.
export function scanSave({ file, workshopId = null, now, loaded = loadSave(file) } = {}) {
  return scanSaveData(loaded.save, { workshopId, file, bytes: loaded.bytes, sha256: loaded.sha256, now });
}
