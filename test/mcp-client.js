// A scripted client for Buddy's tool helper: it starts src/brain-mcp.js and speaks the Model Context Protocol to it
// over standard input and output (JSON-RPC 2.0, one message per line), as a desktop assistant would.
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const helper = fileURLToPath(new URL('../src/brain-mcp.js', import.meta.url));

export function startHelperProcess(t, { file }) {
  const env = { ...process.env, TTS_BUDDY_BRAIN_FILE: file };
  const child = spawn(process.execPath, [helper], { env, stdio: ['pipe', 'pipe', 'pipe'], windowsHide: true });
  const pending = new Map();
  const unsolicited = [];
  let buffer = '';
  let nextId = 1;
  child.stdout.setEncoding('utf8');
  child.stdout.on('data', chunk => {
    buffer += chunk;
    let newline;
    while ((newline = buffer.indexOf('\n')) >= 0) {
      const line = buffer.slice(0, newline);
      buffer = buffer.slice(newline + 1);
      if (!line.trim()) continue;
      const message = JSON.parse(line);
      const waiter = pending.get(message.id);
      if (waiter) {
        pending.delete(message.id);
        waiter(message);
      } else {
        unsolicited.push(message);
      }
    }
  });
  child.stderr.resume();
  const exited = new Promise(resolve => child.once('exit', code => resolve(code)));
  // Closing standard input is how a client ends the helper; it then exits by itself.
  t.after(async () => {
    child.stdin.end();
    await exited;
  });
  const client = {
    unsolicited,
    exited,
    send(message) {
      child.stdin.write(JSON.stringify(message) + '\n');
    },
    raw(text) {
      child.stdin.write(text + '\n');
    },
    request(method, params, id = nextId++) {
      return new Promise(resolve => {
        pending.set(id, resolve);
        client.send({ jsonrpc: '2.0', id, method, ...(params && { params }) });
      });
    },
    notify(method, params) {
      client.send({ jsonrpc: '2.0', method, ...(params && { params }) });
    },
    async initialize() {
      const reply = await client.request('initialize', {
        protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'scripted-assistant', version: '1.0.0' },
      });
      client.notify('notifications/initialized');
      return reply;
    },
    async tool(name, args = {}) {
      const reply = await client.request('tools/call', { name, arguments: args });
      return reply.result;
    },
    end() {
      child.stdin.end();
      return exited;
    },
  };
  return client;
}
