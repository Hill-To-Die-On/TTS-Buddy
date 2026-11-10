export function historyRecord(s,time=new Date().toISOString()) {
 return {time,matchId:s.matchId,revision:s.revision,phase:s.phase,activeSeat:s.activeSeat,scores:{human:s.scores.human,buddy:s.scores.buddy},status:s.status,lastAction:s.lastAction?{seat:s.lastAction.seat,card:s.lastAction.card,effect:s.lastAction.effect}:null,winner:s.winner || null};
}

// Flamme Rouge records are built from public fields of a validated view only. Cards in the moves were
// turned over at the reveal. Nothing from `you` (Buddy's hand, face-down cards or decks) is written.
export function flammeRougeRound(view, time = new Date().toISOString()) {
  const round = view.lastRound;
  return {
    time, game: 'flamme-rouge', type: 'round', matchId: view.matchId, revision: view.revision, round: round.round,
    moves: round.moves.map(move => ({ rider: move.rider, card: move.card, from: move.from, to: move.to })),
    exhausted: [...round.exhausted],
    winner: view.winner ?? null,
  };
}

export function flammeRougeFinish(view, time = new Date().toISOString()) {
  return {
    time, game: 'flamme-rouge', type: 'finish', matchId: view.matchId, revision: view.revision, round: view.round,
    winner: view.winner, finishOrder: view.finishOrder ? [...view.finishOrder] : null,
    positions: view.riders.map(rider => ({ rider: rider.id, pos: rider.pos })),
  };
}
