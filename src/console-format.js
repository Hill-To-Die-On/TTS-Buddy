// The layout of what Buddy prints in its window: short lines, small plain headings, a blank line between moments.
// Plain text only (no colour codes, no box drawing), so logs and tests stay readable.
//
//   wrap(text, width, { indent, hang })   a message as lines of at most width characters, broken at spaces
//   section(title, lines, { width })      ['', title, '  line', ...]: a blank line, a heading, its lines indented
//   commandBlock(groups, { width })       a "Commands" section from [[title, [command, ...]], ...]
//   consoleLog(write, width)              a log function that writes every line of a message on its own, wrapped
//
// A line is only reflowed when it is longer than the width. Words are never split, so a URL or a path that is longer
// than the width stays whole on a line of its own, and a typed command with its arguments (seat <colour> <role>) is
// kept together.

export const defaultWidth = 100;

// Stands for a space that must not become a line break.
const glue = '\u0001';
// A command word followed by its <arguments> is one unit.
const commandPattern = /[\w-]+(?: <[^<>]+>)+/g;
const keepTogether = text => text.replace(commandPattern, match => match.replaceAll(' ', glue));
const release = text => text.replaceAll(glue, ' ');

function layout(source, width, indent, hang) {
  const leading = /^[ \t]*/.exec(source)[0];
  const first = indent + leading;
  const body = source.slice(leading.length).trimEnd();
  if (release(first + body).length <= width) return [release(first + body)];
  const rest = first + hang;
  const lines = [];
  let line = '';
  for (const word of body.split(/\s+/)) {
    const prefix = lines.length ? rest : first;
    if (line && release(prefix + line + ' ' + word).length > width) {
      lines.push(release(prefix + line));
      line = word;
    } else line = line ? line + ' ' + word : word;
  }
  lines.push(release((lines.length ? rest : first) + line));
  return lines;
}

// text as lines of at most width characters. indent starts every line; hang is added to the continuation lines. A
// leading indent in the text itself is kept as well. Text that already fits comes back unchanged.
export function wrap(text, width = defaultWidth, { indent = '', hang = '' } = {}) {
  const source = String(text ?? '');
  if (!source.trim()) return [''];
  return layout(keepTogether(source), width, indent, hang);
}

// A blank line, a short heading and its lines indented under it. Each line is wrapped to the width.
export function section(title, lines, { width = defaultWidth, indent = '  ' } = {}) {
  return ['', title, ...lines.flatMap(line => (String(line).trim() ? wrap(line, width, { indent }) : ['']))];
}

// "Game: start, seat <colour> <role>, status": each group's commands on a line of its own, wrapped between commands.
export function commandBlock(groups, { width = defaultWidth, title = 'Commands' } = {}) {
  const lines = groups.flatMap(([name, commands]) =>
    layout(`${name}: ` + commands.map(command => command.replaceAll(' ', glue)).join(', '), width, '  ', '  '));
  return ['', title, ...lines];
}

// A log function for the console: one write per line, so a long message is reflowed and a message with line breaks
// keeps them. Blank lines are kept.
export function consoleLog(write = console.log, width = defaultWidth) {
  return message => {
    for (const line of String(message ?? '').split(/\r?\n/)) for (const part of wrap(line, width)) write(part);
  };
}

// A moment worth a break in the window (Buddy joined a game): a blank line, a headline, then its details indented.
export function moment(headline, details = [], { width = defaultWidth } = {}) {
  return ['', ...wrap(headline, width), ...details.flatMap(line => wrap(line, width, { indent: '  ' }))];
}

export const helpHint = 'Type help for the commands.';

// Says every line of a block, one log call each.
export const say = (log, lines) => { for (const line of lines) log(line); };
