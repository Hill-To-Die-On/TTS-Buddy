// A fake Horrified table agent speaking protocol version 2 (docs/multi-seat.md), around the real rules logic
// through the bench engine (test/bench/horrified-engine.lua). It answers hello, seats, public, view, act and
// control as the contract says, records every request, and lets a test play a person's turn on the "table".
import { HorrifiedEngine, heroSeats } from './bench/horrified-engine.mjs';

const colourOrder = ['Yellow', 'Blue', 'Orange', 'Pink', 'Green', 'Red', 'Purple'];
const roles = new Set(['person', 'buddy', 'empty']);

export class FakeHorrified {
  // seats: the starting assignment, in turn order; any colour not listed is empty.
  constructor({ seats = { Red: 'person', Blue: 'buddy', Yellow: 'buddy', Orange: 'buddy' }, order, monsters = ['dracula', 'wolfman'], seed = 7, position = {}, started = false } = {}) {
    this.engine = new HorrifiedEngine();
    this.assign = Object.fromEntries(colourOrder.map(colour => [colour, seats[colour] ?? 'empty']));
    this.order = order ?? Object.keys(seats);
    this.monsters = monsters;
    this.seed = seed;
    this.position = position;
    this.started = started;
    this.requests = [];
    this.receipts = new Map();
    this.acts = [];
    this.viewsServed = [];
    this.controls = [];
    this.build();
  }

  build() {
    const playing = [...this.order, ...colourOrder.filter(colour => !this.order.includes(colour))].filter(colour => this.assign[colour] !== 'empty');
    // Before anyone sits down there is no game yet: a placeholder stands in until the seats are chosen.
    const seats = playing.length ? playing.map(colour => ({ colour, controller: this.assign[colour] })) : [{ colour: 'Yellow', controller: 'empty' }];
    this.engine.newGame({ seed: this.seed, monsters: this.monsters, started: this.started && playing.length > 0, ...this.position, seats });
  }

  seats() {
    return colourOrder.map(colour => ({ colour, controller: this.assign[colour], hero: heroSeats[colour], team: 'heroes' }));
  }

  public() {
    return { ...this.engine.public(), seats: this.seats() };
  }

  view(seat) {
    return { ...this.engine.view(seat), seats: this.seats() };
  }

  // The person at a seat plays on the table: the test picks one of that seat's actions.
  personPlays(colour, pick) {
    const view = this.view(colour);
    const action = pick(view);
    if (!action) return 'none';
    return this.engine.act(colour, action.id, 'yes', true);
  }

  answerOnTable(colour, answer) {
    return this.engine.answer(colour, answer);
  }

  handle(request) {
    this.requests.push(request);
    if (request.op === 'hello') {
      return { ok: true, protocol: request.protocol, agent: 'fake-horrified 1', game: 'horrified', protocols: [1, 2], table: { matched: true, problems: {} } };
    }
    if (request.protocol !== 2) return { ok: false, error: 'Unsupported protocol' };
    switch (request.op) {
      case 'seats': {
        if (this.started) return { ok: false, protocol: 2, error: 'Seats are fixed once the game has started.' };
        for (const [colour, role] of Object.entries(request.assign ?? {})) {
          if (!(colour in this.assign) || !roles.has(role)) return { ok: false, protocol: 2, error: `No seat ${colour} ${role}.` };
        }
        Object.assign(this.assign, request.assign ?? {});
        for (const colour of Object.keys(request.assign ?? {})) if (!this.order.includes(colour)) this.order.push(colour);
        this.build();
        return { ok: true, protocol: 2, seats: this.seats() };
      }
      case 'public':
        return this.public();
      case 'view':
        if (!(request.seat in this.assign)) return { ok: false, protocol: 2, error: 'No such seat.' };
        this.viewsServed.push(request.seat);
        return this.view(request.seat);
      case 'act':
      case 'control': {
        if (this.receipts.has(request.requestId)) return this.receipts.get(request.requestId);
        const result = { ok: true, protocol: 2, ...(request.op === 'act' ? this.act(request) : this.control(request)), revision: this.engine.public().revision };
        this.receipts.set(request.requestId, result);
        return result;
      }
      default:
        return { ok: false, protocol: 2, error: 'Unknown op' };
    }
  }

  act(request) {
    this.acts.push(request);
    const pub = this.engine.public();
    if (this.assign[request.seat] !== 'buddy') return { result: 'rejected', reason: 'That seat is not a Buddy seat.' };
    if (request.matchId !== pub.matchId) return { result: 'rejected', reason: 'Another match.' };
    if (request.revision !== pub.revision) return { result: 'stale', reason: 'The table has moved on.' };
    const result = this.engine.act(request.seat, request.actionId, request.consent ?? null);
    return result === 'applied' ? { result } : { result, reason: result === 'needs-consent' ? 'That needs another player\'s yes.' : 'That move is not available now.' };
  }

  control(request) {
    this.controls.push(request);
    const reject = reason => ({ result: 'rejected', reason });
    const ok = value => value === 'applied' ? { result: 'applied' } : reject('Not now.');
    switch (request.command) {
      case 'start':
        if (this.started) return reject('The game has already started.');
        this.started = true;
        this.build();
        return { result: 'applied' };
      case 'pause':
      case 'resume':
      case 'done':
        return ok(this.engine.control(request.command, request.seat));
      case 'ask':
        return ok(this.engine.ask(request.from, request.seat, request.actionId));
      case 'yes':
      case 'no':
        return ok(this.engine.answer(request.seat, request.command));
      case 'withdraw':
        return ok(this.engine.withdraw(request.seat));
      case 'takeover':
        if (this.assign[request.seat] !== 'buddy') return reject('Only a Buddy seat can be taken over.');
        this.assign[request.seat] = 'person';
        return ok(this.engine.setController(request.seat, 'person'));
      case 'release':
        if (this.assign[request.seat] !== 'person') return reject('Only a taken-over seat can be released.');
        this.assign[request.seat] = 'buddy';
        return ok(this.engine.setController(request.seat, 'buddy'));
      default:
        return reject('Unknown command.');
    }
  }
}
