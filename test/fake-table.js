// A Tabletop Simulator stand-in at the bridge level, for recognition and session tests.
// It answers Buddy's probe, installs, TTSBuddy.handle calls and Signal Run inspect messages.
import { handledRequest, missingAgentReply } from './mock-tts.js';

const probeNonce = /^-- TTS Buddy table probe\n[\s\S]*"tts-buddy-probe:([0-9a-f-]+):"/;
const installMarker = /\nreturn "(tts-buddy-installed:[0-9a-f-]+)"$/;

export function fakeBridge({ table = 'workshop', agent, signalRunSnapshot, probeFails = false, unreachable = false, installError } = {}) {
  const log = [];
  const bridge = {
    log,
    agentLoaded: table === 'agent',
    installs: 0,
    async execute(script, { accept = () => true } = {}) {
      if (unreachable) throw Error('Table connection failed');
      let value;
      const probe = probeNonce.exec(script);
      const installed = installMarker.exec(script);
      const request = handledRequest(script);
      if (probe) {
        log.push({ kind: 'probe' });
        if (probeFails) throw Error('Table response timed out');
        const kind = table === 'signal-run' ? 'signal-run' : bridge.agentLoaded ? 'agent' : 'other';
        value = `tts-buddy-probe:${probe[1]}:${kind}`;
      } else if (installed) {
        log.push({ kind: 'install', source: script.slice(0, -installed[0].length) });
        bridge.installs++;
        if (installError) {
          bridge.lastScriptError = { text: installError, guid: '-1', at: Date.now() };
          throw Error('Table script error (the Lua stopped with an error)');
        }
        bridge.agentLoaded = true;
        value = installed[1];
      } else if (request) {
        log.push({ kind: 'call', request });
        if (!bridge.agentLoaded) {
          value = missingAgentReply(script);
        } else {
          const response = await agent.handle(request);
          if (response === undefined) throw Error('Table response timed out');
          value = JSON.stringify({ ...response, callId: request.callId });
        }
      } else {
        throw Error('Unexpected script: ' + script.slice(0, 80));
      }
      if (!accept(value)) throw Error('Table response timed out');
      return value;
    },
    async request(message) {
      if (unreachable) throw Error('Table connection failed');
      log.push({ kind: 'custom', message });
      if (message.type === 'inspect' && signalRunSnapshot) return { requestId: message.requestId, snapshot: signalRunSnapshot };
      throw Error('Table response timed out');
    },
  };
  return bridge;
}

// An agent that only answers hello.
export function helloAgent(hello) {
  return { handle: request => request.op === 'hello' ? { ok: true, protocol: 1, ...hello } : { ok: false, error: 'unexpected' } };
}
