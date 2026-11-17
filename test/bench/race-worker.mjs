// One worker thread for the tuner (fr-tune.mjs): its own rules engine, racing seed pairs it is sent.
// A player spec is { kind: 'settings', settings } (the rules-based Buddy with those settings), { kind: 'biggest' } or
// { kind: 'plan', settings, planner } (the planned player, fr-bench.mjs --player plan; planner is its own settings).
// node --test loads every file under test/, so outside a worker thread this does nothing.
import { isMainThread, parentPort } from 'node:worker_threads';

if (!isMainThread && parentPort) {
  const { LuaEngine, biggestPlayer, planPlayer, playPair, settingsPlayer } = await import('./harness.mjs');
  const engine = new LuaEngine();
  const player = spec => spec.kind === 'biggest' ? biggestPlayer() : spec.kind === 'plan' ? planPlayer(spec.settings, spec.planner)
    : settingsPlayer(spec.settings);
  parentPort.on('message', async ({ id, subject, opponent, seeds, close }) => {
    if (close) return parentPort.close();
    try {
      const results = [];
      const roundMs = [];
      const times = [];
      for (const seed of seeds) {
        const one = player(subject);
        for (const race of await playPair({ engine, seed, subject: one, opponent: player(opponent) })) {
          results.push({ seed: race.seed, subjectTeam: race.subjectTeam, subjectWon: race.subjectWon, margin: race.margin, rounds: race.rounds });
        }
        if (one.stats.roundMs) roundMs.push(...one.stats.roundMs);
        times.push(...one.stats.times);
      }
      parentPort.postMessage({ id, results, roundMs, times });
    } catch (error) {
      parentPort.postMessage({ id, error: error.message });
    }
  });
}
