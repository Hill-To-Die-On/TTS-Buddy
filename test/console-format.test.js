import assert from 'node:assert/strict';
import test from 'node:test';
import { commandBlock, consoleLog, section, wrap } from '../src/console-format.js';

const prose = 'Buddy will use the rules-based player for its moves because no local model could be used and no desktop assistant is connected.';

test('wrap breaks prose at word boundaries within the width and loses no word', () => {
  const lines = wrap(prose, 60);
  assert.ok(lines.length > 1);
  assert.ok(lines.every(line => line.length <= 60), lines.join('\n'));
  assert.equal(lines.join(' '), prose);
  assert.deepEqual(wrap('Short line.', 100), ['Short line.']);
  assert.deepEqual(wrap('', 100), ['']);
});

test('wrap never splits a word, a URL or a path, even when it is longer than the width', () => {
  const url = 'http://127.0.0.1:39999/question?token=0123456789abcdef0123456789abcdef';
  const path = 'C:\\Users\\someone\\AppData\\Local\\TTS Buddy\\games\\flamme-rouge\\history.jsonl';
  const lines = wrap(`Question page for an assistant that clicks: ${url} and the folder ${path.replace(/ /g, '')}.`, 40);
  assert.ok(lines.includes(url), lines.join('\n'));
  assert.ok(lines.some(line => line.includes('C:\\Users\\someone')), lines.join('\n'));
  assert.equal(wrap(url, 20)[0], url);
});

test('wrap keeps a typed command with its arguments on one line', () => {
  const text = 'Choose the seats on the table or with seat <colour> <person|buddy|empty> then type start to begin the game right now.';
  for (const width of [30, 36, 45, 60]) {
    const lines = wrap(text, width);
    assert.ok(lines.some(line => line.includes('seat <colour> <person|buddy|empty>')), `width ${width}:\n${lines.join('\n')}`);
  }
});

test('wrap keeps the indent of the first line and hangs continuation lines under it', () => {
  const lines = wrap('  ' + prose, 50);
  assert.ok(lines.length > 2);
  assert.ok(lines.every(line => line.startsWith('  ') && !line.startsWith('   ')), lines.join('\n'));
  assert.ok(lines.every(line => line.length <= 50));
  assert.equal(wrap(prose, 50, { indent: '    ' }).every(line => line.startsWith('    ')), true);
});

test('section puts a blank line before a plain heading and indents its lines', () => {
  assert.deepEqual(section('Seats', ['Red: person', 'Blue: Buddy']), ['', 'Seats', '  Red: person', '  Blue: Buddy']);
  const long = section('Next', [prose], { width: 60 });
  assert.equal(long[0], '');
  assert.equal(long[1], 'Next');
  assert.ok(long.slice(2).every(line => line.startsWith('  ') && line.length <= 60), long.join('\n'));
  assert.equal(long.slice(2).map(line => line.trim()).join(' '), prose);
});

test('commandBlock lists commands under a heading, never splitting one across lines', () => {
  const groups = [['Game', ['start', 'seat <colour> <person|buddy|empty>', 'status']], ['Buddy', ['memory', 'stop']]];
  assert.deepEqual(commandBlock(groups), ['', 'Commands', '  Game: start, seat <colour> <person|buddy|empty>, status', '  Buddy: memory, stop']);
  const narrow = commandBlock(groups, { width: 40 });
  assert.ok(narrow.every(line => line.length <= 40 || !line.includes(' ')), narrow.join('\n'));
  assert.ok(narrow.some(line => line.includes('seat <colour> <person|buddy|empty>')));
  for (const word of ['start', 'status', 'memory', 'stop']) assert.ok(narrow.join('\n').includes(word));
});

test('consoleLog writes each line of a message separately, wrapped, with blank lines kept', () => {
  const written = [];
  const log = consoleLog(line => written.push(line), 50);
  log('short');
  log('');
  log(prose);
  log('first\nsecond');
  assert.deepEqual(written.slice(0, 2), ['short', '']);
  assert.ok(written.every(line => line.length <= 50), written.join('\n'));
  assert.equal(written.slice(2, -2).join(' '), prose);
  assert.deepEqual(written.slice(-2), ['first', 'second']);
});
