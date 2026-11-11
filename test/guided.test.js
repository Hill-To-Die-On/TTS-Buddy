import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { chooseHorrifiedRules, defaultHorrifiedSettings, horrifiedAdapter } from '../src/horrified.js';
import { MultiSeatSession } from '../src/multi-seat.js';
import { HorrifiedEngine } from './bench/horrified-engine.mjs';
import { RealHorrified } from './real-horrified.mjs';

// The Node half of teaching Horrified (docs/notes/horrified-agent.md, "Teaching: the tutorial and the guided first
// game"): Buddy's notes through teach, its window lines at the pauses, Next for a Buddy seat and a person, and a
// person's OK for a Buddy seat's move. The table here is scripted in the agent's shapes, on a real position from the
// rules logic: Red is a Buddy (the Mayor), Blue a person (the Scientist).
const engine = new HorrifiedEngine();
engine.newGame({ seed: 5, seats: [{ colour: 'Red' }, { colour: 'Blue' }], monsters: ['dracula', 'creature'], startItems: 0 });
const base = engine.public();
const redActions = engine.view('Red').legalActions;
const move = redActions.find(action => action.type === 'move');
const end = redActions.find(action => action.type === 'end');
const seats = [{ colour: 'Red', controller: 'buddy', hero: 'mayor', team: 'heroes' }, { colour: 'Blue', controller: 'person', hero: 'scientist', team: 'heroes' }];
const heroText = 'The Mayor is at the Theatre with 5 actions. Next door: the Barn and the North Junction.';
const strikeText = 'Next: Dracula strikes: it moves towards the nearest person, then attacks anyone in its space.';
const blueText = 'The Scientist is at the Laboratory with 4 actions.';

class GuidedTable {
  constructor({ confirm = true } = {}) {
    this.revision = 1;
    this.seq = 0;
    this.announcements = [];
    this.confirm = confirm;
    this.requests = [];
    this.applied = [];
    this.guideAt('guide-1', 'hero', 'Red', heroText, 'Before Red (Buddy, the Mayor) plays: ' + heroText);
  }

  say(text) { this.announcements.push({ seq: ++this.seq, text }); }
  bump() { this.revision++; }
  guideAt(id, kind, seat, text, said) {
    this.guide = { id, kind, seat, text };
    if (said) this.say(said);
    this.bump();
  }

  public() {
    const waitingFor = this.guide ? [{ seat: this.guide.seat, kind: 'guide' }]
      : this.pending ? [{ seat: 'Blue', kind: 'confirm' }] : [{ seat: this.turnSeat ?? 'Red', kind: 'turn' }];
    return {
      ...base, revision: this.revision, seats, waitingFor, busy: this.guide?.kind === 'monster',
      turn: { seat: this.turnSeat ?? 'Red', step: this.guide?.kind === 'monster' ? 'monster' : 'hero', actionsLeft: 5 },
      guided: { confirm: this.confirm }, guide: this.guide ? { ...this.guide, note: this.note } : undefined,
      announcements: this.announcements.slice(-20),
    };
  }

  view(seat) {
    const pub = this.public();
    let legalActions = [];
    if (this.guide) legalActions = this.guide.seat === seat ? [{ id: `next:${this.revision}`, type: 'next', label: 'Next' }] : [];
    else if (!this.pending && seat === 'Red' && !this.turnSeat) legalActions = [move, end];
    return { ...pub, seat, you: {}, legalActions };
  }

  handle(request) {
    this.requests.push(request);
    const done = (result, reason = '') => ({ ok: true, result, reason });
    switch (request.op) {
      case 'public': return this.public();
      case 'view': return this.view(request.seat);
      case 'teach':
        if (!this.guide || request.stepId !== this.guide.id) return done('rejected', 'That is not the pause on screen.');
        this.note = request.text;
        return done('applied');
      case 'act': {
        if (request.revision !== this.revision) return done('rejected', 'Out of date.');
        const action = this.view(request.seat).legalActions.find(entry => entry.id === request.actionId);
        if (!action) return done('rejected', 'Not a legal action.');
        if (action.type === 'next') {
          this.afterNext();
          return done('applied');
        }
        if (this.confirm) {
          this.pending = action;
          this.say(`Blue, Red (Buddy, the Mayor) would like to: ${action.label}. OK?`);
          this.bump();
          return done('waiting', 'Waiting for Blue to OK it.');
        }
        this.apply(action);
        return done('applied');
      }
      case 'control': {
        if ((request.command === 'yes' || request.command === 'no') && this.pending && request.seat === 'Blue') {
          const action = this.pending;
          this.pending = null;
          if (request.command === 'yes') {
            this.say('Blue says OK.');
            this.apply(action);
          } else {
            this.say('Blue says not that one, so Red (Buddy, the Mayor) chooses again.');
            this.bump();
          }
          return done('applied');
        }
        if (request.command === 'next' && this.guide?.seat === request.seat && request.seat === 'Blue') {
          this.afterNext();
          return done('applied');
        }
        return done('rejected', 'Not now.');
      }
      default: return done('rejected', 'Unknown.');
    }
  }

  afterNext() {
    const was = this.guide;
    this.guide = null;
    this.note = undefined;
    if (was.id === 'guide-2') this.guideAt('guide-3', 'hero', 'Blue', blueText, 'Before Blue (a person, the Scientist) plays: ' + blueText);
    else if (was.id === 'guide-3') {
      this.turnSeat = 'Blue';
      this.bump();
    } else this.bump();
  }

  apply(action) {
    this.applied.push(action.type);
    // Ending the turn brings the Monster Phase, and its first preview.
    if (action.type === 'end') this.guideAt('guide-2', 'monster', 'Red', strikeText);
    else this.bump();
  }
}

function session(table, { explain, readingMs = () => 5000 } = {}) {
  const lines = [];
  const explained = [];
  let clock = 0;
  const run = new MultiSeatSession({ call: async request => table.handle(request) }, horrifiedAdapter, {
    playerFor: () => ({
      label: 'the first offered move',
      choose: async view => view.legalActions.find(action => action.type !== 'pass')?.id,
      agree: async () => true,
    }),
    log: line => lines.push(line),
    explain: explain ?? (async step => { explained.push(step); return `Buddy explains ${step.kind === 'guide' ? 'this pause' : 'this step'}.`; }),
    now: () => clock, readingMs,
  });
  return { run, lines, explained, wait: ms => { clock += ms; } };
}

const acts = table => table.requests.filter(request => request.op === 'act');
const teaches = table => table.requests.filter(request => request.op === 'teach');

test("at a Buddy seat's pause Buddy explains it, gives the person time to read, then moves on itself", async () => {
  const table = new GuidedTable({ confirm: false });
  const { run, lines, explained, wait } = session(table);
  await run.tick();
  assert.equal(explained.length, 1);
  assert.deepEqual([explained[0].kind, explained[0].title, explained[0].text], ['guide', 'Before the Mayor plays', heroText]);
  assert.ok(explained[0].names.includes('Theatre'), 'the names check gets the game names');
  assert.deepEqual(teaches(table).map(request => [request.stepId, request.text]), [['guide-1', 'Buddy explains this pause.']]);
  assert.ok(lines.includes('Before Red (Buddy, the Mayor) plays: ' + heroText), 'the table says the summary');
  assert.ok(lines.includes('Buddy: Buddy explains this pause.'));
  assert.equal(lines.filter(line => line === heroText).length, 0, 'the summary is not said twice');
  assert.equal(acts(table).length, 0, 'not before the person has had time to read');
  await run.tick();
  assert.equal(acts(table).length, 0);
  wait(5000);
  await run.tick();
  assert.deepEqual(acts(table).map(request => request.actionId), ['next:2'], 'Next, once the reading time is up');
  assert.equal(teaches(table).length, 1, 'one note a pause');
  assert.ok(!lines.some(line => /moves on|Next\./.test(line)), 'moving on is not reported as a move');
});

test('a Buddy seat moves on at once when the person types next, and a Monster Phase preview is said in the window', async () => {
  const table = new GuidedTable({ confirm: false });
  const { run, lines, wait } = session(table);
  await run.tick();
  wait(5000);
  await run.tick(); // Next
  await run.tick(); // Red's first move
  table.turnSeat = null;
  table.apply(end); // the turn ends and the Monster Phase's first preview shows, with the table busy
  await run.tick();
  assert.ok(lines.includes(strikeText), 'a preview the table does not announce is said in the window');
  assert.deepEqual(teaches(table).at(-1).stepId, 'guide-2');
  run.command('next');
  await run.tick();
  assert.equal(acts(table).at(-1).actionId.startsWith('next:'), true, 'moved on without waiting');
  assert.equal(table.guide.id, 'guide-3');
});

test("at a person's pause Buddy explains it, says how to move on, and next goes to the table for that seat", async () => {
  const table = new GuidedTable({ confirm: false });
  table.guide = null;
  table.guideAt('guide-3', 'hero', 'Blue', blueText, 'Before Blue (a person, the Scientist) plays: ' + blueText);
  const { run, lines } = session(table);
  await run.tick();
  assert.deepEqual(teaches(table).map(request => request.stepId), ['guide-3']);
  assert.ok(lines.includes("Blue (a person, the Scientist): press Next on the table when you're ready, or type next."), lines.join('\n'));
  assert.equal(acts(table).length, 0);
  run.command('next Red');
  assert.ok(lines.includes('Next is for Blue now.'));
  run.command('next');
  await run.tick();
  assert.deepEqual(table.requests.filter(request => request.op === 'control').map(request => [request.command, request.seat]), [['next', 'Blue']]);
  assert.ok(lines.includes('The table accepted next for Blue.'));
  assert.equal(table.turnSeat, 'Blue');
});

test("a Buddy seat's move waits for the person's OK; no makes it choose something else, and ok lets it go ahead", async () => {
  const table = new GuidedTable();
  table.guide = null;
  table.bump();
  const { run, lines } = session(table);
  await run.tick(); // Red chooses its first move, which waits for Blue's OK
  assert.equal(acts(table).at(-1).actionId, move.id);
  assert.equal(table.pending.id, move.id);
  await run.tick();
  assert.ok(lines.includes(`Blue, Red (Buddy, the Mayor) would like to: ${move.label}. OK?`));
  assert.ok(lines.includes('Blue: type ok to let Red (Buddy, the Mayor) go ahead, or no for it to choose again. The table has OK and Choose again buttons too.'), lines.join('\n'));
  assert.ok(!lines.some(line => /asks .* to agree/.test(line)), 'an OK is not a request for consent');
  run.command('no');
  await run.tick();
  await run.tick(); // Red chooses again, without the move Blue turned down
  assert.equal(acts(table).at(-1).actionId, end.id);
  run.command('ok Green');
  assert.ok(lines.includes('Blue is asked to OK this move. Type ok Blue.'));
  run.command('ok Red'); // the Buddy whose move it is names the same question
  await run.tick();
  assert.deepEqual(table.requests.filter(request => request.op === 'control').map(request => [request.command, request.seat]), [['no', 'Blue'], ['yes', 'Blue']]);
  assert.ok(lines.includes('The table accepted ok for Blue.'));
  assert.deepEqual(table.applied, ['end']);
});

test('next and ok with nothing waiting say so, and nothing goes to the table', async () => {
  const table = new GuidedTable({ confirm: false });
  table.guide = null;
  table.turnSeat = 'Blue';
  table.bump();
  const { run, lines } = session(table, { explain: async () => assert.fail('nothing to explain') });
  await run.tick();
  run.command('next');
  run.command('ok');
  await run.tick();
  assert.ok(lines.includes('Nothing is waiting for Next right now.'));
  assert.ok(lines.includes('Nothing is waiting for an OK right now.'));
  assert.equal(table.requests.filter(request => request.op === 'control').length, 0);
});

test("a note that fails or is turned down leaves the table's own text, and is not tried again", async () => {
  const table = new GuidedTable({ confirm: false });
  let calls = 0;
  const { run, lines, wait } = session(table, { explain: async () => { calls++; throw Error('timed out'); } });
  await run.tick();
  await run.tick();
  assert.equal(calls, 1);
  assert.equal(teaches(table).length, 0);
  assert.equal(run.mode, 'running', 'a failed note does not pause Buddy');
  wait(5000);
  await run.tick();
  assert.equal(acts(table).length, 1, 'the pause still moves on');
  assert.ok(!lines.some(line => line.startsWith('Buddy: ')));
});

test('during the tutorial Buddy explains each step once and next moves the tutorial on', async () => {
  const tutorial = {
    game: 'horrified', id: 'tutorial-17-42', stepId: 'goal', step: 2, total: 12, title: 'Winning and losing',
    text: 'The Heroes win together by defeating every Monster.', needsPractice: false, practiceDone: false, status: 'teaching',
  };
  const requests = [];
  const pub = () => ({ ...base, phase: 'seating', status: 'tutorial', turn: undefined, waitingFor: [], tutorial, seats, announcements: [] });
  const client = {
    call: async request => {
      requests.push(request);
      if (request.op === 'public') return pub();
      return { ok: true, result: 'applied', reason: '' };
    },
  };
  const lines = [];
  const explained = [];
  const run = new MultiSeatSession(client, horrifiedAdapter, {
    playerFor: () => ({ label: 'the rules-based player', choose: async () => assert.fail('no moves in the tutorial'), agree: async () => assert.fail('no questions') }),
    log: line => lines.push(line),
    explain: async step => { explained.push(step); return 'Everyone wins or loses together.'; },
  });
  await run.tick();
  await run.tick();
  assert.deepEqual(explained.map(step => [step.stepId, step.step, step.total, step.title]), [['goal', 2, 12, 'Winning and losing']]);
  assert.deepEqual(requests.filter(request => request.op === 'teach').map(request => [request.stepId, request.text]), [['goal', 'Everyone wins or loses together.']]);
  assert.equal(lines.filter(line => line === 'Tutorial step 2 of 12: Winning and losing.').length, 1);
  assert.ok(!lines.some(line => /has not started yet/.test(line)), 'the tutorial is open, so no seating reminder');
  run.command('next');
  await run.tick();
  assert.deepEqual(requests.filter(request => request.op === 'control').map(request => [request.command, request.seat]), [['next', undefined]]);
  assert.equal(requests.filter(request => request.op === 'act' || request.op === 'view').length, 0, 'Buddy never plays during the tutorial');
});

// The same against the real table agent, once it has the guided game (tts/horrified/tutorial.lua in its bundle).
// TTS_BUDDY_HORRIFIED_AGENT_ROOT may name a folder holding another branch's tts/ tree, to try that agent here.
const agentRoot = process.env.TTS_BUDDY_HORRIFIED_AGENT_ROOT ?? fileURLToPath(new URL('../', import.meta.url));
const guidedAgent = readFileSync(join(agentRoot, 'tts/horrified/agent-files.json'), 'utf8').includes('tts/horrified/tutorial.lua');

test('a guided game against the real table agent: notes at each pause, Next for both, and a person OKing Buddy moves',
  { skip: guidedAgent ? false : "this branch's table agent has no guided game yet" }, async () => {
    const real = await RealHorrified.create({ agentRoot });
    const exchanges = [];
    const client = { call: async request => { const reply = real.handle({ ...request, protocol: 2 }); exchanges.push({ request, reply }); return reply; } };
    const lines = [];
    const explained = [];
    const run = new MultiSeatSession(client, horrifiedAdapter, {
      playerFor: () => ({ label: 'the rules-based player', choose: async (view, options) => chooseHorrifiedRules(view, defaultHorrifiedSettings, options), agree: async () => true }),
      log: line => lines.push(line), assign: { Red: 'person', Blue: 'buddy', Yellow: 'buddy' },
      options: { monsters: ['dracula', 'creature'], seed: 7, guided: true }, readingMs: () => 0,
      explain: async step => { explained.push(step); return step.kind === 'guide' ? 'A note for this pause.' : 'A note for this step.'; },
    });
    await run.tick();
    run.command('start');
    let refused = false;
    for (let i = 0; i < 3000; i++) {
      await run.tick();
      const pub = real.public();
      if (pub.phase === 'finished' || pub.round >= 3) break;
      // The person at Red: Next at their pauses, no to Buddy's first move and ok to the rest, done straight away on
      // their own turn, and the first choice when the table asks them something.
      const asked = pub.waitingFor.find(wait => wait.seat === 'Red');
      if (asked?.kind === 'guide') run.command('next');
      else if (asked?.kind === 'confirm') {
        run.command(refused ? 'ok' : 'no');
        refused = true;
      }
      else if (asked?.kind === 'turn' && !pub.busy) run.command('done');
      else if (asked?.kind === 'decision') real.click('Red', 'Red|opt:1');
      else if (asked?.kind === 'consent') real.click('Red', 'Red|yes');
    }
    const start = exchanges.find(({ request }) => request.op === 'control' && request.command === 'start');
    assert.equal(start.request.guided, true);
    assert.ok(real.public().round >= 3 || real.public().phase === 'finished', 'the guided game got going');
    const teach = exchanges.filter(({ request }) => request.op === 'teach');
    assert.ok(teach.length >= 6, `${teach.length} notes`);
    assert.ok(teach.every(({ reply }) => reply.result === 'applied'), JSON.stringify(teach.find(({ reply }) => reply.result !== 'applied')));
    assert.ok(explained.some(step => /^Before the /.test(step.title)) && explained.some(step => /^The Monster Phase after /.test(step.title)));
    assert.ok(exchanges.some(({ request, reply }) => request.op === 'public' && reply.guide?.note === 'A note for this pause.'), 'the note reached the pause on screen');
    assert.ok(lines.some(line => /^Next: /.test(line)), 'a Monster Phase preview in the window');
    assert.ok(lines.some(line => /says not that one, so .* chooses again\./.test(line)) && lines.some(line => /says OK\./.test(line)), lines.slice(-40).join('\n'));
    assert.ok(lines.includes("Red (a person, the Mayor): press Next on the table when you're ready, or type next."));
    const acts = exchanges.filter(({ request }) => request.op === 'act');
    assert.ok(acts.some(({ request, reply }) => reply.result === 'applied' && request.actionId && /^(Blue|Yellow)$/.test(request.seat)));
    assert.ok(!lines.some(line => /Buddy paused|keeps turning down|turned down (next|ok)/.test(line)), lines.filter(line => /paused|turned down/.test(line)).join('\n'));
    assert.equal(run.mode, 'running');
  });

test("the real table agent's tutorial: a note for each step, and next moves on until a practice step needs its move",
  { skip: guidedAgent ? false : "this branch's table agent has no tutorial yet" }, async () => {
    const real = await RealHorrified.create({ agentRoot });
    const exchanges = [];
    const client = { call: async request => { const reply = real.handle({ ...request, protocol: 2 }); exchanges.push({ request, reply }); return reply; } };
    const lines = [];
    const explained = [];
    const run = new MultiSeatSession(client, horrifiedAdapter, {
      playerFor: () => ({ label: 'the rules-based player', choose: async () => assert.fail('no moves in the tutorial'), agree: async () => assert.fail('no questions') }),
      log: line => lines.push(line), explain: async step => { explained.push(step.stepId); return 'A note for this step.'; },
    });
    assert.equal(real.handle({ op: 'control', protocol: 2, requestId: 'open', command: 'tutorial' }).result, 'applied');
    for (let i = 0; i < 4; i++) {
      await run.tick();
      run.command('next');
    }
    await run.tick();
    await run.tick();
    const tutorial = real.public().tutorial;
    assert.equal(tutorial.needsPractice, true, 'stopped at the first practice step');
    assert.deepEqual(explained, ['drafted', 'goal', 'turn', tutorial.stepId]);
    assert.ok(exchanges.filter(({ request }) => request.op === 'teach').every(({ reply }) => reply.result === 'applied'));
    assert.equal(tutorial.note, 'A note for this step.');
    assert.ok(lines.includes(`Tutorial step ${tutorial.step} of ${tutorial.total}: ${tutorial.title}.`), lines.join('\n'));
    assert.ok(lines.some(line => /^The table turned down next: Try the practice move first\.$/.test(line)), lines.join('\n'));
    assert.equal(exchanges.filter(({ request }) => request.op === 'act' || request.op === 'view').length, 0);
  });
