// One worker thread for the Horrified benchmark (hr-bench.mjs): its own rules engine, playing whole games it is
// sent with the rules-based Buddy at every seat. node --test loads every file under test/, so outside a worker
// thread this does nothing.
import { isMainThread, parentPort } from 'node:worker_threads';

if (!isMainThread && parentPort) {
  const { HorrifiedEngine } = await import('./horrified-engine.mjs');
  const { chooseHorrifiedRules, defaultHorrifiedSettings, validateHorrifiedPublic, validateHorrifiedSeatView } = await import('../../src/horrified.js');
  const engine = new HorrifiedEngine();
  parentPort.on('message', ({ id, game, close }) => {
    if (close) return parentPort.close();
    try {
      parentPort.postMessage({ id, result: playGame(engine, game) });
    } catch (error) {
      parentPort.postMessage({ id, error: error.message });
    }
  });

  function playGame(engine, { seed, seats, monsters, settings = {} }) {
    const chosen = { ...defaultHorrifiedSettings, ...settings };
    engine.newGame({ seed, seats: seats.map(colour => ({ colour })), monsters, blockFromTerror: chosen.blockFromTerror });
    let actions = 0;
    let view = null;
    for (let step = 0; step < 5000; step++) {
      view = validateHorrifiedPublic(engine.public());
      if (view.phase === 'finished') break;
      // The seat whose turn it is, or the one asked to agree; seats that could only pass a Perk don't hold anyone up.
      const seat = view.waitingFor[0].seat;
      const seatView = validateHorrifiedSeatView(engine.view(seat), seat);
      const actionId = chooseHorrifiedRules(seatView, chosen);
      const action = [...seatView.legalActions, ...(seatView.decision?.options ?? [])].find(entry => entry.id === actionId);
      const result = engine.act(seat, actionId);
      if (result !== 'applied' && result !== 'waiting') throw Error(`seed ${seed}: the engine said ${result} to ${JSON.stringify(action)}`);
      actions++;
    }
    const state = engine.state();
    const left = view.state.monsters.filter(monster => !monster.defeated && monster.name !== 'bride').length;
    return {
      seed, seats, monsters, won: state.phase === 'won', reason: state.reason, turns: state.turns, terror: state.terror, actions,
      defeated: monsters.length - left, events: state.events,
    };
  }
}
