// A fake of Buddy's in-game agent that speaks protocol version 1 (docs/workshop-attach.md) over a
// small, simplified race: no slipstream, no exhaustion cards in the decks, and scripted human play.
// It's enough to drive the Node loop through placement, energy, moving and the finish.
import { handledRequest, missingAgentReply } from './mock-tts.js';

const kinds = ['R', 'S'];
const buddyCycles = { R: [3, 4, 5, 6, 7], S: [2, 3, 4, 5, 9] };

export class FakeFlammeRouge {
  constructor({
    track = { length: 48, startArea: 5, finishLine: 43 },
    humanSquares = { R: 4, S: 3 },
    humanCards = { R: [4, 5, 3, 6], S: [5, 2, 9, 4] },
    // For privacy tests: the human's hand, deck order and face-down cards, which a careless agent might send.
    // Two races with different hidden states and the same public play are a pair: nothing Buddy stores may differ.
    humanHidden = null,
  } = {}) {
    this.track = track;
    this.humanSquares = humanSquares;
    this.humanCards = humanCards;
    this.humanHidden = humanHidden;
    this.matchId = '';
    this.revision = 0;
    this.phase = 'setup';
    this.status = 'running';
    this.busy = false;
    this.round = 0;
    this.humanPlaced = false;
    this.riders = Object.fromEntries(['human-R', 'human-S', 'buddy-R', 'buddy-S'].map(id => [id, { pos: 0, lane: 0 }]));
    this.drawn = { R: 0, S: 0 };
    this.hand = null;
    this.committed = {};
    this.recycled = { R: [], S: [] };
    this.lastRound = null;
    this.announcements = [];
    this.seq = 0;
    this.winner = null;
    this.finishOrder = null;
    this.receipts = new Map();
    this.requests = [];
    this.applied = [];
  }

  announce(text) {
    this.announcements.push({ seq: ++this.seq, text });
    this.announcements = this.announcements.slice(-10);
  }

  ridersOn(square) {
    return Object.values(this.riders).filter(rider => rider.pos === square);
  }

  settle(id, square) {
    for (let at = square; at >= 1; at--) {
      if (this.ridersOn(at).length < 2) {
        const lanes = this.ridersOn(at).map(rider => rider.lane);
        this.riders[id].pos = at;
        this.riders[id].lane = lanes.includes(1) ? 2 : 1;
        return;
      }
    }
  }

  waitingFor() {
    if (this.phase === 'setup') return 'start';
    if (this.phase === 'placement') return this.humanPlaced ? 'buddy' : 'human-placement';
    if (this.phase === 'energy') return this.hand || kinds.some(kind => !this.committed[kind]) ? 'buddy' : 'human-cards';
    if (this.phase === 'moving') return 'table';
    return 'nothing';
  }

  legalActions() {
    if (this.status !== 'running' || this.busy || this.waitingFor() !== 'buddy') return [];
    const id = (...parts) => [this.revision, ...parts].join(':');
    if (this.phase === 'placement') {
      return kinds.filter(kind => this.riders['buddy-' + kind].pos === 0).flatMap(kind =>
        Array.from({ length: this.track.startArea }, (_, index) => index + 1)
          .filter(square => this.ridersOn(square).length < 2)
          .map(square => ({ id: id('place', kind, square), type: 'place', rider: kind, square })));
    }
    if (this.hand) {
      return this.hand.cards.map((card, index) => ({ id: id('commit', index + 1), type: 'commit', rider: this.hand.rider, slot: index + 1, card }));
    }
    return kinds.filter(kind => !this.committed[kind]).map(kind => ({ id: id('draw', kind), type: 'draw', rider: kind }));
  }

  note() {
    return {
      start: 'Type start in the Buddy window to begin.',
      'human-placement': 'Place your riders behind the start line, then type ready.',
      'human-cards': 'Put one card face down for each rider, then type reveal.',
      buddy: 'Buddy is thinking.',
      table: 'The riders are moving.',
      nothing: this.winner ? `The race is over. ${this.winner === 'buddy' ? 'Buddy' : 'You'} won.` : '',
    }[this.waitingFor()];
  }

  view() {
    // Each view is the agent's tick: pieces finish moving one view after the reveal.
    if (this.phase === 'moving' && this.busy) this.busy = false;
    else if (this.phase === 'moving') this.resolve();
    return {
      ok: true, protocol: 1, game: 'flamme-rouge', matchId: this.matchId, revision: this.revision,
      phase: this.phase, status: this.status, busy: this.busy, round: this.round, waitingFor: this.waitingFor(),
      note: this.note(), seats: { human: 'Red', buddy: 'Blue' }, track: this.track,
      riders: Object.entries(this.riders).map(([id, rider]) => ({ id, team: id.split('-')[0], kind: id.split('-')[1], ...rider })),
      humanCommitted: { R: this.phase === 'moving', S: this.phase === 'moving' },
      you: {
        ...(this.hand && { hand: { rider: this.hand.rider, cards: [...this.hand.cards] } }),
        committed: { ...this.committed },
        decks: Object.fromEntries(kinds.map(kind => [kind, { draw: 12, recycled: this.recycled[kind].length ? [...this.recycled[kind]] : {} }])),
        ...(this.humanHidden && { humanHand: [...this.humanHidden.hand], humanDecks: { ...this.humanHidden.deckOrder } }),
      },
      ...(this.humanHidden && { human: { hand: [...this.humanHidden.hand], deckOrder: { ...this.humanHidden.deckOrder }, faceDown: { ...this.humanHidden.faceDown } } }),
      legalActions: this.legalActions(),
      ...(this.lastRound && { lastRound: this.lastRound }),
      announcements: this.announcements.length ? this.announcements : {},
      ...(this.winner && { winner: this.winner, finishOrder: this.finishOrder }),
    };
  }

  resolve() {
    const cards = {};
    for (const kind of kinds) {
      cards['human-' + kind] = this.humanCards[kind][(this.round - 1) % this.humanCards[kind].length];
      cards['buddy-' + kind] = this.committed[kind];
    }
    const order = Object.keys(this.riders).sort((a, b) => this.riders[b].pos - this.riders[a].pos || this.riders[a].lane - this.riders[b].lane);
    const moves = [];
    for (const id of order) {
      const from = this.riders[id].pos;
      this.riders[id].pos = -1;
      this.settle(id, from + cards[id]);
      moves.push({ rider: id, card: cards[id], from, to: this.riders[id].pos });
    }
    const exhausted = order.filter(id => this.ridersOn(this.riders[id].pos + 1).length === 0);
    this.lastRound = { round: this.round, moves, exhausted: exhausted.length ? exhausted : {} };
    this.announce(`Round ${this.round}: Buddy played ${cards['buddy-R']} and ${cards['buddy-S']}, you played ${cards['human-R']} and ${cards['human-S']}.`);
    this.committed = {};
    this.revision++;
    const crossed = Object.keys(this.riders).filter(id => this.riders[id].pos > this.track.finishLine);
    if (crossed.length) {
      this.finishOrder = Object.keys(this.riders).sort((a, b) => this.riders[b].pos - this.riders[a].pos || this.riders[a].lane - this.riders[b].lane);
      this.winner = this.finishOrder[0].split('-')[0];
      this.phase = 'finished';
      this.announce(`${this.winner === 'buddy' ? 'Buddy' : 'You'} won the race.`);
      return;
    }
    this.round++;
    this.phase = 'energy';
  }

  act(request) {
    const legal = this.legalActions().find(action => action.id === request.actionId);
    if (this.status !== 'running' || request.matchId !== this.matchId || request.revision !== this.revision || !legal) {
      return { result: 'rejected', reason: 'That move is not available now.' };
    }
    if (legal.type === 'place') {
      this.settle('buddy-' + legal.rider, legal.square);
      if (kinds.every(kind => this.riders['buddy-' + kind].pos > 0)) {
        this.phase = 'energy';
        this.round = 1;
        this.announce('Everyone is on the start line. Round 1.');
      }
    } else if (legal.type === 'draw') {
      const cycle = buddyCycles[legal.rider];
      const cards = Array.from({ length: 4 }, (_, index) => cycle[(this.drawn[legal.rider] + index) % cycle.length]);
      this.drawn[legal.rider] += 4;
      this.hand = { rider: legal.rider, cards };
    } else {
      this.committed[legal.rider] = legal.card;
      this.recycled[legal.rider] = this.hand.cards.filter((_, index) => index !== legal.slot - 1);
      this.hand = null;
    }
    this.applied.push(request.requestId);
    this.revision++;
    return { result: 'applied' };
  }

  control(request) {
    const reject = reason => ({ result: 'rejected', reason });
    switch (request.command) {
      case 'start':
        if (this.phase !== 'setup') return reject('The race has already started.');
        this.matchId = 'fr-1794310000-123456';
        this.phase = 'placement';
        this.announce('The race is on.');
        break;
      case 'ready':
        if (this.phase !== 'placement' || this.humanPlaced) return reject('Buddy is not waiting for your riders.');
        for (const kind of kinds) this.settle('human-' + kind, this.humanSquares[kind]);
        this.humanPlaced = true;
        break;
      case 'reveal':
        if (this.waitingFor() !== 'human-cards') return reject('Buddy is not waiting for your cards.');
        this.phase = 'moving';
        this.busy = true;
        break;
      case 'pause':
        this.status = 'paused';
        break;
      case 'resume':
        this.status = 'running';
        break;
      default:
        return reject('Unknown command.');
    }
    this.revision++;
    return { result: 'applied' };
  }

  handle(request) {
    this.requests.push(request);
    if (request.protocol !== 1) return { ok: false, error: 'Unsupported protocol' };
    if (request.op === 'hello') return { ok: true, protocol: 1, agent: 'fake-agent 1', game: 'flamme-rouge', table: { matched: true, problems: {} } };
    if (request.op === 'view') return this.view();
    if (request.op !== 'act' && request.op !== 'control') return { ok: false, error: 'Unknown op' };
    if (this.receipts.has(request.requestId)) return this.receipts.get(request.requestId);
    const result = { ok: true, protocol: 1, ...(request.op === 'act' ? this.act(request) : this.control(request)), revision: this.revision };
    this.receipts.set(request.requestId, result);
    return result;
  }
}

// Wires a fake agent behind the mock TTS endpoint: the probe, the install and TTSBuddy.handle calls
// are answered as TTS 14.2.2 does: a return (5) with the request's returnID, prints (2) and error (3) messages.
export function tableHandler(agent, { drop = () => false } = {}) {
  const state = { loaded: false, installs: 0 };
  const handler = async (message, tts) => {
    if (message.messageID !== 3) return;
    const script = message.script;
    const probe = /"tts-buddy-probe:([0-9a-f-]+):"/.exec(script);
    const install = /\nreturn "(tts-buddy-installed:[0-9a-f-]+)"$/.exec(script);
    const request = handledRequest(script);
    if (probe) return tts.reply(message, `tts-buddy-probe:${probe[1]}:${state.loaded ? 'agent' : 'other'}`);
    if (install) {
      state.loaded = true;
      state.installs++;
      await tts.send({ messageID: 2, message: 'TTS Buddy agent loaded' });
      return tts.reply(message, install[1]);
    }
    if (/^-- TTS Buddy ping\n/.test(script)) return tts.reply(message, 'tts-buddy-ping');
    if (!request) return tts.fail(message, 'unexpected script');
    if (!state.loaded) return tts.reply(message, missingAgentReply(script));
    const response = agent.handle(request);
    if (drop(request)) return;
    return tts.reply(message, JSON.stringify({ ...response, callId: request.callId }));
  };
  handler.state = state;
  return handler;
}
