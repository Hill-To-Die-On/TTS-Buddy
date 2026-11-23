import {spawnSync} from 'node:child_process';
import {mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {agentBundle} from './agent.js';

// The Flamme Rouge table agent is tested as the single chunk Buddy's host sends to the game: the files listed in
// tts/flamme-rouge/agent-files.json, read in order and joined with newlines.
const agentFiles = JSON.parse(readFileSync('tts/flamme-rouge/agent-files.json', 'utf8'));
const bundleDir = mkdtempSync(join(tmpdir(), 'tts-buddy-agent-'));
const bundle = join(bundleDir, 'flamme-rouge-agent.lua');
writeFileSync(bundle, agentFiles.map(file => readFileSync(file, 'utf8')).join('\n'));
// The Horrified table agent (protocol version 2) is bundled the same way from its own manifest.
const horrifiedFiles = JSON.parse(readFileSync('tts/horrified/agent-files.json', 'utf8'));
const horrifiedBundle = join(bundleDir, 'horrified-agent.lua');
writeFileSync(horrifiedBundle, horrifiedFiles.map(file => readFileSync(file, 'utf8')).join('\n'));
// The Imperial Assault table agent (protocol version 2). Its manifest is scoped: each file in a do block of its own
// (src/agent.js, agentBundle).
const iaManifest = JSON.parse(readFileSync('tts/imperial-assault/agent-files.json', 'utf8'));
const iaBundle = join(bundleDir, 'imperial-assault-agent.lua');
writeFileSync(iaBundle, agentBundle(iaManifest.files.map(file => readFileSync(file, 'utf8')), iaManifest.scoped === true));

const suites = [
  ['test/rules.lua', 'Rule preview checks passed'],
  ['test/strategy-core.lua', 'Strategy core tests passed', JSON.parse(readFileSync('tts/strategy/files.json', 'utf8'))],
  ['test/strategy-opponent.lua', 'Strategy opponent model tests passed', JSON.parse(readFileSync('tts/strategy/files.json', 'utf8'))],
  ['test/table.lua', 'Signal Run tutorial table tests passed'],
  ['test/presentation.lua', 'Physical marker presentation tests passed'],
  ['test/tutorial.lua', 'Flamme Rouge tutorial tests passed'],
  ['test/flamme-rouge.lua', '20 seeded Flamme Rouge races passed'],
  ['test/fr-strategy.lua', 'Flamme Rouge strategy tests passed', JSON.parse(readFileSync('tts/flamme-rouge/strategy-files.json', 'utf8'))],
  ['test/workshop.lua', 'Workshop geometry tests passed'],
  ['test/workshop-chat.lua', 'Workshop chat tests passed'],
  ['test/flamme-rouge-table.lua', 'Workshop seat and spot tests passed'],
  ['test/flamme-rouge-agent.lua', 'Table agent control tests passed', [bundle]],
  ['test/horrified.lua', 'Horrified drafted profile tests passed'],
  ['test/horrified-rules.lua', 'Horrified rules tests passed'],
  ['test/horrified-tutorial.lua', 'Horrified tutorial tests passed'],
  ['test/horrified-agent.lua', 'Horrified agent tests passed', [horrifiedBundle]],
  ['test/horrified-strategy.lua', 'Horrified strategy tests passed', ['tts/workshop/json.lua', 'tts/horrified/data.lua', ...JSON.parse(readFileSync('tts/strategy/files.json', 'utf8')), 'tts/horrified/strategy.lua']],
  ['test/ia-maps.lua', 'Imperial Assault Aftermath grid tests passed'],
  ['test/ia-profile.lua', 'Imperial Assault profile tests passed'],
  ['test/ia-tactics.lua', 'Imperial Assault tactics tests passed'],
  ['test/ia-tactics-sight.lua', 'Imperial Assault line of sight tests passed'],
  ['test/ia-tactics-attack.lua', 'Imperial Assault attack tests passed'],
  ['test/ia-tactics-coverage.lua', 'Imperial Assault rules coverage tests passed'],
  ['test/ia-tactics-abilities.lua', 'Imperial Assault ability tests passed'],
  ['test/ia-tactics-aftermath.lua', 'Imperial Assault Aftermath tests passed'],
  ['test/ia-tactics-roster.lua', 'Imperial Assault roster tests passed'],
  ['test/ia-tactics-mission-support.lua', 'Imperial Assault mission support tests passed'],
  ['test/ia-tactics-classes.lua', 'Imperial Assault class card tests passed'],
  ['test/ia-tactics-mission-rules.lua', 'Imperial Assault mission rules tests passed'],
  ['test/ia-units.lua', 'Imperial Assault unit card tests passed'],
  ['test/ia-roles.lua', 'Imperial Assault role profiles tests passed'],
  ['test/ia-situation.lua', 'Imperial Assault situation tests passed'],
  ['test/ia-rebel-plan.lua', 'Imperial Assault Rebel team plan tests passed'],
  ['test/ia-reads.lua', 'Imperial Assault reads tests passed'],
  ['test/ia-plan-reads.lua', 'Imperial Assault plans with reads tests passed'],
  ['test/ia-mission-format.lua', 'Imperial Assault mission format tests passed'],
  ['test/ia-mission-hidden-endings.lua', 'Imperial Assault hidden ending tests passed'],
  ['test/ia-missions.lua', 'Imperial Assault mission tests passed'],
  ['test/ia-mission-brushfire.lua', 'Brushfire mission tests passed'],
  ['test/ia-mission-temptation.lua', 'Temptation mission tests passed'],
  ['test/ia-mission-high-moon.lua', 'High Moon mission tests passed'],
  ['test/ia-mission-indebted.lua', 'Indebted mission tests passed'],
  ['test/ia-mission-loose-cannon.lua', 'Loose Cannon mission tests passed'],
  ['test/ia-mission-friends-of-old.lua', 'Friends of Old mission tests passed'],
  ['test/ia-mission-sorry-about-the-mess.lua', 'Sorry About the Mess mission tests passed'],
  ['test/ia-mission-homecoming.lua', 'Homecoming mission tests passed'],
  ['test/ia-mission-the-spice-job.lua', 'The Spice Job mission tests passed'],
  ['test/ia-mission-target-of-opportunity.lua', 'Target of Opportunity mission tests passed'],
  ['test/ia-campaign.lua', 'Imperial Assault campaign tests passed'],
  ['test/ia-campaign-cards.lua', 'Imperial Assault campaign card tests passed'],
  ['test/ia-campaign-record.lua', 'Imperial Assault campaign record tests passed'],
  ['test/ia-campaign-run.lua', '60 seeded Imperial Assault campaigns passed'],
  ['test/ia-campaign-format.lua', 'Imperial Assault campaign format tests passed'],
  ['test/ia-mission-vipers-den.lua', 'Imperial Assault Viper\'s Den tests passed'],
  ['test/ia-mission-a-simple-task.lua', 'Imperial Assault A Simple Task tests passed'],
  ['test/ia-mission-generous-donations.lua', 'Imperial Assault Generous Donations tests passed'],
  ['test/ia-mission-luxury-cruise.lua', 'Imperial Assault Luxury Cruise tests passed'],
  ['test/ia-mission-means-of-production.lua', 'Imperial Assault Means of Production tests passed'],
  ['test/ia-mission-breaking-point.lua', 'Imperial Assault Breaking Point tests passed'],
  ['test/ia-mission-impounded.lua', 'Imperial Assault Impounded tests passed'],
  ['test/ia-mission-wanted.lua', 'Imperial Assault Wanted tests passed'],
  ['test/ia-mission-tutorial.lua', 'Imperial Assault Tutorial mission tests passed'],
  ['test/ia-story-a.lua', 'Imperial Assault story a tests passed'],
  ['test/ia-story-b.lua', 'Imperial Assault story b tests passed'],
  ['test/ia-story-c.lua', 'Imperial Assault story c tests passed'],
  ['test/ia-story-d.lua', 'Imperial Assault story d tests passed'],
  ['test/ia-tactics-skirmish.lua', '10 seeded Imperial Assault skirmishes passed'],
  ['test/ia-player.lua', 'Imperial Assault player tests passed'],
  ['test/ia-rebel.lua', 'Imperial Assault Rebel Buddy tests passed'],
  ['test/ia-separation.lua', 'Imperial Assault player separation tests passed'],
  ['test/ia-match.lua', 'Imperial Assault offline match tests passed'],
  ['test/ia-campaign-play.lua', 'Imperial Assault offline campaign tests passed'],
  ['test/ia-agent-play.lua', 'Imperial Assault play tests passed'],
  ['test/ia-agent.lua', 'Imperial Assault agent tests passed', [iaBundle]],
  ['test/ia-agent-setup.lua', 'Imperial Assault setup tests passed', [iaBundle]],
  ['test/ia-agent-modmap.lua', 'Imperial Assault mod map tests passed', [iaBundle]],
  ['test/ia-agent-modfigures.lua', 'Imperial Assault mod figures tests passed', [iaBundle]],
  ['test/ia-agent-namespace.lua', 'Imperial Assault namespace tests passed', [iaBundle]],
  // Buddy in the table chat (docs/table-chat.md): each game's agent answers chat and hooks onChat.
  ['test/workshop-chat-agent.lua', 'Agent chat op tests passed', [bundle, '1']],
  ['test/workshop-chat-agent.lua', 'Agent chat op tests passed', [horrifiedBundle, '2']],
  ['test/workshop-chat-agent.lua', 'Agent chat op tests passed', [iaBundle, '2']],
];
let failed = false;
for (const [file, marker, args = []] of suites) {
  const result = spawnSync(process.execPath, ['node_modules/fengari-node-cli/src/lua-cli.js', file, ...args], {encoding: 'utf8'});
  process.stdout.write(result.stdout || ''); process.stderr.write(result.stderr || '');
  if (result.error || result.status !== 0 || !(result.stdout || '').includes(marker)) { failed = true; break; }
}
rmSync(bundleDir, {recursive: true, force: true});
if (failed) process.exit(1);
