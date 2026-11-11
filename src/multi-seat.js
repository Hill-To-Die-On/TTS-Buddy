import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';

// Several people and Buddies at one table: the Node side of protocol version 2 (docs/multi-seat.md).
//
// One loop serves every Buddy seat. Each tick it polls the public view, and for each Buddy seat in waitingFor it
// asks that seat's own player, using only that seat's view, then sends the act. One act at a time.
//
// The safety rules of version 1 hold for each seat: Buddy never acts while it or the table is paused, drops a
// decision that went stale while it was thinking, and re-sends an unclear act with the same request ID until the
// table answers. A pause stops every seat.
//
// Asking another player: an action marked needsConsentFrom waits for that seat's yes. A Buddy seat's own player
// answers; a person answers on the table or with yes <colour> / no <colour> in the Buddy window. Nothing happens
// until the answer comes, and a no means the asking seat chooses again without that action.
//
// The game adapter supplies the game's views and words (src/horrified.js for Horrified). playerFor(colour) gives
// a Buddy seat its player: { label, choose(view, {optional}) -> actionId or null, agree(view, request) -> boolean }.

const roles = new Set(['person', 'buddy', 'empty']);
const settled = reply => reply !== null && (reply.ok === false || ['applied', 'rejected', 'stale', 'needs-consent'].includes(reply.result));
const reasonText = reply => {
  const reason = typeof reply?.reason === 'string' ? reply.reason : typeof reply?.error === 'string' ? reply.error : '';
  const plain = reason.replace(/[\x00-\x1f\x7f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 200);
  return plain ? ': ' + plain : '';
};
const agentMissing = error => error?.agentMissing === true;

export const multiSeatCommands = ['start', 'seats', 'seat <colour> <person|buddy|empty>', 'takeover <colour>', 'release <colour>',
  'yes <colour>', 'no <colour>', 'done', 'pause', 'resume', 'status', 'memory', 'stop'];
const help = 'Commands: ' + multiSeatCommands.join(', ') + '.';

// "Red=person,Blue=buddy" (a Buddy seat may name its player: Blue=buddy:rules). Returns {assign, players} or throws
// with a plain reason.
export function parseSeats(text, knownColours) {
  const assign = {};
  const players = {};
  for (const part of String(text ?? '').split(',').map(entry => entry.trim()).filter(Boolean)) {
    const match = /^([A-Za-z]+)=(person|buddy|empty)(?::(rules|model|assistant))?$/i.exec(part);
    if (!match) throw Error(`"${part}" is not a seat. Write each as Colour=person, Colour=buddy or Colour=empty, for example Red=person,Blue=buddy.`);
    const colour = match[1][0].toUpperCase() + match[1].slice(1).toLowerCase();
    if (knownColours && !knownColours.includes(colour)) throw Error(`${colour} is not a seat colour. The colours are ${knownColours.join(', ')}.`);
    assign[colour] = match[2].toLowerCase();
    if (match[3]) players[colour] = match[3].toLowerCase();
  }
  return { assign, players };
}

export class MultiSeatSession {
  constructor(client, adapter, {
    playerFor, log = () => {}, record = () => {}, strain, assign = {}, maxResends = 3, maxRejections = 3, maxPollFailures = 5,
  }) {
    this.client = client;
    this.adapter = adapter;
    this.playerFor = playerFor;
    this.log = log;
    this.record = record;
    this.strain = strain;
    this.maxResends = maxResends;
    this.maxRejections = maxRejections;
    this.maxPollFailures = maxPollFailures;
    this.assign = { ...assign };
    this.assignPending = Object.keys(this.assign).length > 0;
    this.mode = 'running';
    this.generation = 0;
    this.stopped = false;
    this.lost = false;
    this.view = null;
    this.pendingAct = null;
    this.pendingConsent = null;
    this.controls = [];
    this.rejections = 0;
    this.pollFailures = 0;
    this.unreadable = false;
    this.matchId = null;
    this.lastSeq = -Infinity;
    this.passed = new Set();
    this.declined = new Set();
    this.said = new Set();
    this.players = new Map();
    this.introduced = new Set();
    this.staleDrops = 0;
  }

  pause() {
    this.mode = 'paused';
    this.generation++;
  }

  resume() {
    this.mode = 'running';
    this.generation++;
    this.rejections = 0;
    if (this.pendingAct) this.pendingAct.attempts = 0;
    this.strain?.reset();
  }

  backOff(reason) {
    if (!reason || this.mode !== 'running') return;
    this.pause();
    this.log(reason);
  }

  async call(request) {
    if (!this.strain) return this.client.call(request);
    const started = this.strain.now();
    try {
      return await this.client.call(request);
    } finally {
      this.backOff(this.strain.call(this.strain.now() - started));
    }
  }

  async exchange(request) {
    try {
      return await this.call(request);
    } catch (error) {
      if (agentMissing(error)) this.lost = true;
      return null;
    }
  }

  // Each line says which seat it is about, once per situation.
  once(key, line) {
    if (this.said.has(key)) return;
    this.said.add(key);
    this.log(line);
  }

  label(colour) {
    return this.view ? this.adapter.label(this.view, colour) : colour;
  }

  player(colour) {
    if (!this.players.has(colour)) this.players.set(colour, this.playerFor(colour));
    return this.players.get(colour);
  }

  // Commands from the Buddy window. Table commands are queued so there is still only one request in flight.
  command(input) {
    const words = String(input).trim().split(/\s+/);
    const name = (words[0] ?? '').toLowerCase();
    const colour = words[1] ? words[1][0].toUpperCase() + words[1].slice(1).toLowerCase() : null;
    const seats = this.view?.seats ?? [];
    const known = colour && seats.some(seat => seat.colour === colour);
    const needSeat = () => {
      if (!colour) this.log(`Say which seat, for example ${name} Blue.`);
      else if (!known) this.log(`${colour} is not a seat at this table. ${this.seatsLine()}`);
      return colour && known;
    };
    switch (name) {
      case 'stop':
      case 'quit':
        this.stopped = true;
        return;
      case 'status':
        this.log(this.view ? this.adapter.describe(this.view) : 'Buddy has no view of the table yet.');
        return;
      case 'seats':
        this.log(this.seatsLine());
        return;
      case 'seat': {
        const role = (words[2] ?? '').toLowerCase();
        if (!needSeat()) return;
        if (!roles.has(role)) {
          this.log('Say person, buddy or empty, for example seat Blue buddy.');
          return;
        }
        if (this.view && this.view.phase !== 'setup') {
          this.log('Seats are fixed once the game has started. Use takeover or release to swap a Buddy seat with the person at the computer.');
          return;
        }
        this.assign[colour] = role;
        this.assignPending = true;
        return;
      }
      case 'takeover':
      case 'release':
        if (!needSeat()) return;
        this.queue(name, { seat: colour });
        return;
      case 'yes':
      case 'no':
        if (!needSeat()) return;
        this.queue(name, { seat: colour });
        return;
      case 'done': {
        // The table knows whose turn it is and turns down a done that doesn't fit. Buddy's own view may be a moment
        // behind, so it names the person whose turn it shows, or the only person at the table, or the colour typed.
        const people = seats.filter(entry => entry.controller === 'person');
        const turn = this.view?.turn && people.find(entry => entry.colour === this.view.turn.seat);
        const seat = colour ? people.find(entry => entry.colour === colour) : turn ?? (people.length === 1 ? people[0] : null);
        if (!seat) {
          this.log(people.length ? `Say whose turn is done, for example done ${people[0].colour}.` : 'Nobody at this table is a person, so there is nothing to say done to.');
          return;
        }
        this.queue('done', { seat: seat.colour });
        return;
      }
      case 'start':
        this.queue('start');
        return;
      case 'pause':
        this.pause();
        this.log('Buddy paused every Buddy seat. Type resume to carry on.');
        this.queue('pause');
        return;
      case 'resume':
        this.resume();
        this.log('Buddy resumed and will look at the table again.');
        this.queue('resume');
        return;
      default:
        this.log(help);
    }
  }

  queue(command, fields = {}) {
    this.controls.push({ command, attempts: 0, request: { op: 'control', requestId: randomUUID(), command, ...fields } });
  }

  seatsLine() {
    const seats = this.view?.seats;
    if (!seats?.length) return 'Buddy has not seen the seats yet.';
    const shown = seats.map(seat => {
      const role = this.view.phase === 'setup' && this.assign[seat.colour] ? this.assign[seat.colour] : seat.controller;
      const who = role === 'buddy' ? 'Buddy' : role;
      return `${seat.colour} ${who}${role !== 'empty' && seat.hero ? ` (${this.adapter.heroName(seat.hero)})` : ''}`;
    });
    return `Seats: ${shown.join(', ')}.`;
  }

  async flushControls() {
    while (this.controls.length) {
      const item = this.controls[0];
      const reply = await this.exchange(item.request);
      if (!settled(reply)) {
        item.attempts++;
        if (item.attempts >= this.maxResends) {
          this.controls.shift();
          this.log(`The table did not confirm ${item.command}. Check the table before typing it again.`);
        }
        return;
      }
      this.controls.shift();
      const about = item.request.seat ? ` for ${item.request.seat}` : '';
      if (reply.ok && reply.result === 'applied') this.log(`The table accepted ${item.command}${about}.`);
      else this.log(`The table turned down ${item.command}${about}${reasonText(reply)}.`);
    }
  }

  // Seats chosen at start-up or in the Buddy window go to the table before the game starts.
  async sendSeats() {
    if (!this.assignPending || this.view?.phase !== 'setup') return;
    const reply = await this.exchange({ op: 'seats', assign: this.assign });
    if (!settled(reply) && !reply?.ok) return;
    this.assignPending = false;
    if (reply.ok === false) this.log(`The table turned down the seats${reasonText(reply)}.`);
    await this.poll();
    this.log(this.seatsLine());
  }

  async poll() {
    let raw;
    try {
      raw = await this.call({ op: 'public' });
    } catch (error) {
      this.pollFailures++;
      if (agentMissing(error)) this.lost = true;
      if (this.pollFailures === 2) this.log('Buddy lost contact with the table and is trying again.');
      if (this.pollFailures >= this.maxPollFailures) this.lost = true;
      return null;
    }
    this.pollFailures = 0;
    let view;
    try {
      view = this.adapter.validatePublic(raw);
    } catch {
      if (!this.unreadable) this.log('The table sent a view Buddy could not read, so Buddy is taking no actions.');
      this.unreadable = true;
      return null;
    }
    this.unreadable = false;
    this.observe(view);
    this.view = view;
    return view;
  }

  // Only ever this seat's own view, checked to be that seat's.
  async seatView(colour) {
    let raw;
    try {
      raw = await this.call({ op: 'view', seat: colour });
    } catch (error) {
      if (agentMissing(error)) this.lost = true;
      return null;
    }
    try {
      return this.adapter.validateSeatView(raw, colour);
    } catch {
      if (!this.unreadable) this.log(`The table sent a view for ${colour} that Buddy could not read, so Buddy is taking no actions.`);
      this.unreadable = true;
      return null;
    }
  }

  observe(view) {
    if (view.matchId !== this.matchId) {
      this.matchId = view.matchId;
      this.lastSeq = -Infinity;
    }
    for (const item of [...view.announcements].sort((a, b) => a.seq - b.seq)) {
      if (item.seq <= this.lastSeq) continue;
      this.lastSeq = item.seq;
      if (item.text) this.log(item.text);
    }
    if (view.status === 'attention') this.once(`attention:${view.note}`, view.note ? `Buddy needs you at the table: ${view.note}` : 'Buddy needs you at the table.');
    // Each Buddy seat says which player it uses, the first time it is seen.
    for (const seat of view.seats) {
      if (seat.controller === 'buddy' && !this.introduced.has(seat.colour)) {
        this.introduced.add(seat.colour);
        this.log(`${this.adapter.label(view, seat.colour)} will use ${this.player(seat.colour).label}.`);
      }
    }
    if (view.phase === 'finished') {
      const key = `${view.matchId}:finish`;
      if (!this.said.has(key)) {
        this.said.add(key);
        this.log(this.adapter.finishLine(view));
        this.record(this.adapter.finishRecord(view));
      }
    }
  }

  canAct(view) {
    return this.mode === 'running' && view.status === 'running' && !view.busy && view.phase !== 'finished' && view.phase !== 'setup';
  }

  async tick() {
    if (this.mode === 'running') this.backOff(await this.strain?.memory());
    await this.flushControls();
    if (this.pendingAct && this.mode === 'running') {
      await this.sendAct();
      return;
    }
    const view = await this.poll();
    if (!view) return;
    await this.sendSeats();
    if (view.phase === 'setup') {
      this.once(`setup:${view.matchId}`, 'Horrified has not started yet. Choose the seats on the table or with seat <colour> <role>, then type start.');
      return;
    }
    if (!this.canAct(view)) return;
    if (this.pendingConsent) {
      await this.followConsent(view);
      return;
    }
    for (const wait of view.waitingFor) {
      const seat = view.seats.find(entry => entry.colour === wait.seat);
      if (!seat) continue;
      if (seat.controller === 'person') {
        if (wait.kind === 'turn') {
          this.once(`turn:${view.matchId}:${view.round}:${seat.colour}`, `It's ${this.label(seat.colour)}'s turn. Play it on the table, then type done.`);
        }
        if (wait.kind === 'consent') this.once(`consent:${view.consent?.id}`, `Waiting for ${seat.colour} to say yes or no on the table, or type yes ${seat.colour} or no ${seat.colour}.`);
        continue;
      }
      if (seat.controller !== 'buddy' || wait.kind === 'start' || wait.kind === 'consent') continue;
      const acted = await this.serve(seat.colour, wait, view);
      if (acted || this.mode !== 'running' || this.lost) return;
    }
  }

  // Asks one Buddy seat's player and acts. Returns true once a request went to the table (or the turn changed).
  async serve(colour, wait, publicView) {
    const optional = wait.kind === 'perk';
    const key = `${colour}@${publicView.matchId}:${publicView.revision}`;
    if (optional && this.passed.has(key)) return false;
    const view = await this.seatView(colour);
    if (!view) return true;
    if (view.revision !== publicView.revision || view.matchId !== publicView.matchId) return true;
    const offered = view.legalActions.filter(action => !this.declined.has(`${view.revision}:${action.id}`));
    if (!offered.length && !view.decision) {
      this.passed.add(key);
      return false;
    }
    const low = await this.strain?.memory();
    if (low) {
      this.backOff(low);
      return true;
    }
    const generation = this.generation;
    let actionId;
    try {
      actionId = await this.player(colour).choose({ ...view, legalActions: offered }, { optional });
    } catch (error) {
      this.pause();
      this.log(error?.pauseMessage ?? `Buddy paused because it could not choose a move for ${colour}. Check the table, then type resume.`);
      return true;
    }
    if (this.generation !== generation || this.mode !== 'running') return true;
    if (actionId === null || actionId === undefined) {
      if (optional) {
        this.passed.add(key);
        return false;
      }
      this.pause();
      this.log(`Buddy paused because it found no move for ${colour}. Check the table, then type resume.`);
      return true;
    }
    const action = [...offered, ...(view.decision?.options ?? [])].find(entry => entry.id === actionId);
    if (!action) {
      this.pause();
      this.log(`Buddy paused because its choice for ${colour} was not one of the moves on offer. Type resume to try again.`);
      return true;
    }
    let consent;
    if (action.needsConsentFrom) {
      const answer = await this.askConsent(colour, action, view);
      if (answer === 'wait') return true;
      if (answer !== 'yes') return true;
      consent = 'yes';
    }
    // The table may have moved on while Buddy was thinking. Look again before acting.
    const fresh = await this.poll();
    if (!fresh || this.generation !== generation || !this.canAct(fresh)) return true;
    if (fresh.matchId !== view.matchId || fresh.revision !== view.revision) {
      this.staleDrops++;
      this.log(`${this.label(colour)}'s choice went out of date while Buddy was thinking, so it will look again.`);
      return true;
    }
    this.pendingAct = {
      colour, action, view, attempts: 0,
      request: { op: 'act', requestId: randomUUID(), seat: colour, matchId: view.matchId, revision: view.revision, actionId, ...(consent && { consent }) },
    };
    await this.sendAct();
    return true;
  }

  // 'yes', 'no', or 'wait' while a person is asked on the table.
  async askConsent(colour, action, view) {
    const other = view.seats.find(seat => seat.colour === action.needsConsentFrom);
    const text = this.adapter.consentText(view, action);
    if (other?.controller === 'buddy') {
      const theirs = await this.seatView(other.colour);
      let yes = false;
      try {
        yes = theirs ? await this.player(other.colour).agree(theirs, { from: colour, action, text }) === true : false;
      } catch {
        yes = false;
      }
      if (yes) {
        this.log(`${this.label(other.colour)} agreed to let ${this.label(colour)} ${text}.`);
        return 'yes';
      }
      this.log(`${this.label(other.colour)} said no, so ${this.label(colour)} will choose again.`);
      this.declined.add(`${view.revision}:${action.id}`);
      return 'no';
    }
    if (other?.controller !== 'person') {
      this.declined.add(`${view.revision}:${action.id}`);
      return 'no';
    }
    const reply = await this.exchange({ op: 'control', requestId: randomUUID(), command: 'ask', seat: other.colour, from: colour, actionId: action.id });
    if (!reply?.ok || reply.result !== 'applied') {
      this.log(`The table could not ask ${other.colour}${reasonText(reply)}, so ${this.label(colour)} will choose again.`);
      this.declined.add(`${view.revision}:${action.id}`);
      return 'no';
    }
    this.pendingConsent = { colour, action, view, to: other.colour };
    this.log(`${this.label(colour)} asks ${this.label(other.colour)} to let it ${text}. Answer with the buttons on the table, or type yes ${other.colour} or no ${other.colour}.`);
    return 'wait';
  }

  // While a person is asked, nobody acts. A yes sends the action with their consent; a no means choosing again.
  async followConsent(view) {
    const pending = this.pendingConsent;
    const asked = view.consent;
    if (!asked || asked.actionId !== pending.action.id || asked.from !== pending.colour) {
      this.pendingConsent = null;
      return;
    }
    if (asked.answer === null) return;
    this.pendingConsent = null;
    if (asked.answer === 'no') {
      this.log(`${pending.to} said no, so ${this.label(pending.colour)} will choose again.`);
      this.declined.add(`${pending.view.revision}:${pending.action.id}`);
      this.queue('withdraw', { seat: pending.colour });
      return;
    }
    this.log(`${pending.to} said yes.`);
    this.pendingAct = {
      colour: pending.colour, action: pending.action, view: pending.view, attempts: 0,
      request: {
        op: 'act', requestId: randomUUID(), seat: pending.colour, matchId: pending.view.matchId, revision: pending.view.revision,
        actionId: pending.action.id, consent: 'yes',
      },
    };
    await this.sendAct();
  }

  async sendAct() {
    const pending = this.pendingAct;
    const reply = await this.exchange(pending.request);
    if (!settled(reply)) {
      pending.attempts++;
      if (pending.attempts >= this.maxResends) {
        this.pause();
        this.log(`Buddy paused because the table did not confirm ${pending.colour}'s last move. Check the table, then type resume. ` +
          'Buddy will ask about that same move again before doing anything else.');
      }
      return;
    }
    this.pendingAct = null;
    if (reply.ok && reply.result === 'applied') {
      this.rejections = 0;
      this.log(`${this.label(pending.colour)} ${this.adapter.actionText(pending.view, pending.action)}.`);
      this.record(this.adapter.actRecord(pending.view, pending.colour, pending.action));
      return;
    }
    if (reply.result === 'stale') {
      this.staleDrops++;
      this.log(`${this.label(pending.colour)}'s choice went out of date at the table, so it will look again.`);
      return;
    }
    this.rejections++;
    this.log(`The table turned down ${pending.colour}'s move${reasonText(reply)}. Buddy will look again.`);
    if (this.rejections >= this.maxRejections) {
      this.pause();
      this.log('Buddy paused because the table keeps turning down its moves. Check the table, then type resume.');
    }
  }

  async run({ pollMs = 1000, sleep = delay } = {}) {
    while (!this.stopped && !this.lost) {
      await this.tick();
      if (this.stopped || this.lost) break;
      await sleep(pollMs);
    }
    if (this.stopped && !this.lost) await this.poll();
    return this.lost ? 'lost' : 'stopped';
  }
}
