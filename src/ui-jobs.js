// Training jobs for the settings page (docs/settings-page.md, Training): the existing benchmarks and tuners in
// test/bench/, run one at a time as a child process with at most 4 workers so the PC stays usable. Tuners always run
// as dry runs that write only their results file; the page then offers to save what they found into game memory.
// The command is built from a fixed list of options, each checked, and run without a shell.
import { spawn as childSpawn } from 'node:child_process';
import { readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { GameMemory } from './game-memory.js';
import { packFor } from './game-packs.js';
import { saveHorrifiedSettings, saveTunedSettings } from './learnings.js';
import { gameTitles, horrifiedMonsters } from './saved-defaults.js';

export const maxWorkers = 4;
const root = fileURLToPath(new URL('../', import.meta.url));

const whole = (name, min, max, fallback) => value => {
  const number = value === undefined || value === '' ? fallback : Number(value);
  if (!Number.isInteger(number) || number < min || number > max) throw Error(`Give ${name} as a whole number from ${min} to ${max}.`);
  return number;
};
const workers = value => Math.min(maxWorkers, whole('workers', 1, 64, maxWorkers)(value));
const oneOf = (name, list, fallback) => value => {
  const given = value ?? fallback;
  if (!list.includes(given)) throw Error(`Choose ${name}: ${list.join(', ')}.`);
  return given;
};
const seatCounts = value => {
  const counts = String(value ?? '2,3').split(',').map(entry => entry.trim()).filter(Boolean);
  if (!counts.length || !counts.every(count => /^[1-4]$/.test(count)) || new Set(counts).size !== counts.length) throw Error('Give the seat counts as numbers from 1 to 4, for example 2,3.');
  return counts.join(',');
};
const monsterSet = value => {
  const monsters = String(value ?? 'dracula,creature').split(',').map(entry => entry.trim().toLowerCase()).filter(Boolean);
  if (monsters.length < 2 || monsters.length > 4 || !monsters.every(name => horrifiedMonsters.includes(name)) || new Set(monsters).size !== monsters.length) {
    throw Error(`Choose 2 to 4 different Monsters from ${horrifiedMonsters.join(', ')}.`);
  }
  return monsters.join(',');
};
const modelName = value => {
  if (typeof value !== 'string' || !/^[A-Za-z0-9][A-Za-z0-9._:/@+-]{0,199}$/.test(value)) throw Error('Name the model as its provider lists it.');
  return value;
};

// Each job: its tool, its options (each with a check), and how its command line is made. save says what a finished
// job can keep: tuned settings, or a model's benchmark result as a tested player.
export const jobKinds = {
  'flamme-rouge': {
    bench: {
      title: 'Flamme Rouge benchmark', script: 'test/bench/fr-bench.mjs',
      options: {
        subject: oneOf('the player to test', ['rules', 'biggest', 'random', 'model'], 'rules'), pairs: whole('pairs', 1, 500, 50),
        provider: oneOf('the provider', ['ollama', 'lmstudio'], 'ollama'), model: value => value, firstSeed: whole('the first seed', 1, 1_000_000, 1),
      },
      args: o => {
        const args = ['--subject', o.subject, '--opponent', 'rules', '--pairs', String(o.pairs)];
        if (o.subject === 'model') args.push('--provider', o.provider, '--model', modelName(o.model));
        if (o.firstSeed !== 1) args.push('--first-seed', String(o.firstSeed));
        return args;
      },
      tail: ['--no-memory'], save: o => (o.subject === 'model' ? 'tested' : null),
    },
    tune: {
      title: 'Flamme Rouge tuner', script: 'test/bench/fr-tune.mjs',
      options: { pairs: whole('pairs', 10, 500, 200), workers },
      args: o => ['--pairs', String(o.pairs), '--workers', String(o.workers)], memory: true, tail: ['--dry-run'], save: () => 'settings',
    },
  },
  horrified: {
    bench: {
      title: 'Horrified benchmark', script: 'test/bench/hr-bench.mjs',
      options: { games: whole('games', 1, 1000, 100), workers },
      args: o => ['--games', String(o.games), '--workers', String(o.workers)], save: () => null,
    },
    tune: {
      title: 'Horrified tuner', script: 'test/bench/hr-tune.mjs',
      options: { games: whole('games', 10, 1000, 200), heroes: seatCounts, monsters: monsterSet, workers },
      args: o => ['--games', String(o.games), '--heroes', o.heroes, '--monster-set', o.monsters, '--workers', String(o.workers)],
      memory: true, tail: ['--dry-run'], save: () => 'settings',
    },
  },
  'imperial-assault': {
    bench: {
      title: 'Imperial Assault benchmark', script: 'test/bench/ia-bench.mjs',
      options: { games: whole('games', 1, 500, 50), workers },
      args: o => ['--games', String(o.games), '--workers', String(o.workers)], save: () => null,
    },
    campaign: {
      title: 'Imperial Assault campaign run', script: 'test/bench/ia-campaign-run.mjs',
      options: { campaigns: whole('campaigns', 1, 50, 4), workers },
      args: o => ['--campaigns', String(o.campaigns), '--workers', String(o.workers)], save: () => null,
    },
  },
};

// What the page lists: each game's jobs and their options with defaults.
export function jobCatalogue() {
  return Object.entries(jobKinds).map(([game, kinds]) => ({
    game, title: gameTitles[game],
    kinds: Object.entries(kinds).map(([kind, job]) => ({ kind, title: job.title, options: Object.keys(job.options) })),
  }));
}

// The checked options and the command line for one job.
export function jobArgs({ game, kind, options = {}, home, out }) {
  const job = jobKinds[game]?.[kind];
  if (!job) throw Error(`Buddy has no ${String(kind).slice(0, 20)} training for ${gameTitles[game] ?? 'that game'}.`);
  if (!options || typeof options !== 'object' || Array.isArray(options)) throw Error('Send the options as an object.');
  const checked = {};
  for (const [name, check] of Object.entries(job.options)) checked[name] = check(options[name]);
  const args = ['--run', ...job.args(checked)];
  if (job.memory) args.push('--memory-home', home);
  args.push('--out', out, ...(job.tail ?? []));
  return { script: job.script, args, options: checked, title: job.title, save: job.save(checked) };
}

const maxLines = 400;
const linePlain = line => line.replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, '').slice(0, 500);

export class JobRunner {
  constructor({ home, spawn = childSpawn, tmp = tmpdir(), now = () => new Date(), node = process.execPath, cwd = root } = {}) {
    this.home = home;
    this.spawn = spawn;
    this.tmp = tmp;
    this.now = now;
    this.node = node;
    this.cwd = cwd;
    this.job = null;
    this.count = 0;
  }

  get running() {
    return this.job?.state === 'running';
  }

  // What the page shows of the current (or last) job.
  view() {
    const job = this.job;
    if (!job) return null;
    return {
      id: job.id, game: job.game, kind: job.kind, title: job.title, options: job.options, state: job.state, startedAt: job.startedAt,
      endedAt: job.endedAt, exitCode: job.exitCode, lines: [...job.lines], saveable: job.saved ? null : job.saveable, saved: job.saved,
    };
  }

  start({ game, kind, options }) {
    if (this.running) throw Object.assign(Error('A training job is already running. Wait for it or cancel it first.'), { status: 409 });
    const id = `${Date.now()}-${++this.count}`;
    const out = join(this.tmp, `tts-buddy-job-${id}.json`);
    const command = jobArgs({ game, kind, options, home: this.home, out });
    const child = this.spawn(this.node, [join(this.cwd, command.script), ...command.args], { cwd: this.cwd, windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'] });
    const job = {
      id, game, kind, title: command.title, options: command.options, out, save: command.save, child, state: 'running',
      startedAt: this.now().toISOString(), endedAt: null, exitCode: null, lines: [], partial: { stdout: '', stderr: '' }, saveable: null, saved: false,
    };
    this.job = job;
    const take = stream => chunk => {
      const text = job.partial[stream] + chunk.toString('utf8');
      const parts = text.split(/\r?\n/);
      job.partial[stream] = parts.pop();
      for (const line of parts) job.lines.push(linePlain(line));
      if (job.lines.length > maxLines) job.lines.splice(0, job.lines.length - maxLines);
    };
    child.stdout?.on('data', take('stdout'));
    child.stderr?.on('data', take('stderr'));
    child.on('error', failure => {
      job.lines.push(`The job could not start (${failure?.code ?? failure?.message}).`);
      this.finish(job, null);
    });
    child.on('close', code => this.finish(job, code));
    return this.view();
  }

  finish(job, code) {
    if (job.state !== 'running' && job.state !== 'cancelling') return;
    for (const stream of ['stdout', 'stderr']) if (job.partial[stream]) job.lines.push(linePlain(job.partial[stream]));
    job.partial = { stdout: '', stderr: '' };
    job.exitCode = code;
    job.endedAt = this.now().toISOString();
    job.state = job.state === 'cancelling' ? 'cancelled' : code === 0 ? 'finished' : 'failed';
    if (job.state === 'finished') {
      if (job.save === 'settings' && job.lines.some(line => line.startsWith('Would keep:'))) job.saveable = 'settings';
      if (job.save === 'tested') job.saveable = 'tested';
    }
  }

  cancel() {
    const job = this.job;
    if (!job || job.state !== 'running') throw Object.assign(Error('No training job is running.'), { status: 409 });
    job.state = 'cancelling';
    job.lines.push('Cancelled from the settings page.');
    job.child.kill();
    return this.view();
  }

  // Keeps what a finished job found in its game's memory, once.
  async save() {
    const job = this.job;
    if (!job || job.saved || !job.saveable) throw Object.assign(Error('There is nothing from the last job to save.'), { status: 409 });
    let result;
    try {
      result = JSON.parse(readFileSync(job.out, 'utf8'));
    } catch {
      throw Object.assign(Error('Buddy could not read the job results file, so nothing was saved.'), { status: 409 });
    }
    const lines = [];
    const memory = GameMemory.open({ home: this.home, pack: packFor(job.game, gameTitles[job.game]), report: line => lines.push(line) });
    if (!memory) throw Object.assign(Error(lines[0] ?? 'Buddy could not open the game memory.'), { status: 500 });
    let message;
    if (job.saveable === 'settings' && job.game === 'flamme-rouge') {
      const c = result.confirmation;
      saveTunedSettings(memory, {
        settings: result.settings, previous: result.start, races: c?.races, wins: c?.wins, firstSeed: c?.firstSeed, pairs: c?.pairs,
        steps: (result.steps ?? []).map(({ change, wins, races }) => ({ change, wins, races })), checks: result.checks ?? {},
      });
      message = 'Buddy saved the tuned Flamme Rouge settings. It uses them from the next game.';
    } else if (job.saveable === 'settings' && job.game === 'horrified') {
      const c = result.confirmation;
      saveHorrifiedSettings(memory, {
        settings: result.settings, previous: result.start, onlyNew: c?.onlyA, onlyOld: c?.onlyB, games: c?.games, firstSeed: c?.firstSeed,
        seeds: job.options.games, seats: job.options.heroes.split(',').map(Number), monsters: job.options.monsters.split(','), bag: 'rulebook',
        steps: result.steps ?? [],
      });
      message = 'Buddy saved the tuned Horrified settings. It uses them from the next game.';
    } else if (job.saveable === 'tested') {
      const { rememberBenchmark } = await import('../test/bench/remember.mjs');
      message = rememberBenchmark(memory, result);
    } else {
      throw Object.assign(Error('There is nothing from the last job to save.'), { status: 409 });
    }
    job.saved = true;
    return message;
  }

  // Stops a running job (when the page closes) and removes the last results file.
  close() {
    if (this.job?.state === 'running') {
      this.job.state = 'cancelling';
      this.job.child.kill();
    }
    if (this.job?.out) rmSync(this.job.out, { force: true });
  }
}
