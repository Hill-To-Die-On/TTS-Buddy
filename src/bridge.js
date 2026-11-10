import net from 'node:net';

export function callbackMessage(raw, pending) {
  try {
    const { messageID, customMessage } = JSON.parse(raw);
    if (messageID !== 4 || !pending || customMessage?.requestId !== pending.requestId) return null;
    const { snapshotJson, ...message } = customMessage;
    if (snapshotJson === undefined) return message;
    if (typeof snapshotJson !== 'string') return null;
    return { ...message, snapshot: JSON.parse(snapshotJson) };
  } catch {
    return null;
  }
}

// What an inbound message means for a waiting "Execute Lua Code" request: its return value, a script
// error, or nothing. Print messages (2) and everything else are ignored. An error from another
// object's script names that object's GUID, so only Global errors (GUID "-1") fail the request.
export function executeOutcome(raw, pending) {
  try {
    const message = JSON.parse(raw);
    if (!pending || pending.kind !== 'execute') return null;
    if (message.messageID === 5) {
      return Object.hasOwn(message, 'returnValue') && pending.accept(message.returnValue)
        ? { value: message.returnValue }
        : null;
    }
    if (message.messageID === 3 && (message.guid === undefined || message.guid === '-1')) {
      return { error: String(message.error ?? 'unknown error').slice(0, 300) };
    }
    return null;
  } catch {
    return null;
  }
}

// One listener on the callback port serves both paths: Signal Run's custom messages and the
// execute-and-return path that Workshop tables use. Only one request is in flight at a time.
export class Bridge {
  constructor({
    callbackPort = 39998, ttsPort = 39999, timeoutMs = 5000, maxMessageBytes = 65536, maxScriptBytes = 1_000_000,
  } = {}) {
    this.callbackPort = callbackPort;
    this.ttsPort = ttsPort;
    this.timeoutMs = timeoutMs;
    this.maxMessageBytes = maxMessageBytes;
    this.maxScriptBytes = maxScriptBytes;
    this.pending = null;
  }

  async start() {
    this.server = net.createServer(socket => {
      let bytes = 0;
      const chunks = [];
      socket.on('data', chunk => {
        bytes += chunk.length;
        if (bytes > this.maxMessageBytes) {
          socket.destroy();
          return;
        }
        chunks.push(chunk);
      });
      socket.on('end', () => this.receive(Buffer.concat(chunks).toString('utf8')));
      socket.on('error', () => {});
    });
    await new Promise((resolve, reject) => {
      this.server.once('error', reject);
      this.server.listen(this.callbackPort, '127.0.0.1', () => {
        this.server.off('error', reject);
        resolve();
      });
    });
  }

  receive(raw) {
    const pending = this.pending;
    if (!pending) return;
    if (pending.kind === 'custom') {
      const message = callbackMessage(raw, pending);
      if (message) pending.resolve(message);
      return;
    }
    const outcome = executeOutcome(raw, pending);
    if (outcome?.error !== undefined) pending.reject(Error('Table script error: ' + outcome.error));
    else if (outcome) pending.resolve(outcome.value);
  }

  send(payload, pending, timeoutMs) {
    return new Promise((resolve, reject) => {
      let settled = false;
      const done = (error, result) => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        this.pending = null;
        if (error) reject(error);
        else resolve(result);
      };
      const timer = setTimeout(() => done(Error('Table response timed out')), timeoutMs);
      this.pending = { ...pending, resolve: value => done(null, value), reject: error => done(error) };
      const socket = net.createConnection({ host: '127.0.0.1', port: this.ttsPort }, () => {
        socket.end(JSON.stringify(payload));
      });
      socket.on('error', () => done(Error('Table connection failed')));
    });
  }

  async request(message) {
    if (this.pending) throw Error('Request already in flight');
    if (!message.requestId) throw Error('Missing request ID');
    return this.send({ messageID: 2, customMessage: message }, { kind: 'custom', requestId: message.requestId }, this.timeoutMs);
  }

  // "Execute Lua Code" on Global. Resolves with the first return value that `accept` claims, so a
  // late return from an earlier request is never taken as this one's answer.
  async execute(script, { accept = () => true, timeoutMs = this.timeoutMs } = {}) {
    if (this.pending) throw Error('Request already in flight');
    if (typeof script !== 'string' || script.length === 0) throw Error('Missing Lua script');
    if (Buffer.byteLength(script, 'utf8') > this.maxScriptBytes) throw Error('Lua script too large to send');
    return this.send({ messageID: 3, guid: '-1', script }, { kind: 'execute', accept }, timeoutMs);
  }

  close() {
    this.server?.close();
  }
}
