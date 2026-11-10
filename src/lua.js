// Embedding text in Lua source. TTS runs MoonSharp, whose strings are UTF-16, while standard Lua
// (and the Fengari test runner) uses bytes, so a literal is kept to printable ASCII and every other
// character is written as a three-digit decimal escape that both engines read the same way.
const backslash = String.fromCharCode(92);

export function luaString(text) {
  if (typeof text !== 'string') throw Error('A Lua string needs a string');
  if (/[^\x00-\x7f]/.test(text)) throw Error('A Lua string literal must be ASCII; encode the text with asciiJson first');
  return '"' + text.replace(/[\\"\x00-\x1f\x7f]/g, char =>
    char === backslash || char === '"' ? backslash + char : backslash + String(char.charCodeAt(0)).padStart(3, '0'),
  ) + '"';
}

// JSON with every character outside printable ASCII written as a \u escape, ready for luaString.
// JSON.stringify has already escaped the control characters, so this only touches DEL and non-ASCII.
export function asciiJson(value) {
  return JSON.stringify(value).replace(/[^\x20-\x7e]/g, char => backslash + 'u' + char.charCodeAt(0).toString(16).padStart(4, '0'));
}
