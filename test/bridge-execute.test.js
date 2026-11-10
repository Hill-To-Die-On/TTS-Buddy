import assert from 'node:assert/strict';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { connectedBridge } from './mock-tts.js';

const replyWith = returnValue => (message, tts) => {
  if (message.messageID === 3) tts.send({ messageID: 5, returnValue });
};

test('execute sends Lua to Global and resolves with the return message', async t => {
  const { bridge, tts } = await connectedBridge(t, replyWith('pong'));
  assert.equal(await bridge.execute('return "pong"'), 'pong');
  assert.equal(tts.received.length, 1);
  const [sent] = tts.received;
  assert.equal(sent.messageID, 3);
  assert.equal(sent.guid, '-1');
  assert.equal(sent.script, 'return "pong"');
});

test('print messages are ignored while an execute waits for its return', async t => {
  const { bridge } = await connectedBridge(t, async (message, tts) => {
    await tts.send({ messageID: 2, message: 'Hit player! White' });
    await tts.send({ messageID: 5, returnValue: 'done' });
  });
  assert.equal(await bridge.execute('print("x") return "done"'), 'done');
});

test('a Global script error rejects the execute with the error text', async t => {
  const { bridge } = await connectedBridge(t, (message, tts) => {
    tts.send({ messageID: 3, guid: '-1', error: "chunk_3:(1,7-14): attempt to index a nil value", errorMessagePrefix: 'Error in Global Script: ' });
  });
  await assert.rejects(() => bridge.execute('return TTSBuddy.handle("{}")'), /Table script error: .*attempt to index a nil value/);
  assert.equal(bridge.pending, null);
});

test('an error from another object script does not fail the execute', async t => {
  const { bridge } = await connectedBridge(t, async (message, tts) => {
    await tts.send({ messageID: 3, guid: 'abc123', error: 'unrelated object error' });
    await tts.send({ messageID: 5, returnValue: 'ok' });
  });
  assert.equal(await bridge.execute('return "ok"'), 'ok');
});

test('an execute times out when no return arrives, and the bridge is free again afterwards', async t => {
  let answer = false;
  const { bridge } = await connectedBridge(t, (message, tts) => {
    if (answer) tts.send({ messageID: 5, returnValue: 'second' });
  }, { timeoutMs: 100 });
  await assert.rejects(() => bridge.execute('return nil'), /Table response timed out/);
  answer = true;
  assert.equal(await bridge.execute('return "second"'), 'second');
});

test('a late return for an earlier execute is not taken as the answer to the next one', async t => {
  let calls = 0;
  const { bridge, tts } = await connectedBridge(t, () => { calls++; }, { timeoutMs: 150 });
  await assert.rejects(() => bridge.execute('return "first"', { accept: value => value === 'first' }), /timed out/);
  const second = bridge.execute('return "second"', { accept: value => value === 'second' });
  await sleep(20);
  await tts.send({ messageID: 5, returnValue: 'first' });
  await tts.send({ messageID: 5, returnValue: 'second' });
  assert.equal(await second, 'second');
  assert.equal(calls, 2);
});

test('only one request is in flight across the execute and custom message paths', async t => {
  const { bridge } = await connectedBridge(t, () => {}, { timeoutMs: 100 });
  const first = bridge.execute('return 1');
  await assert.rejects(() => bridge.execute('return 2'), /Request already in flight/);
  await assert.rejects(() => bridge.request({ requestId: 'r1', type: 'inspect' }), /Request already in flight/);
  await assert.rejects(first, /timed out/);
});

test('an oversized callback is dropped instead of being read', async t => {
  const { bridge } = await connectedBridge(t, (message, tts) => {
    tts.send({ messageID: 5, returnValue: 'x'.repeat(70000) });
  }, { timeoutMs: 200 });
  await assert.rejects(() => bridge.execute('return big'), /timed out/);
});

test('the Signal Run custom message path still works on the shared listener', async t => {
  const { bridge, tts } = await connectedBridge(t, async (message, tts) => {
    if (message.messageID !== 2) return;
    await tts.send({ messageID: 5, returnValue: 'not for a custom request' });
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
