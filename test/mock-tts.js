// A stand-in for the Tabletop Simulator External Editor API on ephemeral localhost ports.
// TTS listens on one port for Buddy's messages and connects back to Buddy's callback port for every reply.
import net from 'node:net';
import { Bridge } from '../src/bridge.js';

export async function mockTts(t, onMessage = () => {}) {
  const received = [];
  let callbackPort;
  const server = net.createServer(socket => {
    const chunks = [];
    socket.on('data', chunk => chunks.push(chunk));
    socket.on('end', () => {
      const message = JSON.parse(Buffer.concat(chunks).toString('utf8'));
      received.push(message);
      onMessage(message, tts);
    });
    socket.on('error', () => {});
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const tts = {
    port: server.address().port,
    received,
    // A port number, or a function that returns one once Buddy's bridge is listening.
    set callbackPort(port) { callbackPort = port; },
    // TTS opens a new connection for each message it sends.
    send(message) {
      const text = typeof message === 'string' ? message : JSON.stringify(message);
      const port = typeof callbackPort === 'function' ? callbackPort() : callbackPort;
      return new Promise(resolve => {
        const socket = net.createConnection({ host: '127.0.0.1', port }, () => socket.end(text));
        socket.on('close', resolve);
        socket.on('error', resolve);
      });
    },
  };
  t.after(() => server.close());
  return tts;
}

// A started bridge wired to a mock TTS endpoint, both on ports the OS picks.
export async function connectedBridge(t, onMessage, options = {}) {
  const tts = await mockTts(t, onMessage);
  const bridge = new Bridge({ callbackPort: 0, ttsPort: tts.port, timeoutMs: 400, ...options });
  await bridge.start();
  tts.callbackPort = bridge.server.address().port;
  t.after(() => bridge.close());
  return { bridge, tts };
}

// Reads the request JSON out of `return TTSBuddy.handle("...")`, undoing the Lua string escapes.
export function handledRequest(script) {
  const match = /^return TTSBuddy\.handle\("((?:[^"\\]|\\.)*)"\)$/s.exec(script);
  if (!match) return null;
  const text = match[1].replace(/\\(\d{3}|.)/g, (_, escape) => /^\d{3}$/.test(escape) ? String.fromCharCode(Number(escape)) : escape);
  return JSON.parse(text);
}
