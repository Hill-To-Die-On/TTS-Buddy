// One worker thread for the Horrified benchmark (hr-bench.mjs): its own rules engine, playing whole games it is
// sent with one player at every seat: the Node rules-based Buddy (heuristic), the same Buddy steered by the team plan
// (plan, the teamPlan setting; docs/strategy.md phase S10) or the bench's look-ahead player.
// node --test loads every file under test/, so outside a worker thread this does nothing.
import { isMainThread, parentPort } from 'node:worker_threads';

if (!isMainThread && parentPort) {
  const { HorrifiedEngine } = await import('./horrified-engine.mjs');
  const { rulebookBag } = await import('./horrified-bags.mjs');
  const { chooseHorrifiedRules, defaultHorrifiedSettings, teamPlanStats, validateHorrifiedPublic, validateHorrifiedSeatView } = await import('../../src/horrified.js');
  const engine = new HorrifiedEngine();
  const bags = { rulebook: rulebookBag() };
  parentPort.on('message', ({ id, game, close }) => {
    if (close) return parentPort.close();
    try {
      parentPort.postMessage({ id, result: playGame(engine, game) });
    } catch (error) {
      parentPort.postMessage({ id, error: error.message });
    }
  });

  function playGame(engine, { seed, seats, monsters, settings = {}, bag = 'made-up', player = 'heuristic', weights }) {
    const chosen = { ...defaultHorrifiedSettings, ...settings, ...(player === 'plan' && { teamPlan: true }) };
    teamPlanStats.max = 0;
    const plansBefore = { ...teamPlanStats };
    engine.newGame({ seed, seats: seats.map(colour => ({ colour })), monsters, blockFromTerror: chosen.blockFromTerror, ...(bags[bag] && { items: bags[bag] }) });
    const actions = {};
    let unused = 0;
    let turns = 0;
    let view = null;
    for (let step = 0; step < 5000; step++) {
      view = validateHorrifiedPublic(engine.public());
      if (view.phase === 'finished') break;
      // The seat whose turn it is, or the one asked to agree; seats that could only pass a Perk don't hold anyone up.
      const seat = view.waitingFor[0].seat;
      const raw = engine.view(seat);
      const actionId = player === 'lookahead' ? engine.lookahead(seat, weights) : chooseHorrifiedRules(validateHorrifiedSeatView(raw, seat), chosen);
      const action = [...raw.legalActions, ...(raw.decision?.options ?? [])].find(entry => entry.id === actionId);
      actions[action?.type ?? 'none'] = (actions[action?.type ?? 'none'] ?? 0) + 1;
      if (action?.type === 'end') {
        turns++;
        unused += view.turn?.actionsLeft ?? 0;
      }
      const result = engine.act(seat, actionId);
      if (result !== 'applied' && result !== 'waiting') throw Error(`seed ${seed}: the engine said ${result} to ${JSON.stringify(action)}`);
    }
    const state = engine.state();
    const left = view.state.monsters.filter(monster => !monster.defeated && monster.name !== 'bride').length;
    return {
      seed, seats, monsters, bag, player, won: state.phase === 'won', reason: state.reason, turns: state.turns, terror: state.terror,
      defeated: monsters.length - left, events: state.events, drawn: state.drawn, progress: state.progress, villagersOut: state.villagersOut,
      actions, unusedPerTurn: turns ? unused / turns : 0,
      plans: teamPlanStats.plans - plansBefore.plans, planMs: teamPlanStats.ms - plansBefore.ms, planMax: teamPlanStats.max,
    };
  }
}
