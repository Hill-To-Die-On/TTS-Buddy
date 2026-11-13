import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import test from 'node:test';

// The Imperial Assault mission runner covers the whole mission format: this reads missions/FORMAT.md (rule kinds,
// effects, facts, deploy destinations) and runs test/ia-runner.lua with them, which fails on any the runner does not
// handle or any the Core missions use that it does not handle.

const format = readFileSync('tts/imperial-assault/missions/FORMAT.md', 'utf8').split('\r\n').join('\n');
function section(title) {
  const a = format.indexOf(`\n## ${title}`);
  assert.ok(a >= 0, `FORMAT.md has a section ${title}`);
  const b = format.indexOf('\n## ', a + 4);
  return format.slice(a, b < 0 ? undefined : b);
}
// Backticked names outside brackets: the kinds, not their fields.
function namesOutsideBrackets(text) {
  let depth = 0;
  let kept = '';
  for (const c of text) {
    if (c === '(') depth += 1;
    else if (c === ')') depth = Math.max(0, depth - 1);
    else if (depth === 0) kept += c;
  }
  return [...kept.matchAll(/`([A-Za-z]+)`/g)].map(m => m[1]);
}
export function formatNames() {
  const rules = namesOutsideBrackets(section('Rule kinds').split('\n\n')[1].split('. A ')[0]);
  const effects = section('Effects').split('\n').filter(l => l.startsWith('- *'))
    .flatMap(l => namesOutsideBrackets(l.replace(/^- \*[^*]*\*:?/, '')));
  const facts = section('Facts and conditions').split('\n').filter(l => l.startsWith('| `'))
    .flatMap(l => [...l.split('|')[1].matchAll(/`([A-Za-z]+)`/g)].map(m => m[1]));
  const table = section('Effects');
  const start = table.indexOf('`deploy` (') + '`deploy` ('.length;
  let depth = 1;
  let end = start;
  while (depth > 0 && end < table.length) { if (table[end] === '(') depth += 1; if (table[end] === ')') depth -= 1; end += 1; }
  const deployLine = table.slice(start, end);
  const notDestinations = new Set(['focused', 'exhausted', 'damage', 'again', 'fact', 'figure', 'group', 'to']);
  const deploy = [...new Set([...deployLine.matchAll(/[{,`]\s*([A-Za-z]+)=/g)].map(m => m[1]))].filter(w => !notDestinations.has(w));
  return { rules, effects, facts, deploy };
}

test('FORMAT.md is read: its rule kinds, effects, facts and deploy destinations', () => {
  const n = formatNames();
  assert.ok(n.rules.length >= 19, `rule kinds: ${n.rules}`);
  assert.ok(n.rules.includes('incapacitate') && n.rules.includes('threatCap'), 'the first and last kinds');
  assert.ok(n.effects.length >= 40 && n.effects.includes('switchSide') && n.effects.includes('winCampaign'), `effects: ${n.effects}`);
  assert.ok(n.facts.length >= 25 && n.facts.includes('heroesAt'), `facts: ${n.facts}`);
  assert.ok(n.deploy.includes('near') && n.deploy.includes('each') && n.deploy.includes('anywhere'), `deploy: ${n.deploy}`);
});

test('the mission runner handles everything FORMAT.md defines and every Core mission uses', () => {
  const n = formatNames();
  const result = spawnSync(process.execPath, ['node_modules/fengari-node-cli/src/lua-cli.js', 'test/ia-runner.lua',
    n.rules.join(','), n.effects.join(','), n.facts.join(','), n.deploy.join(',')], { encoding: 'utf8', timeout: 600000 });
  assert.equal(result.status, 0, (result.stdout || '') + (result.stderr || ''));
  assert.match(result.stdout, /Imperial Assault mission runner tests passed/);
});
