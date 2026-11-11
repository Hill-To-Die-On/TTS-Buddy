// Reads a Lua table literal (a game pack's data file, such as tts/horrified/data.lua) as plain data: strings,
// numbers, booleans and nested tables, with name = value, ['name'] = value and [number] = value keys. A table with
// only list entries becomes an array. Anything else (functions, expressions, variables) is refused.
export function parseLuaTable(source, name) {
  const start = new RegExp(`(^|\\n)\\s*${name}\\s*=\\s*\\{`).exec(source);
  if (!start) throw Error(`No table called ${name} in this Lua file`);
  let at = start.index + start[0].length - 1;
  const fail = () => { throw Error(`Not a plain Lua table at character ${at}`); };

  const skip = () => {
    for (;;) {
      while (at < source.length && /\s/.test(source[at])) at++;
      if (source.startsWith('--[[', at)) {
        const end = source.indexOf(']]', at + 4);
        if (end < 0) fail();
        at = end + 2;
      } else if (source.startsWith('--', at)) {
        const end = source.indexOf('\n', at);
        at = end < 0 ? source.length : end + 1;
      } else return;
    }
  };
  const string = () => {
    const quote = source[at++];
    let out = '';
    while (at < source.length && source[at] !== quote) {
      if (source[at] === '\\') {
        const next = source[at + 1];
        out += next === 'n' ? '\n' : next === 't' ? '\t' : next;
        at += 2;
      } else out += source[at++];
    }
    if (source[at] !== quote) fail();
    at++;
    return out;
  };
  const value = () => {
    skip();
    const c = source[at];
    if (c === '{') return table();
    if (c === "'" || c === '"') return string();
    const number = /^-?\d+(\.\d+)?/.exec(source.slice(at));
    if (number) {
      at += number[0].length;
      return Number(number[0]);
    }
    for (const [word, result] of [['true', true], ['false', false], ['nil', null]]) {
      if (source.startsWith(word, at) && !/\w/.test(source[at + word.length] ?? '')) {
        at += word.length;
        return result;
      }
    }
    return fail();
  };
  const table = () => {
    at++;
    const list = [];
    const keyed = {};
    let hasKeys = false;
    for (;;) {
      skip();
      if (source[at] === '}') {
        at++;
        break;
      }
      let key;
      if (source[at] === '[') {
        at++;
        key = value();
        skip();
        if (source[at] !== ']') fail();
        at++;
        skip();
        if (source[at] !== '=') fail();
        at++;
      } else {
        const word = /^[A-Za-z_]\w*\s*=(?!=)/.exec(source.slice(at));
        if (word) {
          key = word[0].replace(/\s*=$/, '');
          at += word[0].length;
        }
      }
      const entry = value();
      if (key === undefined) list.push(entry);
      else {
        hasKeys = true;
        keyed[key] = entry;
      }
      skip();
      if (source[at] === ',' || source[at] === ';') at++;
      else if (source[at] !== '}') fail();
    }
    if (!hasKeys) return list;
    list.forEach((entry, i) => { keyed[i + 1] = entry; });
    return keyed;
  };
  try {
    return table();
  } catch (error) {
    throw Error(`${error.message} (reading the Lua table ${name})`);
  }
}
