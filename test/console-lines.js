// Helpers for tests that read the Buddy window's layout (src/console-format.js): a heading, then indented lines.

// The indented lines under the last line that is exactly this heading, without their indent.
export function blockAfter(lines, heading) {
  const at = lines.lastIndexOf(heading);
  if (at < 0) return null;
  const block = [];
  for (const line of lines.slice(at + 1)) {
    if (!line.startsWith('  ')) break;
    block.push(line.trim());
  }
  return block;
}

// The lines that are too long for the window, ignoring a single word (a URL or a path) that cannot be broken.
export const tooLong = (lines, width = 100) => lines.filter(line => line.length > width && /\s/.test(line.trim()));

// True when the line at this index is a heading that has a blank line before it.
export const hasBlankBefore = (lines, index) => index > 0 && lines[index - 1] === '';
