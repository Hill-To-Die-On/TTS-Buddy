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

// What an inbound message means for a waiting "Execute Lua Code" request: its return value, a
// failure, or nothing. On TTS 14.2.2 the return message (5) carries the request's returnID. If the
// Lua raised an error, that return has no returnValue and a separate error message (3) without a
// returnID follows, sometimes after the next request has gone out, so error messages never settle a
// request. Print messages (2) and everything else are ignored too.
export function executeOutcome(raw, pending) {
  try {
    const message = JSON.parse(raw);
    if (!pending || pending.kind !== 'execute' || message?.messageID !== 5) return null;
    const hasValue = Object.hasOwn(message, 'returnValue') && message.returnValue !== null;
    if (message.returnID === undefined || message.returnID === null) {
      // Without a returnID, only a value this request recognises can be its answer.
      return hasValue && pending.accept(message.returnValue) ? { value: message.returnValue } : null;
    }
    if (Number(message.returnID) !== pending.returnId) return null;
    if (!hasValue) return { error: 'Table script error (the Lua stopped with an error)' };
    return pending.accept(message.returnValue) ? { value: message.returnValue } : { error: 'Unclear table reply' };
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
    // TTS echoes the returnID of each execute. Starting somewhere random keeps a late return from an
    // earlier Buddy run from matching this run's first requests.
    this.nextReturnId = 1 + Math.floor(Math.random() * 1_000_000);
    // The latest inbound script error, kept for diagnostics only.
    this.lastScriptError = null;
  }

  async start() {
    this.server = net.createServer(socket => {
      let bytes = 0;
      const chunks = [];
      socket.on('data', chunk => {
        bytes += chunk.length;
        if (bytes > this.maxMessageBytes) {
          socket.destroy();
          // Most likely the reply to the request in flight: fail it now, saying why, rather than let it time out on
          // every retry (the overnight run's Under Siege).
          this.pending?.reject(Error(`Table reply too large (over ${this.maxMessageBytes} bytes)`));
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
    this.noteScriptError(raw);
    const pending = this.pending;
    if (!pending) return;
    if (pending.kind === 'custom') {
      const message = callbackMessage(raw, pending);
      if (message) pending.resolve(message);
      return;
    }
    const outcome = executeOutcome(raw, pending);
    if (outcome?.error !== undefined) pending.reject(Error(outcome.error));
    else if (outcome) pending.resolve(outcome.value);
  }

  noteScriptError(raw) {
    try {
      const message = JSON.parse(raw);
      if (message?.messageID !== 3) return;
      this.lastScriptError = {
        text: String(message.error ?? 'unknown error').replace(/[\x00-\x1f\x7f]/g, ' ').slice(0, 300),
        guid: typeof message.guid === 'string' ? message.guid : null,
        at: Date.now(),
      };
    } catch {
      // Not JSON: nothing to note.
    }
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

  // "Execute Lua Code" on Global. TTS only answers when the request carries an integer returnID, and
  // the answer is the return message with the same returnID. `accept` checks that the value is this
  // request's (for example its call ID), so a late or stray return is never taken as the answer.
  async execute(script, { accept = () => true, timeoutMs = this.timeoutMs } = {}) {
    if (this.pending) throw Error('Request already in flight');
    if (typeof script !== 'string' || script.length === 0) throw Error('Missing Lua script');
    if (Buffer.byteLength(script, 'utf8') > this.maxScriptBytes) throw Error('Lua script too large to send');
    const returnId = this.nextReturnId++;
    return this.send({ messageID: 3, guid: '-1', script, returnID: returnId }, { kind: 'execute', accept, returnId }, timeoutMs);
  }

  close() {
    this.server?.close();
  }
}
