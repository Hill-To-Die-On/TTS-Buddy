import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { commandBlock, say } from './console-format.js';
import { describeView, validateView } from './flamme-rouge.js';
import { flammeRougeFinish, flammeRougeRound } from './history.js';
import { chatCommandGroup } from './table-chat.js';

// The commands, in the groups help shows them in (src/console-format.js).
export const flammeRougeCommandGroups = [['Game', ['start', 'ready', 'reveal', 'status']], ['Buddy', ['pause', 'resume', 'memory', 'stop']]];
export const flammeRougeCommands = flammeRougeCommandGroups.flatMap(([, commands]) => commands);
const controlCommands = new Set(['start', 'ready', 'reveal', 'pause', 'resume']);

// The call script reports when the TTSBuddy global is gone, as after another table is loaded.
const agentMissing = error => error?.agentMissing === true;

// A reply that settles a request: the agent applied or rejected it, or refused it as malformed.
// Anything else (a timeout, a script error, a reply Buddy can't read) leaves it unclear.
const settled = reply => reply !== null && (reply.ok === false || reply.result === 'applied' || reply.result === 'rejected');
const reasonText = reply => {
  const reason = typeof reply.reason === 'string' ? reply.reason : typeof reply.error === 'string' ? reply.error : '';
  const plain = reason.replace(/[\x00-\x1f\x7f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 200);
  return plain ? ': ' + plain : '';
};

// The Flamme Rouge loop. Every tick polls the view (the agent uses each view as its own tick for
// watching the table), prints what's new, and acts when it's Buddy's turn.
//
// Safety, as for Signal Run: Buddy never acts while it or the table is paused, drops a decision that
// went stale while it was thinking, and never sends a different action blind. After a lost or unclear
// reply it re-sends the same request ID, which the protocol makes safe, until the table answers. If
// it still can't get an answer it pauses, and on resume asks about that same move before anything else.
//
// strain (optional) watches the game itself (docs/resource-awareness.md, decision 6): two slow table calls in a
// row, or low graphics memory before a move is chosen, pause Buddy once with the reason until the player resumes.
export class FlammeRougeSession {
  constructor(client, choose, {
    log = () => {}, record = () => {}, maxResends = 3, maxRejections = 3, maxPollFailures = 5, strain, fallback, onFallback = () => {}, chat = null,
  } = {}) {
    this.client = client;
    // Buddy in the table chat (src/table-chat.js, docs/table-chat.md): read and answered once a tick, after the poll.
    this.chat = chat;
    this.choose = choose;
    this.log = log;
    this.record = record;
    this.maxResends = maxResends;
    this.maxRejections = maxRejections;
    this.maxPollFailures = maxPollFailures;
    this.strain = strain;
    // With a desktop assistant, typing baseline switches to the rules-based player for the rest of the game.
    this.fallback = fallback;
    this.onFallback = onFallback;
    this.mode = 'running';
    this.generation = 0;
    this.stopped = false;
    this.lost = false;
    this.view = null;
    this.pendingAct = null;
    this.controls = [];
    this.rejections = 0;
    this.pollFailures = 0;
    this.unreadable = false;
    this.matchId = null;
    this.lastSeq = -Infinity;
    this.lastNote = '';
    this.recorded = new Set();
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

  // Pauses once for a reason from the strain watcher, and says why.
  backOff(reason) {
    if (!reason || this.mode !== 'running') return;
    this.pause();
    this.log(reason);
  }

  // Every table call is timed, so a struggling game pauses Buddy before it sends a move.
  async call(request) {
    if (!this.strain) return this.client.call(request);
    const started = this.strain.now();
    try {
      return await this.client.call(request);
    } finally {
      this.backOff(this.strain.call(this.strain.now() - started));
    }
  }

  // After the table is recognised again, a pause and an unconfirmed move carry over, so re-attaching
  // never lets Buddy act without the player's resume or before the earlier move is settled.
  carryOver(previous) {
    this.pendingAct = previous.pendingAct;
    this.controls = previous.controls;
    if (previous.mode === 'paused') {
      this.pause();
      this.log('Buddy is still paused. Type resume to carry on.');
    }
  }

  // A command typed in the Buddy window. Table commands are queued and sent on the next tick, so
  // there is still only one request in flight.
  command(input) {
    if (this.chat?.command(input)) return;
    const name = String(input).trim().toLowerCase();
    if (name === 'stop' || name === 'quit') {
      this.stopped = true;
      return;
    }
    if (name === 'baseline' && this.fallback) {
      this.choose = this.fallback;
      this.fallback = undefined;
      this.onFallback();
      this.log('Buddy will use the rules-based player for the rest of this game.');
      this.resume();
      return;
    }
    if (name === 'status') {
      this.log(this.view ? describeView(this.view) : 'Buddy has no view of the table yet.');
      return;
    }
    // help, and anything that is not a command, shows the commands.
    if (!controlCommands.has(name)) {
      this.help();
      return;
    }
    if (name === 'pause') {
      this.pause();
      this.log('Buddy paused. Type resume to carry on.');
    }
    if (name === 'resume') {
      this.resume();
      this.log('Buddy resumed and will look at the table again.');
    }
    this.controls.push({ command: name, attempts: 0, request: { op: 'control', requestId: randomUUID(), command: name } });
  }

  help() {
    say(this.log, commandBlock([...flammeRougeCommandGroups, ...(this.chat ? [chatCommandGroup] : [])]));
  }

  canAct(view) {
    return this.mode === 'running' && view.status === 'running' && !view.busy && view.phase !== 'finished' &&
      view.legalActions.length > 0;
  }

  async tick() {
    // Graphics memory is read every few seconds while Buddy plays (decision 9), not only before a move.
    if (this.mode === 'running') this.backOff(await this.strain?.memory());
    await this.flushControls();
    if (this.pendingAct && this.mode === 'running') {
      await this.sendAct();
      return;
    }
    const view = await this.poll();
    if (view) await this.chat?.tick(this, view);
    if (!view || this.pendingAct || !this.canAct(view)) return;

    // Never ask for a move while the graphics card is nearly out of memory.
    const low = await this.strain?.memory();
    if (low) {
      this.backOff(low);
      return;
    }
    const generation = this.generation;
    let actionId;
    try {
      actionId = await this.choose(view);
    } catch (error) {
      this.pause();
      this.log(error?.pauseMessage ?? 'Buddy paused because it could not choose a move. Check the table, then type resume.');
      return;
    }
    if (this.generation !== generation || this.mode !== 'running') return;
    if (!view.legalActions.some(action => action.id === actionId)) {
      this.pause();
      this.log('Buddy paused because its choice was not one of the moves on offer. Type resume to try again.');
      return;
    }
    // The table may have moved on while Buddy was thinking. Look again before acting.
    const fresh = await this.poll();
    if (!fresh || this.generation !== generation || !this.canAct(fresh) || fresh.matchId !== view.matchId ||
        fresh.revision !== view.revision || !fresh.legalActions.some(action => action.id === actionId)) return;
    this.pendingAct = {
      attempts: 0,
      request: { op: 'act', requestId: randomUUID(), matchId: view.matchId, revision: view.revision, actionId },
    };
    await this.sendAct();
  }

  async exchange(request) {
    try {
      return await this.call(request);
    } catch (error) {
      if (agentMissing(error)) this.lost = true;
      return null;
    }
  }

  async sendAct() {
    const pending = this.pendingAct;
    const reply = await this.exchange(pending.request);
    if (!settled(reply)) {
      pending.attempts++;
      if (pending.attempts >= this.maxResends) {
        this.pause();
        this.log('Buddy paused because the table did not confirm its last move. Check the table, then type resume. ' +
          'Buddy will ask about that same move again before doing anything else.');
      }
      return;
    }
    this.pendingAct = null;
    if (reply.ok && reply.result === 'applied') {
      this.rejections = 0;
      return;
    }
    this.rejections++;
    this.log(`The table turned down Buddy's move${reasonText(reply)}. Buddy will look again.`);
    if (this.rejections >= this.maxRejections) {
      this.pause();
      this.log('Buddy paused because the table keeps turning down its moves. Check the table, then type resume.');
    }
  }

  // Controls go first, in the order typed. An unclear reply is retried with the same request ID on
  // the next tick and given up, with a message, after a few tries.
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
      if (reply.ok && reply.result === 'applied') this.log(`The table accepted ${item.command}.`);
      else this.log(`The table turned down ${item.command}${reasonText(reply)}.`);
    }
  }

  async poll() {
    let raw;
    try {
      raw = await this.call({ op: 'view' });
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
      view = validateView(raw);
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
    // "attention" means the table needs a person (for example, the player is at a colour with no
    // seat), so its note is printed as a request every time the table asks.
    const attention = view.status === 'attention';
    if (attention && (!this.attention || view.note !== this.lastNote)) {
      this.log(view.note ? `Buddy needs you at the table: ${view.note}` : 'Buddy needs you at the table.');
    } else if (!attention && view.note && view.note !== this.lastNote) {
      this.log(view.note);
    }
    this.attention = attention;
    this.lastNote = view.note;

    const round = view.lastRound && `${view.matchId}:round:${view.lastRound.round}`;
    if (round && !this.recorded.has(round)) {
      this.recorded.add(round);
      this.record(flammeRougeRound(view));
    }
    const finish = `${view.matchId}:finish`;
    if (view.phase === 'finished' && view.winner && !this.recorded.has(finish)) {
      this.recorded.add(finish);
      this.record(flammeRougeFinish(view));
    }
  }

  // Runs until the player types stop or the agent is lost (for example, a different table was loaded).
  async run({ pollMs = 1000, sleep = delay } = {}) {
    while (!this.stopped && !this.lost) {
      await this.tick();
      if (this.stopped || this.lost) break;
      await sleep(pollMs);
    }
    // A stop can come right after the finish, before Buddy's next look at the table. One last look lets the
    // last round and the finish still reach the history.
    if (this.stopped && !this.lost) await this.poll();
    return this.lost ? 'lost' : 'stopped';
  }
}
