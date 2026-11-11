// Flamme Rouge benchmark: how well a player does against another over many seeded races, with no Tabletop
// Simulator. Development tool, not part of npm test (node --test loads every file under test/, so this does
// nothing without --run).
//
//   node test/bench/fr-bench.mjs --run --subject rules --opponent rules --pairs 100
//   node test/bench/fr-bench.mjs --run --subject random --opponent rules --pairs 100
//   node test/bench/fr-bench.mjs --run --subject biggest --opponent rules --pairs 100   (reference: always the biggest card)
//   node test/bench/fr-bench.mjs --run --subject model --provider ollama --model qwen3:4b-instruct-2507-q4_K_M --pairs 50
//   node test/bench/fr-bench.mjs --run --subject model --provider lmstudio --model qwen3.5-27b --pairs 50 --max-minutes 30
//
// Options: --first-seed N (default 1), --out PATH (raw results as JSON; default in the system temp folder),
// --lmstudio-key KEY. A model run's result is also kept in Flamme Rouge's memory as a tested player
// (--memory-home PATH to choose where, --no-memory to skip), and
//   node test/bench/fr-bench.mjs --run --remember PATH
// keeps the result of an earlier run from its raw results file. Each seed is raced twice with the sides swapped and the same shuffles, so --pairs 50 is
// 100 races. The model player is the one Buddy uses at the table (src/flamme-rouge.js with the provider's pick
// from src/player.js and the same options), asked only for cards. This tool never loads or unloads a model by
// itself: an Ollama model loads on its first request, and an LM Studio model must already be loaded. A model run
// refuses to start while Tabletop Simulator is running, and stops if free graphics memory falls under 1 GB.
import { execFile } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

function option(argv, name, fallback) {
  const i = argv.indexOf('--' + name);
  return i >= 0 && i + 1 < argv.length ? argv[i + 1] : fallback;
}

const freeGraphicsMemory = () => new Promise(resolve => {
  execFile('nvidia-smi', ['--query-gpu=memory.used,memory.free', '--format=csv,noheader,nounits'], { windowsHide: true, timeout: 15000 },
    (error, stdout) => {
      if (error) return resolve(null);
      const [used, free] = stdout.trim().split('\n')[0].split(',').map(s => Number(s.trim()));
      resolve(Number.isFinite(free) ? { usedMiB: used, freeMiB: free } : null);
    });
});

// Stores a model run in Flamme Rouge's memory (--memory-home PATH, or Buddy's own memory home) and says what it means.
async function remember(argv, record) {
  const { GameMemory, memoryHome } = await import('../../src/game-memory.js');
  const { builtInPack } = await import('../../src/game-packs.js');
  const { rememberBenchmark } = await import('./remember.mjs');
  const lines = [];
  const memory = GameMemory.open({ home: option(argv, 'memory-home', memoryHome()), pack: builtInPack('flamme-rouge'), report: line => lines.push(line) });
  if (!memory) return lines.join('\n');
  try {
    return [...lines, rememberBenchmark(memory, record), `Saved in ${memory.folder}.`].join('\n');
  } catch (error) {
    return [...lines, `Not saved in Buddy's memory: ${error.message}`].join('\n');
  }
}

async function main(argv) {
  // --remember PATH keeps the result of an earlier model run from its raw results file.
  const saved = option(argv, 'remember');
  if (saved) {
    const { readFileSync } = await import('node:fs');
    process.stdout.write(await remember(argv, JSON.parse(readFileSync(saved, 'utf8'))) + '\n');
    return 0;
  }
  const h = await import('./harness.mjs');
  const subjectName = option(argv, 'subject', 'rules');
  const opponentName = option(argv, 'opponent', 'rules');
  const pairs = Number(option(argv, 'pairs', '100'));
  const firstSeed = Number(option(argv, 'first-seed', '1'));
  const maxMinutes = Number(option(argv, 'max-minutes', '0'));
  const out = option(argv, 'out', join(tmpdir(), `fr-bench-${subjectName}-vs-${opponentName}-${Date.now()}.json`));
  const provider = option(argv, 'provider');
  const modelName = option(argv, 'model');
  const say = text => process.stdout.write(text + '\n');
  if (!Number.isInteger(pairs) || pairs < 1 || !Number.isInteger(firstSeed)) { say('--pairs and --first-seed must be whole numbers.'); return 1; }
  if (opponentName === 'model') { say('The opponent is rules or random; put the model on the subject side.'); return 1; }

  const make = async name => {
    if (name === 'rules') return h.rulesPlayer();
    if (name === 'random') return h.randomPlayer(firstSeed);
    if (name === 'biggest') return h.biggestPlayer();
    if (name !== 'model') throw Error('Players are random, rules, biggest or model.');
    if (!['ollama', 'lmstudio'].includes(provider) || !modelName) throw Error('A model player needs --provider ollama|lmstudio and --model <name>.');
    const tts = await h.checkTabletopSimulator();
    if (tts) throw Error(tts);
    const { pickOllama, pickChat } = await import('../../src/player.js');
    if (provider === 'ollama') {
      // As Buddy's model discovery sets it up for Ollama (src/local-models.js): 2048-token context.
      return h.modelPlayer(question => pickOllama(question, { model: modelName, contextLength: 2048 }), { name: 'ollama ' + modelName });
    }
    // LM Studio: only a model that is already loaded, used through its loaded instance, as Buddy does.
    const key = option(argv, 'lmstudio-key');
    const response = await fetch('http://127.0.0.1:1234/api/v1/models', { headers: key ? { authorization: 'Bearer ' + key } : {} })
      .then(r => r.json()).catch(() => null);
    const entry = response?.models?.find(m => m.key === modelName || m.loaded_instances?.some(i => i?.id === modelName));
    const instance = entry?.loaded_instances?.find(i => i?.id)?.id;
    if (!instance) throw Error(`LM Studio does not have ${modelName} loaded. Load it yourself first; this tool never loads a model.`);
    return h.modelPlayer(question => pickChat(question, { model: instance, baseUrl: 'http://127.0.0.1:1234', key, structured: true }),
      { name: 'lmstudio ' + modelName });
  };

  let subject, opponent;
  try {
    subject = await make(subjectName);
    opponent = await make(opponentName);
  } catch (error) {
    say(error.message);
    return 1;
  }
  const watchMemory = subjectName === 'model';
  const memoryBefore = watchMemory ? await freeGraphicsMemory() : null;
  if (watchMemory && memoryBefore && memoryBefore.freeMiB < 1024) { say(`Only ${memoryBefore.freeMiB} MiB of graphics memory is free; not starting.`); return 1; }

  const started = Date.now();
  const deadline = maxMinutes > 0 ? started + maxMinutes * 60000 : Infinity;
  const results = [];
  let stoppedReason = null;
  say(`Flamme Rouge benchmark: ${subject.name} against ${opponent.name}, ${pairs} seeds with the sides swapped (${pairs * 2} races).`);
  let lastPairMs = 0;
  for (let seed = firstSeed; seed < firstSeed + pairs; seed++) {
    // A pair is never cut in half, so stop before one that would not finish by the cap (judged by the last one).
    if (Date.now() + lastPairMs > deadline) { stoppedReason = `time cap of ${maxMinutes} minutes reached`; break; }
    const pairStarted = Date.now();
    try {
      results.push(...await h.playPair({ engine: new h.LuaEngine(), seed, subject, opponent }));
      lastPairMs = Date.now() - pairStarted;
    } catch (error) {
      stoppedReason = `seed ${seed}: ${error.message}`;
      break;
    }
    if (watchMemory) {
      const memory = await freeGraphicsMemory();
      if (memory && memory.freeMiB < 1024) { stoppedReason = `free graphics memory fell to ${memory.freeMiB} MiB`; break; }
    }
    if ((seed - firstSeed + 1) % 10 === 0) {
      const s = h.summarise(results, subject.stats);
      say(`  ${s.races} races, ${s.wins} won, ${((Date.now() - started) / 60000).toFixed(1)} min`);
    }
  }
  const summary = h.summarise(results, subject.stats);
  const firstSeat = results.filter(r => r.winner === 'human').length;
  const pct = x => x === null ? '-' : (100 * x).toFixed(1) + '%';
  const ms = x => x === null ? '-' : Math.round(x).toString();
  say('');
  say('races  wins  win rate  95% interval   mean margin  mean rounds  median ms  slowest ms  invalid  timeouts  fallbacks');
  say(`${String(summary.races).padStart(5)} ${String(summary.wins).padStart(5)} ${pct(summary.winRate).padStart(9)}  ` +
    `${(pct(summary.interval95[0]) + ' to ' + pct(summary.interval95[1])).padEnd(15)} ${(summary.meanMargin === null ? '-' : (summary.meanMargin >= 0 ? '+' : '') + summary.meanMargin.toFixed(1)).padStart(11)}  ` +
    `${(summary.meanRounds === null ? '-' : summary.meanRounds.toFixed(1)).padStart(11)}  ${ms(summary.medianMs).padStart(9)}  ${ms(summary.slowestMs).padStart(10)}  ` +
    `${String(summary.invalid).padStart(7)}  ${String(summary.timeouts).padStart(8)}  ${String(summary.fallbacks).padStart(9)}`);
  say(`The side that placed first won ${firstSeat} of ${results.length} races. Model questions asked: ${summary.asked}.`);
  if (summary.biggestShare !== null) say(`The model played the biggest card on offer in ${pct(summary.biggestShare)} of the choices it was asked about.`);
  if (stoppedReason) say('Stopped early: ' + stoppedReason + '.');
  const record = {
    tool: 'test/bench/fr-bench.mjs', argv, subject: subject.name, opponent: opponent.name, provider: provider ?? null, model: modelName ?? null,
    pairsPlanned: pairs, firstSeed, startedAt: new Date(started).toISOString(), minutes: (Date.now() - started) / 60000,
    stoppedReason, graphicsMemoryBefore: memoryBefore, graphicsMemoryAfter: watchMemory ? await freeGraphicsMemory() : null,
    summary, firstSeatWins: firstSeat, decisionTimesMs: subject.stats.times.map(t => Math.round(t)), results,
  };
  writeFileSync(out, JSON.stringify(record, null, 1));
  say('Raw results: ' + out);
  // A model's result goes into Flamme Rouge's memory as a tested player, which start-up reads (docs/game-memory.md).
  if (subjectName === 'model' && !argv.includes('--no-memory')) say(await remember(argv, record));
  return stoppedReason && !/time cap/.test(stoppedReason) ? 1 : 0;
}

// Last, so every declaration above exists before main runs.
if (process.argv.includes('--run')) process.exitCode = await main(process.argv.slice(2));
