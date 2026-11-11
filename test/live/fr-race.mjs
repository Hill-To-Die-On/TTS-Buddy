// Development tool: a full live Flamme Rouge race on the Workshop table, with a scripted stand-in for the human.
// Not part of npm test. `node --test` loads every file under test/, so this file does nothing unless it is run
// with --live.
//
//   node test/live/fr-race.mjs --live --baseline     rules-based Buddy (as start-buddy.cmd --baseline)
//   node test/live/fr-race.mjs --live --local        local model Buddy (as start-buddy.cmd)
//   add --keep to leave the finished race on the table instead of putting everything back
//
// Needs Tabletop Simulator running with Flamme Rouge [ENG] [RUS] freshly loaded, and port 39998 free (no other
// Buddy window). It runs Buddy's real launcher (src/app.js) in this process and shares its one 39998 listener
// through a queue, so the stand-in's own Lua calls take turns with Buddy's. The human's side is played by
// test/live/fr-human.lua inside the game: it sits the host at Red, places the riders roughly on start squares,
// and each round draws four for each rider into the Red hand, keeps one face down on the marked spot and
// recycles the rest, reshuffling its recycled cards when a deck runs out. Commands go to Buddy as typed lines
// (start, ready, reveal). The stand-in only uses the public view and its own hand, never Buddy's cards.
// At the end it stops Buddy, puts the pieces and cards back, sits the host back where they were and removes
// every global it or the agent added. Nothing is saved. A summary with timings is printed at the end.
import { readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { PassThrough } from 'node:stream';
import { fileURLToPath } from 'node:url';

if (process.argv.includes('--live')) await main();

async function main() {
  const { runBuddy } = await import('../../src/app.js');
  const { Bridge } = await import('../../src/bridge.js');
  const { luaString } = await import('../../src/lua.js');
  const here = fileURLToPath(new URL('.', import.meta.url));
  const humanSource = readFileSync(join(here, 'fr-human.lua'), 'utf8').replace(/\r\n/g, '\n');
  const mode = process.argv.includes('--local') ? '--local' : '--baseline';
  const keep = process.argv.includes('--keep');
  const team = { human: 'red', buddy: 'green' };
  const started = Date.now();
  const secs = () => ((Date.now() - started) / 1000).toFixed(1).padStart(6);
  const say = text => process.stdout.write(`[${secs()}] ${text}\n`);

  // Buddy's bridge, with calls queued so the stand-in can share the listener.
  class QueuedBridge extends Bridge {
    constructor(options) { super(options); this.queue = Promise.resolve(); }
    serial(work) { const run = this.queue.then(work, work); this.queue = run.catch(() => {}); return run; }
    execute(script, options) { return this.serial(() => super.execute(script, options)); }
    request(message) { return this.serial(() => super.request(message)); }
  }

  // Time every request Buddy makes to a local model server.
  const modelCalls = [];
  const realFetch = globalThis.fetch;
  globalThis.fetch = async (url, init) => {
    const t0 = Date.now();
    try {
      const reply = await realFetch(url, init);
      modelCalls.push({ url: String(url), ms: Date.now() - t0, status: reply.status });
      return reply;
    } catch (error) {
      modelCalls.push({ url: String(url), ms: Date.now() - t0, error: error.message });
      throw error;
    }
  };

  const buddyLines = [];
  const summary = { mode, rounds: [], interventions: [], disagreements: [], humanReshuffles: [], buddyReshuffles: 0 };
  const input = new PassThrough();
  const sink = new PassThrough(); sink.resume();
  const type = command => { say('> ' + command); input.write(command + '\n'); };
  const bridge = new QueuedBridge({ timeoutMs: 10000 });
  const historyFile = join(tmpdir(), `tts-buddy-live-${Date.now()}.jsonl`);
  const buddy = runBuddy({
    argv: [mode], stdin: input, stdout: sink, bridge, historyFile,
    log: line => {
      buddyLines.push({ at: Date.now(), line }); say('Buddy: ' + line);
      // A person would read why Buddy paused and type resume. Each one is counted as an intervention.
      if (/^Buddy paused (because|after)/.test(line)) {
        summary.interventions.push({ at: secs().trim(), line });
        setTimeout(() => type('resume'), 2000);
      }
    },
    error: line => { buddyLines.push({ at: Date.now(), line, error: true }); say('Buddy error: ' + line); },
  });
  let buddyExit;
  buddy.then(code => { buddyExit = code; say('Buddy exited with code ' + code); });

  // Table health: a call that takes seconds means the game is starving (seen live before TTS froze). Three slow
  // calls in a row, or one very slow call, stop the run at once and leave TTS alone.
  let slowInARow = 0, unhealthy = false;
  const health = { calls: 0, slow: 0, worstMs: 0 };
  function timed(ms) {
    health.calls++; health.worstMs = Math.max(health.worstMs, ms);
    if (ms > 3000) { health.slow++; slowInARow++; } else slowInARow = 0;
    if (ms > 8000 || slowInARow >= 3) { unhealthy = true; throw Error(`the table is answering slowly (${ms} ms); stopping before it freezes`); }
  }

  const lua = async (body, timeoutMs = 15000) => {
    const t0 = Date.now(); const out = await bridge.execute(body, { timeoutMs }); timed(Date.now() - t0); return out;
  };
  const human = async (call, timeoutMs) => {
    const marker = 'live-' + Math.random().toString(36).slice(2);
    const t0 = Date.now();
    const out = await bridge.execute(`if type(TTSBuddyLiveHuman)~='table' then return ${luaString(marker + ':none')} end\n` +
      `return ${luaString(marker)}..':'..TTSBuddyLiveHuman.${call}`, { timeoutMs: timeoutMs ?? 15000, accept: v => typeof v === 'string' && v.startsWith(marker) });
    timed(Date.now() - t0);
    const value = out.slice(marker.length + 1);
    if (value === 'none') throw Error('the stand-in is not loaded');
    return value;
  };
  const look = async () => JSON.parse(await human('look()'));
  const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
  async function until(test, label, timeoutMs = 120000) {
    const deadline = Date.now() + timeoutMs;
    for (;;) {
      const view = await look();
      if (!view.missing && test(view)) return view;
      if (Date.now() > deadline) throw Error('gave up waiting for ' + label + ': ' + JSON.stringify(view).slice(0, 300));
      await pause(500);
    }
  }

  let snapshotTaken = false;
  try {
    // Wait for Buddy to attach (it installs the agent), then load the stand-in next to it.
    for (let i = 0; ; i++) {
      if (buddyExit !== undefined) throw Error('Buddy stopped before it attached (exit code ' + buddyExit + ')');
      const ready = await lua(`return tostring(type(TTSBuddy)=='table' and type(FlammeRougeTable)=='table')`).catch(error => {
        if (unhealthy) throw error;
        return 'false';
      });
      if (ready === 'true') break;
      if (i > 240) throw Error('Buddy never attached');
      await pause(500);
    }
    await lua(`${humanSource}\nreturn 'stand-in loaded'`);
    say('Snapshot: ' + await human('snapshot()'));
    snapshotTaken = true;
    // A slow table makes every call time out (seen live when a model filled the graphics memory). Stop early.
    const t0 = Date.now();
    await lua(`return 'ping'`);
    if (Date.now() - t0 > 3000) throw Error(`the table took ${Date.now() - t0} ms to answer a trivial call`);
    // Buddy only reads commands once its model is ready, so wait for it to say it has joined. If it gives up on
    // its model instead, it exits, and the run stops with the table still as loaded.
    for (let i = 0; !buddyLines.some(l => /^Buddy joined Flamme Rouge/.test(l.line)); i++) {
      if (buddyExit !== undefined) throw Error('Buddy stopped before joining the race (exit code ' + buddyExit + ')');
      if (i > 600) throw Error('Buddy never said it had joined');
      await pause(500);
    }
    await human(`seat('Red')`);
    await pause(1500);

    type('start');
    let view = await until(v => v.phase === 'placement' && v.waitingFor === 'human-placement' && v.status === 'running', 'placement');
    await human(`placeRiders('${team.human}', {R={sq=5, lane=1, dx=0.25, dz=0.2}, S={sq=4, lane=1, dx=-0.3, dz=0.15}})`);
    await pause(2500);
    type('ready');
    view = await until(v => v.phase === 'energy' && v.round === 1, 'round 1', 180000);

    for (;;) {
      const round = view.round;
      const roundStart = Date.now();
      // Buddy's decisions: from the start of the round until both its cards are down.
      const buddyDone = until(v => v.round !== round || v.phase !== 'energy' || v.waitingFor !== 'buddy', 'Buddy to finish choosing', 600000)
        .then(v => ({ view: v, at: Date.now() }));
      const played = [];
      for (const kind of ['R', 'S']) {
        const result = JSON.parse(await human(`playRider('${team.human}', '${kind}', 'Red')`));
        played.push(result);
        if (result.reshuffled) summary.humanReshuffles.push({ round, kind });
        if (result.error) throw Error('the stand-in could not play: ' + result.error);
        say(`Human ${kind}: drew ${result.drew.join(',')}, played ${result.played}${result.reshuffled ? ' (reshuffled)' : ''}`);
      }
      const buddy = await buddyDone;
      await until(v => v.humanCommitted.R && v.humanCommitted.S && v.waitingFor === 'human-cards', 'all four cards down', 600000);
      const beforeReveal = Date.now();
      type('reveal');
      view = await until(v => v.phase === 'finished' || (v.phase === 'energy' && v.round === round + 1 && !v.busy), 'the round to finish', 180000);
      const check = JSON.parse(await human(`check({human='${team.human}', buddy='${team.buddy}'})`));
      const off = check.riders.filter(r => r.off > 0.3 && !r.beyond);
      if (off.length || check.commitCards) summary.disagreements.push({ round, off, commitCards: check.commitCards });
      summary.rounds.push({
        round, played: played.map(p => p.played), buddyChoosingMs: buddy.at - roundStart,
        movingMs: Date.now() - beforeReveal, roundMs: Date.now() - roundStart,
        riders: view.riders.map(r => `${r.id}@${r.pos}:${r.lane}`).join(' '),
      });
      say(`Round ${round} done in ${((Date.now() - roundStart) / 1000).toFixed(1)} s; ${summary.rounds.at(-1).riders}`);
      if (view.status === 'paused' || view.status === 'attention') {
        summary.interventions.push({ round, status: view.status, note: view.note });
        say('Needs a person: ' + view.note);
        type('resume');
      }
      if (view.phase === 'finished') break;
      if (round > 40) throw Error('the race is taking too long');
    }
    summary.winner = view.winner;
    summary.finishOrder = view.finishOrder;
    summary.final = view.riders.map(r => `${r.id}@${r.pos}`).join(' ');
    summary.crossed = view.riders.filter(r => r.pos > view.track.finishLine).length;
  } catch (error) {
    say('Stopped early: ' + error.message);
    summary.error = error.message;
  } finally {
    summary.buddyReshuffles = buddyLines.filter(l => /shuffles its/.test(l.line)).length;
    summary.buddyPauses = buddyLines.filter(l => /Buddy paused/.test(l.line)).map(l => l.line);
    summary.modelCalls = modelCalls.filter(c => !/\/api\/(tags|ps|show|version)/.test(c.url));
    // Buddy records the last round and the finish on its next look at the table. Typing stop before that loses
    // them from its history, so give it a few seconds to say who won.
    if (summary.winner) {
      for (let i = 0; i < 20 && !buddyLines.some(l => /wins the race!/.test(l.line)); i++) await pause(500);
      await pause(1500);
    }
    summary.buddyStartup = buddyLines.filter(l => l.error || /model|Testing|Loading|loaded/i.test(l.line)).map(l => l.line);
    summary.health = health;
    type('stop');
    await buddy;
    // A starving table is left alone: no tidy-up calls that could tip it into a freeze.
    if (unhealthy) say('The table was answering slowly, so the run stopped without putting the table back.');
    // Buddy has let go of port 39998. Put the table back with a plain bridge of our own.
    if (snapshotTaken && !keep && !unhealthy) {
      const plain = new Bridge({ timeoutMs: 15000 });
      try {
        await plain.start();
        const call = async body => plain.execute(body, { timeoutMs: 15000 });
        say('Split: ' + await call(`return TTSBuddyLiveHuman.split()`));
        await pause(2500);
        say('Gather: ' + await call(`return TTSBuddyLiveHuman.gather()`));
        await pause(3000);
        summary.restore = JSON.parse(await call(`return TTSBuddyLiveHuman.compare()`));
        say('Forget: ' + await call(`return TTSBuddyLiveHuman.forget()`));
      } catch (error) {
        summary.restoreError = error.message;
        say('Could not put the table back: ' + error.message + '. Run again with the table responsive, or reload it.');
      } finally {
        plain.close();
      }
    }
    try { summary.history = readFileSync(historyFile, 'utf8').trim().split('\n').map(l => JSON.parse(l)); rmSync(historyFile); } catch { summary.history = []; }
    globalThis.fetch = realFetch;
    console.log(JSON.stringify(summary, null, 1));
  }
}
