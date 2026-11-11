import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';

// Several people and Buddies at one table: the Node side of protocol version 2 (docs/multi-seat.md, with the
// changes made while building the Horrified agent).
//
// One loop serves every Buddy seat. Each tick it polls the public view, and for each Buddy seat in waitingFor it
// asks that seat's own player, using only that seat's view, then sends the act. One act at a time.
//
// The safety rules of version 1 hold for each seat: Buddy never acts while it or the table is paused or busy, drops
// a decision that went stale while it was thinking, and re-sends an unclear act with the same request ID until the
// table answers. A pause stops every seat.
//
// Asking another player: an action marked needsConsentFrom answers 'waiting', and the table asks the other seat
// (one after another if there are several). A Buddy seat answers through its own decision of kind consent; a person
// answers on the table or with yes <colour> / no <colour>. After a no the asking seat chooses again without it.
// Outside its turn a seat that could play a Perk is offered pass; a Buddy passes unless playing one is clearly good.
//
// The game adapter supplies the game's views and words (src/horrified.js for Horrified). playerFor(colour) gives a
// Buddy seat its player: { label, choose(view, {optional}) -> actionId or null, agree(view, request) -> boolean }.
// onLearned(learnedItems) hears what the table was told it couldn't read; remembered items are taught to the table
// at the start of each game.

const roles = new Set(['person', 'buddy', 'empty']);
const settled = reply => reply !== null && (reply.ok === false || ['applied', 'rejected', 'waiting'].includes(reply.result));
const reasonText = reply => {
  const reason = typeof reply?.reason === 'string' ? reply.reason : typeof reply?.error === 'string' ? reply.error : '';
  const plain = reason.replace(/[\x00-\x1f\x7f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 200);
  return plain ? ': ' + plain : '';
};
const agentMissing = error => error?.agentMissing === true;
const capitalise = name => name ? name[0].toUpperCase() + name.slice(1).toLowerCase() : name;

export const multiSeatCommands = ['start', 'seats', 'seat <colour> <person|buddy|empty>', 'takeover <colour>', 'release <colour>',
  'yes <colour>', 'no <colour>', 'answer <colour> <number>', 'done', 'learn <item> <number>', 'pause', 'resume', 'status', 'memory', 'stop'];
const help = 'Commands: ' + multiSeatCommands.join(', ') + '.';

// "Red=person,Blue=buddy" (a Buddy seat may name its player: Blue=buddy:rules). Returns {assign, players} or throws
// with a plain reason.
export function parseSeats(text, knownColours) {
  const assign = {};
  const players = {};
  for (const part of String(text ?? '').split(',').map(entry => entry.trim()).filter(Boolean)) {
    const match = /^([A-Za-z]+)=(person|buddy|empty)(?::(rules|model|assistant))?$/i.exec(part);
    if (!match) throw Error(`"${part}" is not a seat. Write each as Colour=person, Colour=buddy or Colour=empty, for example Red=person,Blue=buddy.`);
    const colour = capitalise(match[1]);
    if (knownColours && !knownColours.includes(colour)) throw Error(`${colour} is not a seat colour. The colours are ${knownColours.join(', ')}.`);
    assign[colour] = match[2].toLowerCase();
    if (match[3]) players[colour] = match[3].toLowerCase();
  }
  return { assign, players };
}

// "dracula,creature": the game options for control start. Throws with a plain reason.
export function parseMonsters(text, known) {
  const monsters = String(text ?? '').split(',').map(entry => entry.trim().toLowerCase()).filter(Boolean);
  if (!monsters.length) throw Error(`Say which Monsters, for example --monsters dracula,creature. The Monsters are ${known.join(', ')}.`);
  for (const monster of monsters) {
    if (!known.includes(monster)) throw Error(`${monster} is not a Monster Buddy knows. The Monsters are ${known.join(', ')}.`);
  }
  if (new Set(monsters).size !== monsters.length) throw Error('Each Monster can only be chosen once.');
  return monsters;
}

export class MultiSeatSession {
  constructor(client, adapter, {
    playerFor, log = () => {}, record = () => {}, strain, assign = {}, options = {}, remembered = {}, onLearned = () => {},
    maxResends = 3, maxRejections = 3, maxPollFailures = 5,
  }) {
    this.client = client;
    this.adapter = adapter;
    this.playerFor = playerFor;
    this.log = log;
    this.record = record;
    this.strain = strain;
    this.options = options;
    this.remembered = remembered;
    this.onLearned = onLearned;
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
    this.asking = null;
    this.controls = [];
    this.rejections = 0;
    this.pollFailures = 0;
    this.unreadable = false;
    this.matchId = null;
    this.lastSeq = -Infinity;
    this.declined = new Set();
    this.said = new Set();
    this.players = new Map();
    this.introduced = new Set();
    this.taught = new Set();
    this.learnedSeen = '';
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
    const colour = words[1] ? capitalise(words[1]) : null;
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
        if (this.view && this.view.phase !== 'seating') {
          this.log('Seats are fixed once the game has started. Use takeover or release to swap a Buddy seat with the person at the computer.');
          return;
        }
        this.assign[colour] = role;
        this.assignPending = true;
        return;
      }
      case 'takeover':
      case 'release':
      case 'yes':
      case 'no':
        if (!needSeat()) return;
        this.queue(name, { seat: colour });
        return;
      case 'answer': {
        const option = Number(words[2]);
        if (!needSeat()) return;
        if (!Number.isInteger(option) || option < 1) {
          this.log(`Say the number of the choice, for example answer ${colour} 1.`);
          return;
        }
        this.queue('answer', { seat: colour, option });
        return;
      }
      case 'learn': {
        // learn Bear Trap 4: the last word is the number, the rest is the Item's name.
        const strength = Number(words.at(-1));
        const item = words.slice(1, -1).join(' ');
        if (!item || !Number.isInteger(strength) || strength < 1 || strength > 9) {
          this.log('Say the Item and the number on it, for example learn Bear Trap 4.');
          return;
        }
        this.queue('learn', { item, strength, how: 'typed in the Buddy window by the person at the computer' });
        return;
      }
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
      case 'start': {
        // The game options (Horrified's Monsters), and what Buddy remembers from earlier games (Item numbers the
        // table can't read), go with the start.
        const learned = Object.keys(this.remembered).length ? { learned: this.remembered } : {};
        this.queue('start', { ...this.options, ...learned });
        return;
      }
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
      const role = this.view.phase === 'seating' && this.assign[seat.colour] ? this.assign[seat.colour] : seat.controller;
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
      const about = item.request.seat ? ` for ${item.request.seat}` : item.request.item ? ` for the ${item.request.item}` : '';
      if (reply.ok && reply.result === 'applied' && item.command === 'start' && item.request.learned && reasonText(reply)) {
        // "Started; these remembered Item numbers were not used: Rifle (no such Item)."
        const detail = reasonText(reply).slice(2).replace(/^Started;\s*/i, '').replace(/^these remembered Item numbers were not used:\s*/i, '').replace(/\.$/, '');
        this.log(`The table accepted start, but could not use these remembered Item numbers: ${detail}.`);
      } else if (reply.ok && reply.result === 'applied') this.log(`The table accepted ${item.command}${about}.`);
      else this.log(`The table turned down ${item.command}${about}${reasonText(reply)}.`);
    }
  }

  // Seats chosen at start-up or in the Buddy window go to the table before the game starts.
  async sendSeats() {
    if (!this.assignPending || this.view?.phase !== 'seating') return;
    const reply = await this.exchange({ op: 'seats', assign: this.assign });
    if (!reply) return;
    this.assignPending = false;
    if (reply.ok === false || reply.result === 'rejected') this.log(`The table turned down the seats${reasonText(reply)}.`);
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
      if (!item.text) continue;
      this.log(item.text);
      // The table says when a seat said no; the asking seat then chooses again without that action.
      if (this.asking && /\bsays no\b/.test(item.text)) {
        this.declined.add(this.asking.key);
        this.asking = null;
      }
    }
    if (this.asking && !view.waitingFor.some(wait => wait.kind === 'consent')) this.asking = null;
    for (const seat of view.seats) {
      if (seat.controller === 'buddy' && !this.introduced.has(seat.colour)) {
        this.introduced.add(seat.colour);
        this.log(`${this.adapter.label(view, seat.colour)} will use ${this.player(seat.colour).label}.`);
      }
    }
    // What the table was told about Items it can't read is kept in the game's memory, and what Buddy remembers
    // from earlier games is told to the table once a game is under way.
    const learned = view.state?.learnedItems ?? {};
    const key = JSON.stringify(learned);
    if (key !== this.learnedSeen && Object.keys(learned).length) {
      this.learnedSeen = key;
      this.onLearned(learned);
    }
    for (const item of view.state?.unknownItems ?? []) {
      const known = this.remembered[item.name];
      if (known && !this.taught.has(item.name)) {
        this.taught.add(item.name);
        this.queue('learn', { item: item.name, strength: known.strength, how: `remembered from an earlier game (${known.how})` });
      }
    }
    if (view.phase === 'finished') {
      const finish = `${view.matchId}:finish`;
      if (!this.said.has(finish)) {
        this.said.add(finish);
        this.log(this.adapter.finishLine(view));
        this.record(this.adapter.finishRecord(view));
      }
    }
  }

  canAct(view) {
    return this.mode === 'running' && view.status === 'running' && !view.busy && view.phase === 'playing';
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
    if (view.phase === 'seating') {
      this.once(`seating:${view.matchId}`, 'Horrified has not started yet. Choose the seats on the table or with seat <colour> <role>, then type start.');
      return;
    }
    if (!this.canAct(view)) return;
    // Seats that could play a Perk out of turn answer first: each passes once a round, so the seat whose turn it is,
    // which acts every tick, doesn't keep them waiting.
    const waits = [...view.waitingFor.filter(wait => wait.kind === 'perk'), ...view.waitingFor.filter(wait => wait.kind !== 'perk')];
    const controllerOf = colour => view.seats.find(entry => entry.colour === colour)?.controller;
    // People hear what they're waited for first; that needs no request to the table.
    for (const wait of waits) if (controllerOf(wait.seat) === 'person') this.tellPerson(view, wait.seat, wait.kind);
    for (const wait of waits) {
      const seat = view.seats.find(entry => entry.colour === wait.seat);
      if (!seat || seat.controller !== 'buddy' || wait.kind === 'learn') continue;
      const acted = await this.serve(seat.colour, wait, view);
      if (acted || this.mode !== 'running' || this.lost) return;
    }
  }

  // What a person is waited for, said once each time.
  tellPerson(view, colour, kind) {
    const who = this.label(colour);
    if (kind === 'turn') this.once(`turn:${view.matchId}:${view.round}:${colour}`, `It's ${who}'s turn. Play it on the table, then type done.`);
    if (kind === 'consent') this.once(`consent:${view.matchId}:${view.revision}:${colour}`, `Waiting for ${colour} to say yes or no on the table, or type yes ${colour} or no ${colour}.`);
    if (kind === 'decision') this.once(`decision:${view.matchId}:${view.revision}:${colour}`, `Waiting for ${colour} to choose on the table, or type answer ${colour} and the number of the choice.`);
    if (kind === 'learn') {
      for (const item of view.state?.unknownItems ?? []) {
        if (this.remembered[item.name]) continue;
        this.once(`learn:${view.matchId}:${item.name}`, `The table can't read the number on the ${item.name} (${item.colour}). ${colour} can answer on the table, or type learn ${item.name} and the number.`);
      }
    }
  }

  // Asks one Buddy seat's player and acts. Returns true once a request went to the table (or the turn changed).
  async serve(colour, wait, publicView) {
    const optional = wait.kind === 'perk';
    const view = await this.seatView(colour);
    if (!view) return true;
    if (view.revision !== publicView.revision || view.matchId !== publicView.matchId) return true;
    const turnKey = `${view.matchId}:${view.round}:${view.turn?.seat}:${view.turn?.actionsLeft}`;
    const offered = view.legalActions.filter(action => !this.declined.has(`${turnKey}:${colour}:${action.label}`));
    if (!offered.length && !view.decision) return false;
    const low = await this.strain?.memory();
    if (low) {
      this.backOff(low);
      return true;
    }
    const generation = this.generation;
    let actionId;
    try {
      if (view.decision?.kind === 'consent') {
        const agrees = await this.player(colour).agree(view, { text: view.decision.prompt });
        actionId = view.decision.options.find(option => option.answer === (agrees === true ? 'yes' : 'no'))?.id;
      } else {
        actionId = await this.player(colour).choose({ ...view, legalActions: offered }, { optional });
      }
    } catch (error) {
      this.pause();
      this.log(error?.pauseMessage ?? `Buddy paused because it could not choose a move for ${colour}. Check the table, then type resume.`);
      return true;
    }
    if (this.generation !== generation || this.mode !== 'running') return true;
    // A Buddy seat with nothing worth playing out of turn says so with pass.
    if ((actionId === null || actionId === undefined) && optional) actionId = view.legalActions.find(action => action.type === 'pass')?.id;
    if (actionId === null || actionId === undefined) {
      if (optional) return false;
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
    // The table may have moved on while Buddy was thinking. Look again before acting.
    const fresh = await this.poll();
    if (!fresh || this.generation !== generation || !this.canAct(fresh)) return true;
    if (fresh.matchId !== view.matchId || fresh.revision !== view.revision) {
      this.staleDrops++;
      this.log(`${this.label(colour)}'s choice went out of date while Buddy was thinking, so it will look again.`);
      return true;
    }
    this.pendingAct = {
      colour, action, view, attempts: 0, key: `${turnKey}:${colour}:${action.label}`,
      request: { op: 'act', requestId: randomUUID(), seat: colour, matchId: view.matchId, revision: view.revision, actionId },
    };
    await this.sendAct();
    return true;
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
    const { colour, action, view } = pending;
    if (reply.ok && reply.result === 'waiting') {
      // Another seat must agree first: the table asks it, and later views show what came of it.
      this.rejections = 0;
      this.asking = { colour, key: pending.key };
      const other = view.seats.find(seat => seat.colour === action.needsConsentFrom);
      const tail = other?.controller === 'person' ? ` Answer with the buttons on the table, or type yes ${other.colour} or no ${other.colour}.` : '';
      this.log(`${this.label(colour)} asks ${other ? this.label(other.colour) : 'another seat'} to agree: ${this.adapter.consentText(view, action)}.${tail}`);
      return;
    }
    if (reply.ok && reply.result === 'applied') {
      this.rejections = 0;
      if (action.type === 'consent') {
        this.log(action.answer === 'yes' ? `${this.label(colour)} agreed.` : `${this.label(colour)} said no.`);
        return;
      }
      if (action.type === 'pass') return;
      this.log(`${this.label(colour)} ${this.adapter.actionText(view, action)}.`);
      this.record(this.adapter.actRecord(view, colour, action));
      return;
    }
    this.rejections++;
    this.log(`The table turned down ${colour}'s move${reasonText(reply)}. Buddy will look again.`);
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
