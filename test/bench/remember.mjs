// Turns a Flamme Rouge benchmark record (the raw results fr-bench.mjs writes) into a tested-players result in the
// game's memory (docs/game-memory.md, first step 5). Only a model's run against the rules-based Buddy is kept: that
// is what start-up's preference order needs to know.
import { saveBenchmarkResult, testedVerdict } from '../../src/learnings.js';

const providers = { ollama: 'Ollama', lmstudio: 'LM Studio' };

export function benchmarkRun(record) {
  if (!record?.model || typeof record.model !== 'string') throw Error('Only a model run can be kept as a tested player.');
  if (!providers[record.provider]) throw Error(`Unknown provider ${record.provider}; the benchmark runs ollama or lmstudio models.`);
  if (record.opponent !== 'rules') throw Error('Only results against the rules-based Buddy are kept as tested players.');
  if (record.stoppedReason && !/time cap/.test(record.stoppedReason)) throw Error(`The run stopped early (${record.stoppedReason}), so it is not kept.`);
  const { races, wins, invalid, timeouts, asked } = record.summary ?? {};
  if (!Number.isInteger(races) || races < 1) throw Error('The run has no finished races to keep.');
  return {
    provider: providers[record.provider], model: record.model, opponent: 'rules-based Buddy', firstSeed: record.firstSeed,
    races, wins, invalid, timeouts: timeouts ?? 0, asked, measuredAt: record.startedAt,
  };
}

// Stores the run and returns the one line the benchmark prints about it.
export function rememberBenchmark(memory, record) {
  const run = benchmarkRun(record);
  saveBenchmarkResult(memory, run);
  return testedVerdict(memory, run.model);
}
