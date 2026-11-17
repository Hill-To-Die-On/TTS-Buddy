import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { commandBlock, say, section } from './console-format.js';
import { chatCommandGroup } from './table-chat.js';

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
//
// Teaching (docs/notes/horrified-agent.md): during the tutorial and at each pause of a guided game, explain(step)
// gives Buddy's one-line note (src/tutor.js, grounded in the step's own text), sent with teach; a failed note just
// leaves the table's text. A Buddy seat's pause moves on by itself once the person has had readingMs to read it, or
// at once when they type next; a person's pause moves on with Next on the table or next. While the table holds a
// Buddy seat's move for a person's OK, ok or no answers it, and after a no that move is left out.

const roles = new Set(['person', 'buddy', 'empty']);
const settled = reply => reply !== null && (reply.ok === false || ['applied', 'rejected', 'waiting'].includes(reply.result));
const reasonText = reply => {
  const reason = typeof reply?.reason === 'string' ? reply.reason : typeof reply?.error === 'string' ? reply.error : '';
  // Every line that quotes a reason ends it with its own full stop.
  const plain = reason.replace(/[\x00-\x1f\x7f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 200).replace(/\.+$/, '').trim();
  return plain ? ': ' + plain : '';
};
const agentMissing = error => error?.agentMissing === true;
const capitalise = name => name ? name[0].toUpperCase() + name.slice(1).toLowerCase() : name;

// The commands, in the groups help shows them in (src/console-format.js).
export const multiSeatCommandGroups = [
  ['Game', ['start', 'status', 'seats', 'seat <colour> <person|buddy|empty>']],
  ['Turns', ['done', 'next', 'takeover <colour>', 'release <colour>']],
  ['Answers', ['yes <colour>', 'no <colour>', 'ok <colour>', 'answer <colour> <number>', 'learn <item> <number>']],
  ['Buddy', ['pause', 'resume', 'memory', 'stop']],
];
export const multiSeatCommands = multiSeatCommandGroups.flatMap(([, commands]) => commands);
// How long a guided pause at a Buddy seat stays on screen before Buddy moves on: time to read it, within limits.
const defaultReadingMs = text => Math.min(15000, 3000 + 50 * String(text).length);
// Before a game starts, a short moment of its own under a plain line (a game's adapter may bring its own).
const seatingLines = ['', 'Horrified has not started yet.', '  Choose the seats on the table, or with seat <colour> <role>.', '  Type start when the seats are set.'];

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
    playerFor, log = () => {}, record = () => {}, strain, assign = {}, options = {}, remembered = {}, onLearned = () => {}, onView = () => {},
    explain = null, readingMs = defaultReadingMs, now = () => Date.now(), maxResends = 3, maxRejections = 3, maxPollFailures = 5, chat = null,
    // More commands for help: groups of [title, [command, ...]], for what the game's launcher handles itself (Imperial Assault's fact).
    extraCommands = [],
  }) {
    this.client = client;
    // Buddy in the table chat (src/table-chat.js, docs/table-chat.md): read and answered once a tick, after the poll.
    this.chat = chat;
    this.extraCommands = extraCommands;
    this.explain = explain;
    this.readingMs = readingMs;
    this.now = now;
    this.explained = new Set();
    this.guideAt = null;
    this.nextNow = null;
    this.confirming = null;
    this.adapter = adapter;
    this.playerFor = playerFor;
    this.log = log;
    this.record = record;
    this.strain = strain;
    this.options = options;
    this.remembered = remembered;
    this.onLearned = onLearned;
    // Each public view, once read (Imperial Assault's campaign hook listens for answers here).
    this.onView = onView;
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

  // A moment said once: one line, or several (a heading and what goes under it).
  once(key, line) {
    if (this.said.has(key)) return;
    this.said.add(key);
    say(this.log, [].concat(line));
  }

  // The commands, in short grouped lines, with the table chat's when Buddy can chat.
  help() {
    say(this.log, commandBlock([...multiSeatCommandGroups, ...this.extraCommands, ...(this.chat ? [chatCommandGroup] : [])]));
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
    if (this.chat?.command(input)) return;
    const words = String(input).trim().split(/\s+/);
    const name = (words[0] ?? '').toLowerCase();
    const colour = words[1] ? capitalise(words[1]) : null;
    const seats = this.view?.seats ?? [];
    const known = colour && seats.some(seat => seat.colour === colour);
    const needSeat = () => {
      if (!colour) this.log(`Say which seat, for example ${name} Blue.`);
      else if (!known) {
        this.log(`${colour} is not a seat at this table.`);
        say(this.log, this.seatsLines());
      }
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
        say(this.log, this.seatsLines());
        return;
      case 'seat': {
        const role = (words[2] ?? '').toLowerCase();
        if (!needSeat()) return;
        if (!roles.has(role)) {
          this.log('Say person, buddy or empty, for example seat Blue buddy.');
          return;
        }
        if (this.view && this.view.phase !== 'seating' && this.view.phase !== 'setup') {
          this.log('Seats are fixed once the game has started. Use takeover or release to swap a Buddy seat with the person at the computer.');
          return;
        }
        this.assign[colour] = role;
        this.assignPending = true;
        return;
      }
      case 'ok':
      case 'yes':
      case 'no': {
        // While the table holds a Buddy seat's move for a person's OK, these answer it. The person may name their own
        // seat or the Buddy whose move it is.
        const asked = this.view?.waitingFor.find(wait => wait.kind === 'confirm');
        if (asked) {
          if (colour && colour !== asked.seat && colour !== this.confirming?.colour) {
            this.log(`${asked.seat} is asked to OK this move. Type ${name} ${asked.seat}.`);
            return;
          }
          this.queue(name === 'no' ? 'no' : 'yes', { seat: asked.seat }, name);
          return;
        }
        if (name === 'ok') {
          this.log('Nothing is waiting for an OK right now.');
          return;
        }
        if (!needSeat()) return;
        this.queue(name, { seat: colour });
        return;
      }
      case 'next': {
        // The tutorial moves on for everyone. A guided pause belongs to one seat: a person's goes to the table, and a
        // Buddy seat's moves on at once instead of after the reading time.
        if (this.view?.status === 'tutorial') {
          this.queue('next');
          return;
        }
        const guide = this.view?.guide;
        if (!guide) {
          this.log('Nothing is waiting for Next right now.');
          return;
        }
        if (colour && colour !== guide.seat) {
          this.log(`Next is for ${guide.seat} now.`);
          return;
        }
        if (seats.find(seat => seat.colour === guide.seat)?.controller === 'person') this.queue('next', { seat: guide.seat });
        else this.nextNow = guide.id;
        return;
      }
      case 'takeover':
      case 'release':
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
        // help, and anything that is not a command, shows the commands.
        this.help();
    }
  }

  // label: what the person typed, when that isn't the table's command (ok is the table's yes).
  queue(command, fields = {}, label = command) {
    this.controls.push({ command, label, attempts: 0, request: { op: 'control', requestId: randomUUID(), command, ...fields } });
  }

  // A heading and a line for each seat: "Red: person (the Mayor)".
  seatsLines() {
    const seats = this.view?.seats;
    if (!seats?.length) return ['Buddy has not seen the seats yet.'];
    return section('Seats', seats.map(seat => {
      const role = (this.view.phase === 'seating' || this.view.phase === 'setup') && this.assign[seat.colour] ? this.assign[seat.colour] : seat.controller;
      const who = role === 'buddy' ? 'Buddy' : role;
      return `${seat.colour}: ${who}${role !== 'empty' && seat.hero ? ` (${this.adapter.heroName(seat.hero)})` : ''}`;
    }));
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
      } else if (reply.ok && reply.result === 'applied') { if (item.label) this.log(`The table accepted ${item.label}${about}.`); }
      else this.log(`The table turned down ${item.label}${about}${reasonText(reply)}.`);
    }
  }

  // Seats chosen at start-up or in the Buddy window go to the table before the game starts.
  async sendSeats() {
    if (!this.assignPending || (this.view?.phase !== 'seating' && this.view?.phase !== 'setup')) return;
    const reply = await this.exchange({ op: 'seats', assign: this.assign });
    if (!reply) return;
    this.assignPending = false;
    if (reply.ok === false || reply.result === 'rejected') this.log(`The table turned down the seats${reasonText(reply)}.`);
    await this.poll();
    say(this.log, this.seatsLines());
  }

  // A reply the bridge dropped as too large (src/bridge.js): said once for what it was for, as no retry will read it.
  tooLarge(error, what) {
    const message = String(error?.message ?? '');
    if (!/too large/i.test(message)) return;
    const detail = /\(([^)]*)\)/.exec(message)?.[1];
    this.once(`too-large:${what}`, `The table's reply to ${what} was too large for Buddy to read${detail ? ` (${detail})` : ''}, so Buddy is taking no actions. Please tell the developers.`);
  }

  async poll() {
    let raw;
    try {
      raw = await this.call({ op: 'public' });
    } catch (error) {
      this.tooLarge(error, 'the public view');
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
    try {
      await this.onView(view);
    } catch {
      // A listener's trouble never stops the table loop.
    }
    return view;
  }

  // Only ever this seat's own view, checked to be that seat's.
  async seatView(colour) {
    let raw;
    try {
      raw = await this.call({ op: 'view', seat: colour });
    } catch (error) {
      this.tooLarge(error, `${colour}'s view`);
      if (agentMissing(error)) this.lost = true;
      return null;
    }
    // A seat view that can't be read is said once for that seat, with what could not be read (the public view reads
    // fine on every poll, so this.unreadable alone would let it be said again each time), until it reads again.
    this.unreadableSeats ??= new Map();
    try {
      const view = this.adapter.validateSeatView(raw, colour);
      this.unreadableSeats.delete(colour);
      return view;
    } catch (problem) {
      const why = String(problem?.message ?? '').replace(/^Invalid table view:?\s*/, '').replace(/[\x00-\x1f\x7f]/g, ' ').slice(0, 160);
      if (this.unreadableSeats.get(colour) !== why) {
        this.log(`The table sent a view for ${colour} that Buddy could not read${why ? ` (${why})` : ''}, so Buddy is taking no actions.`);
        this.unreadableSeats.set(colour, why);
      }
      this.unreadable = true;
      return null;
    }
  }

  observe(view) {
    // A new match on the same table (start, or the next mission) keeps numbering the table's lines on, so what the
    // window has said stays said. Only lines numbered from the start again (a table agent installed afresh) are new.
    if (view.matchId !== this.matchId) {
      this.matchId = view.matchId;
      const newest = Math.max(-Infinity, ...view.announcements.map(item => item.seq));
      if (!(newest >= this.lastSeq)) this.lastSeq = -Infinity;
    }
    const said = [];
    for (const item of [...view.announcements].sort((a, b) => a.seq - b.seq)) {
      if (item.seq <= this.lastSeq) continue;
      this.lastSeq = item.seq;
      if (!item.text) continue;
      this.log(item.text);
      said.push(item.text);
      // The table says when a seat said no; the asking seat then chooses again without that action.
      if (this.asking && /\bsays no\b/.test(item.text)) {
        this.declined.add(this.asking.key);
        this.asking = null;
      }
      // The same for a move a person didn't OK. One they did OK may still need another seat's yes.
      if (this.confirming && /\bsays not that one\b/.test(item.text)) {
        this.declined.add(this.confirming.key);
        this.confirming = null;
      } else if (this.confirming && /\bsays OK\b/.test(item.text)) {
        if (this.confirming.action.needsConsentFrom) this.asking = { colour: this.confirming.colour, key: this.confirming.key };
        this.confirming = null;
      }
    }
    if (this.asking && !view.waitingFor.some(wait => wait.kind === 'consent')) this.asking = null;
    if (this.confirming && !view.waitingFor.some(wait => wait.kind === 'confirm')) this.confirming = null;
    // A guided pause the table didn't also announce (a Monster Phase preview) is said in the Buddy window, and so is
    // each tutorial step.
    const guide = view.guide;
    if (guide?.text && !this.said.has(`guide:${view.matchId}:${guide.id}`)) {
      this.said.add(`guide:${view.matchId}:${guide.id}`);
      if (!said.some(text => text.includes(guide.text))) this.log(guide.text);
    }
    const tutorial = view.status === 'tutorial' ? view.tutorial : null;
    if (tutorial?.status === 'teaching' && tutorial.title) {
      this.once(`tutorial:${tutorial.id}`, 'The tutorial is open on the table. Read each step there, try the practice moves, then press Next or type next.');
      this.once(`tutorial:${tutorial.id}:${tutorial.stepId}`, `Tutorial step ${tutorial.step} of ${tutorial.total}: ${tutorial.title}.`);
    }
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

  // The table stays busy through a guided game's Monster Phase previews, but a Buddy seat can still move on from one.
  canAct(view) {
    // Imperial Assault's stage between missions is played through the same loop as a mission.
    // So is the mod's own campaign setup before it (Black's class and agenda, a Rebel Buddy's hero, the greens).
    return this.mode === 'running' && view.status === 'running' && (!view.busy || Boolean(view.guide)) &&
      (view.phase === 'playing' || view.phase === 'campaign' || view.phase === 'setup');
  }

  // Buddy's note for the tutorial step or guided pause on screen, once each. The reading time at a Buddy seat's pause
  // starts once the note is up.
  async explainLesson(view) {
    const lesson = this.adapter.lesson?.(view);
    if (!lesson) return;
    if (this.explain && !this.explained.has(lesson.key) && this.mode === 'running') {
      const low = await this.strain?.memory();
      if (low) {
        this.backOff(low);
        return;
      }
      this.explained.add(lesson.key);
      const generation = this.generation;
      let text = null;
      try {
        text = await this.explain(lesson.step);
      } catch {
        text = null;
      }
      if (text && this.generation === generation && this.mode === 'running') {
        const reply = await this.exchange({ op: 'teach', stepId: lesson.stepId, text });
        if (reply?.ok && reply.result === 'applied') this.log(`Buddy: ${text}`);
      }
    }
    if (lesson.kind === 'guide' && this.guideAt?.id !== lesson.stepId) this.guideAt = { id: lesson.stepId, at: this.now() };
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
    // An idle table during the mod's setup (Imperial Assault): unchanged since the last poll and no Buddy seat to serve.
    // run() then waits longer between polls, as each request runs on TTS's main thread.
    const buddyWaits = (view.waitingFor ?? []).some(wait => view.seats?.find(entry => entry.colour === wait.seat)?.controller === 'buddy');
    this.idle = view.phase === 'setup' && view.revision === this.lastRevision && !buddyWaits;
    this.lastRevision = view.revision;
    await this.chat?.tick(this, view);
    await this.sendSeats();
    await this.explainLesson(view);
    if (this.lost) return;
    if (view.phase === 'seating') {
      if (view.status !== 'tutorial') {
        this.once(`seating:${view.matchId}`, this.adapter.seatingLine?.(view) ?? seatingLines);
      }
      return;
    }
    // The mod's own setup (Imperial Assault): each new step the table names, once.
    if (view.phase === 'setup' && view.note) this.once(`setup:${view.matchId}:${view.note}`, view.note);
    // After a game, a question between missions (Imperial Assault's campaign) waits for a person.
    if (view.phase === 'finished') for (const wait of view.waitingFor) if (wait.kind === 'campaign') this.tellPerson(view, wait.seat, 'campaign');
    if (!this.canAct(view)) return;
    // Seats that could play a Perk out of turn answer first: each passes once a round, so the seat whose turn it is,
    // which acts every tick, doesn't keep them waiting.
    const waits = [...view.waitingFor.filter(wait => wait.kind === 'perk'), ...view.waitingFor.filter(wait => wait.kind !== 'perk')];
    const controllerOf = colour => view.seats.find(entry => entry.colour === colour)?.controller;
    // People hear what they're waited for first; that needs no request to the table.
    for (const wait of waits) if (controllerOf(wait.seat) === 'person') this.tellPerson(view, wait.seat, wait.kind);
    // No board on the table during the mod's setup, so a person's setup choice is listed here, numbered.
    if (view.phase === 'setup') {
      for (const wait of waits) if (controllerOf(wait.seat) === 'person' && wait.kind === 'decision') await this.listChoices(view, wait.seat);
    }
    for (const wait of waits) {
      const seat = view.seats.find(entry => entry.colour === wait.seat);
      if (!seat || seat.controller !== 'buddy' || wait.kind === 'learn') continue;
      const acted = await this.serve(seat.colour, wait, view);
      if (acted || this.mode !== 'running' || this.lost) return;
    }
  }

  // A person's choices, numbered for the answer command, once each revision.
  async listChoices(view, colour) {
    const key = `choices:${view.matchId}:${view.revision}:${colour}`;
    if (this.said.has(key)) return;
    const seen = await this.seatView(colour);
    if (!seen?.legalActions?.length) return;
    this.said.add(key);
    say(this.log, section(`${colour}: type answer ${colour} and the number`, seen.legalActions.map((action, i) => `${i + 1}. ${action.label}`)));
  }

  // What a person is waited for, said once each time.
  tellPerson(view, colour, kind) {
    const who = this.label(colour);
    if (kind === 'turn') this.once(`turn:${view.matchId}:${view.round}:${colour}`, `It's ${who}'s turn. Play it on the table, then type done.`);
    if (kind === 'consent') this.once(`consent:${view.matchId}:${view.revision}:${colour}`, `Waiting for ${colour} to say yes or no on the table, or type yes ${colour} or no ${colour}.`);
    if (kind === 'campaign') {
      this.once(`campaign:${view.matchId}:${view.campaign?.stage}:${view.campaign?.step}:${colour}`,
        `${view.campaign?.summary || 'Between missions, the Rebels choose.'} ${colour}: choose on the table, or type answer ${colour} and the number of the choice.`);
    }
    if (kind === 'decision') this.once(`decision:${view.matchId}:${view.revision}:${colour}`, `Waiting for ${colour} to choose on the table, or type answer ${colour} and the number of the choice.`);
    // Before each of a person's turns; before the Monster Phase steps after it, only the first time in a game.
    if (kind === 'guide') {
      this.once(view.guide?.kind === 'monster' ? `guide-monster:${view.matchId}:${colour}` : `guide:${view.matchId}:${view.guide?.id}:${colour}`,
        `${who}: press Next on the table when you're ready, or type next.`);
    }
    if (kind === 'confirm') {
      const actor = this.confirming ? this.label(this.confirming.colour) : null;
      this.once(`confirm:${view.matchId}:${view.revision}:${colour}`, actor
        ? `${colour}: type ok to let ${actor} go ahead, or no for it to choose again. The table has OK and Choose again buttons too.`
        : `${colour}: type ok or no, or use the OK and Choose again buttons on the table.`);
    }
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
    // A guided pause at this seat: moved on once the person has had time to read it, or at once after next.
    const guide = wait.kind === 'guide' ? publicView.guide : null;
    if (wait.kind === 'guide') {
      if (!guide || guide.seat !== colour) return false;
      const shown = this.guideAt?.id === guide.id ? this.guideAt.at : this.now();
      if (this.nextNow !== guide.id && this.now() - shown < this.readingMs(`${guide.text} ${guide.note}`.trim())) return false;
    }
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
      if (guide) {
        actionId = view.legalActions.find(action => action.type === 'next')?.id;
        if (!actionId) return false;
      } else if (view.decision?.kind === 'consent') {
        const agrees = await this.player(colour).agree(view, { text: view.decision.prompt });
        actionId = view.decision.options.find(option => option.answer === (agrees === true ? 'yes' : 'no'))?.id;
      } else {
        // A move a person suggested in the chat and Buddy agreed to goes first, if it is still on offer.
        actionId = this.chat?.preferred(colour, view, offered) ?? await this.player(colour).choose({ ...view, legalActions: offered }, { optional });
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

  // While confirm is on in a guided game, the table holds every Buddy seat move but these for the first person's OK.
  heldForOk(view, action) {
    return view.guided?.confirm === true && view.seats.some(seat => seat.controller === 'person') &&
      !['next', 'pass', 'consent', 'answer'].includes(action.type);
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
    if (reply.ok && reply.result === 'waiting' && this.heldForOk(view, action)) {
      // A guided game holds a Buddy seat's move for a person's OK; the table says what the move is. Buddy looks again
      // at once, so an ok or no typed straight after finds the question.
      this.rejections = 0;
      this.confirming = { colour, key: pending.key, action };
      const fresh = await this.poll();
      for (const wait of fresh?.waitingFor ?? []) if (wait.kind === 'confirm') this.tellPerson(fresh, wait.seat, 'confirm');
      return;
    }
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
      if (action.type === 'next') {
        this.nextNow = null;
        return;
      }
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
      await sleep(this.idle ? Math.max(pollMs, 2000) : pollMs);
    }
    if (this.stopped && !this.lost) await this.poll();
    return this.lost ? 'lost' : 'stopped';
  }
}
