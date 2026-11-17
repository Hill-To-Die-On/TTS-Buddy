import assert from 'node:assert/strict';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { connectedBridge } from './mock-tts.js';

const replyWith = returnValue => (message, tts) => {
  if (message.messageID === 3) tts.reply(message, returnValue);
};

test('execute sends Lua to Global with a returnID and resolves with the matching return', async t => {
  const { bridge, tts } = await connectedBridge(t, replyWith('pong'));
  assert.equal(await bridge.execute('return "pong"'), 'pong');
  assert.equal(tts.received.length, 1);
  const [sent] = tts.received;
  assert.equal(sent.messageID, 3);
  assert.equal(sent.guid, '-1');
  assert.equal(sent.script, 'return "pong"');
  assert.ok(Number.isSafeInteger(sent.returnID) && sent.returnID > 0);
});

test('every execute gets a fresh returnID', async t => {
  const { bridge, tts } = await connectedBridge(t, replyWith('ok'));
  await bridge.execute('return "ok"');
  await bridge.execute('return "ok"');
  const [first, second] = tts.received.map(message => message.returnID);
  assert.notEqual(first, second);
});

test('print messages are ignored while an execute waits for its return', async t => {
  const { bridge } = await connectedBridge(t, async (message, tts) => {
    await tts.send({ messageID: 2, message: 'Hit player! White' });
    await tts.reply(message, 'done');
  });
  assert.equal(await bridge.execute('print("x") return "done"'), 'done');
});

test('a return with no value means the Lua raised an error, and fails at once', async t => {
  const { bridge } = await connectedBridge(t, (message, tts) => tts.fail(message, 'chunk_3:(1,7-14): attempt to index a nil value'), { timeoutMs: 2000 });
  const started = Date.now();
  await assert.rejects(() => bridge.execute('error("x")'), /Table script error/);
  assert.ok(Date.now() - started < 1000, 'did not wait for the timeout');
  assert.equal(bridge.pending, null);
});

test('an inbound error message is a diagnostic, never the reply to a request', async t => {
  let calls = 0;
  const { bridge, tts } = await connectedBridge(t, async (message, tts) => {
    calls++;
    if (calls === 1) return tts.send({ messageID: 5, returnID: message.returnID });
    // The error text from the first request arrives after the second request has gone out.
    await tts.send({ messageID: 3, guid: '-1', error: 'late error from the first request' });
    await tts.reply(message, 'second');
  });
  await assert.rejects(() => bridge.execute('error("x")'), /Table script error/);
  assert.equal(await bridge.execute('return "second"'), 'second');
  assert.match(bridge.lastScriptError.text, /late error from the first request/);

  const quiet = await connectedBridge(t, (message, tts) => tts.send({ messageID: 3, guid: '-1', error: 'only an error' }), { timeoutMs: 150 });
  await assert.rejects(() => quiet.bridge.execute('return 1'), /timed out/, 'an error message alone does not settle a request');
});

test('a return for another returnID is not taken as the answer', async t => {
  const { bridge } = await connectedBridge(t, async (message, tts) => {
    await tts.send({ messageID: 5, returnID: message.returnID + 1000, returnValue: 'someone else' });
    await tts.reply(message, 'mine');
  });
  assert.equal(await bridge.execute('return "mine"'), 'mine');
});

test('a late return for an earlier execute is not taken as the answer to the next one', async t => {
  const sent = [];
  const { bridge, tts } = await connectedBridge(t, message => sent.push(message), { timeoutMs: 150 });
  await assert.rejects(() => bridge.execute('return "first"'), /timed out/);
  const second = bridge.execute('return "second"');
  await sleep(20);
  await tts.reply(sent[0], 'first');
  await tts.reply(sent[1], 'second');
  assert.equal(await second, 'second');
});

test('a matching return the request does not recognise is an unclear reply at once', async t => {
  const { bridge } = await connectedBridge(t, replyWith('not what was asked for'), { timeoutMs: 2000 });
  await assert.rejects(() => bridge.execute('return 1', { accept: value => value === 'expected' }), /Unclear table reply/);
});

test('a return without a returnID is only accepted when the request recognises it', async t => {
  const { bridge } = await connectedBridge(t, async (message, tts) => {
    await tts.send({ messageID: 5, returnValue: 'stray' });
    await tts.send({ messageID: 5, returnValue: 'expected' });
  });
  assert.equal(await bridge.execute('return 1', { accept: value => value === 'expected' }), 'expected');
});

test('an execute times out when no return arrives, and the bridge is free again afterwards', async t => {
  let answer = false;
  const { bridge } = await connectedBridge(t, (message, tts) => {
    if (answer) tts.reply(message, 'second');
  }, { timeoutMs: 100 });
  await assert.rejects(() => bridge.execute('return nil'), /Table response timed out/);
  answer = true;
  assert.equal(await bridge.execute('return "second"'), 'second');
});

test('only one request is in flight across the execute and custom message paths', async t => {
  const { bridge } = await connectedBridge(t, () => {}, { timeoutMs: 100 });
  const first = bridge.execute('return 1');
  await assert.rejects(() => bridge.execute('return 2'), /Request already in flight/);
  await assert.rejects(() => bridge.request({ requestId: 'r1', type: 'inspect' }), /Request already in flight/);
  await assert.rejects(first, /timed out/);
});

test('an oversized callback is dropped instead of being read', async t => {
  const { bridge } = await connectedBridge(t, (message, tts) => tts.reply(message, 'x'.repeat(70000)), { timeoutMs: 200 });
  await assert.rejects(() => bridge.execute('return big'), /too large/, 'never read, and the request fails saying why');
});

test('the Signal Run custom message path still works on the shared listener', async t => {
  const { bridge, tts } = await connectedBridge(t, async (message, tts) => {
    if (message.messageID !== 2) return;
    await tts.send({ messageID: 5, returnID: 1, returnValue: 'not for a custom request' });
    await tts.send({ messageID: 3, guid: '-1', error: 'not for a custom request either' });
    await tts.send({ messageID: 4, customMessage: { requestId: message.customMessage.requestId, result: 'applied' } });
  });
  assert.deepEqual(await bridge.request({ protocol: 1, type: 'play', requestId: 'r7' }), { requestId: 'r7', result: 'applied' });
  assert.deepEqual(tts.received[0], { messageID: 2, customMessage: { protocol: 1, type: 'play', requestId: 'r7' } });
});

test('an execute fails clearly when Tabletop Simulator is not listening', async t => {
  const { bridge } = await connectedBridge(t, () => {});
  bridge.ttsPort = 1;
  await assert.rejects(() => bridge.execute('return 1'), /Table connection failed/);
});

test('an execute script over the size cap is refused before sending', async t => {
  const { bridge, tts } = await connectedBridge(t, () => {}, { maxScriptBytes: 100 });
  await assert.rejects(() => bridge.execute('-- ' + 'x'.repeat(200)), /too large/);
  assert.equal(tts.received.length, 0);
});

test('a reply too large for the bridge fails at once, saying so, instead of timing out', async t => {
  const { bridge } = await connectedBridge(t, (message, tts) => tts.reply(message, 'x'.repeat(70000)), { timeoutMs: 3000 });
  const started = Date.now();
  await assert.rejects(() => bridge.execute('return big'), /too large/);
  assert.ok(Date.now() - started < 1500, 'did not wait for the timeout');
  assert.equal(bridge.pending, null);
});
