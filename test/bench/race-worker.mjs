// One worker thread for the tuner (fr-tune.mjs): its own rules engine, racing seed pairs it is sent.
// A player spec is { kind: 'settings', settings } (the rules-based Buddy with those settings) or { kind: 'biggest' }.
// node --test loads every file under test/, so outside a worker thread this does nothing.
import { isMainThread, parentPort } from 'node:worker_threads';

if (!isMainThread && parentPort) {
  const { LuaEngine, biggestPlayer, playPair, settingsPlayer } = await import('./harness.mjs');
  const engine = new LuaEngine();
  const player = spec => spec.kind === 'biggest' ? biggestPlayer() : settingsPlayer(spec.settings);
  parentPort.on('message', async ({ id, subject, opponent, seeds, close }) => {
    if (close) return parentPort.close();
    try {
      const results = [];
      for (const seed of seeds) {
        for (const race of await playPair({ engine, seed, subject: player(subject), opponent: player(opponent) })) {
          results.push({ seed: race.seed, subjectTeam: race.subjectTeam, subjectWon: race.subjectWon, margin: race.margin, rounds: race.rounds });
        }
      }
      parentPort.postMessage({ id, results });
    } catch (error) {
      parentPort.postMessage({ id, error: error.message });
    }
  });
}
