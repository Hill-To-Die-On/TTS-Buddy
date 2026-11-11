import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { AgentClient, executeTransport, loadAgentSource } from './agent.js';
import { luaString } from './lua.js';
import { validateSnapshot } from './player.js';

// Table recognition (decision 7 in docs/workshop-attach.md). Before any model request or move,
// Buddy works out which supported table is loaded. Signal Run is told apart by its own script:
// the Rules table with play and preview, plus the onExternalMessage and playHuman handlers.
// Any other table gets Buddy's agent, whose hello says whether it's the Flamme Rouge Workshop table.

const probeKinds = new Set(['signal-run', 'agent', 'other']);

export function probeScript(nonce) {
  return [
    '-- TTS Buddy table probe',
    "local function fn(value) return type(value) == 'function' end",
    "local kind = 'other'",
    "if type(Rules) == 'table' and fn(Rules.play) and fn(Rules.preview) and fn(onExternalMessage) and fn(playHuman) then",
    "  kind = 'signal-run'",
    "elseif type(TTSBuddy) == 'table' and fn(TTSBuddy.handle) then",
    "  kind = 'agent'",
    'end',
    `return ${luaString(`tts-buddy-probe:${nonce}:`)} .. kind`,
  ].join('\n');
}

function probeKind(value, nonce) {
  const prefix = `tts-buddy-probe:${nonce}:`;
  if (typeof value !== 'string' || !value.startsWith(prefix)) return null;
  const kind = value.slice(prefix.length);
  return probeKinds.has(kind) ? kind : null;
}

const plain = (value, max) => String(value).replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max);

export function validateHello(reply) {
  const table = reply?.table;
  let problems = table?.problems ?? [];
  if (problems && !Array.isArray(problems) && typeof problems === 'object' && Object.keys(problems).length === 0) problems = [];
  if (reply?.ok !== true || typeof reply.agent !== 'string' || reply.agent.length > 100 || typeof reply.game !== 'string' ||
      !table || typeof table.matched !== 'boolean' || !Array.isArray(problems) || problems.some(item => typeof item !== 'string')) {
    throw Error('Invalid hello reply');
  }
  return {
    agent: plain(reply.agent, 100),
    game: reply.game === 'flamme-rouge' ? 'flamme-rouge' : 'unknown',
    table: { matched: table.matched, problems: problems.slice(0, 10).map(item => plain(item, 200)).filter(Boolean) },
  };
}

// A trivial call that times how quickly the table answers, for the start-up check (docs/resource-awareness.md,
// decision 8). Signal Run answers its own inspect message; any other table answers executed Lua.
export const pingScript = '-- TTS Buddy ping\nreturn "tts-buddy-ping"';
export function pingTable(bridge, game) {
  if (game === 'signal-run') return () => bridge.request({ protocol: 1, type: 'inspect', requestId: randomUUID() });
  return () => bridge.execute(pingScript, { accept: value => value === 'tts-buddy-ping' });
}

export class Recogniser {
  constructor({
    bridge, client = new AgentClient(executeTransport(bridge)), loadSource = () => loadAgentSource(), errorGraceMs = 500,
  }) {
    this.bridge = bridge;
    this.client = client;
    this.loadSource = loadSource;
    this.errorGraceMs = errorGraceMs;
    // The agent is sent once per attach: on the first check, and again only if the table lost it.
    this.installed = false;
  }

  // If the agent fails to load, TTS sends the Lua error text in a separate message just after the
  // failed return. Wait briefly for it so the player sees why.
  async installFailure(error, started) {
    await delay(this.errorGraceMs);
    const lua = this.bridge.lastScriptError;
    return lua && lua.at >= started ? `${error.message}: ${lua.text}` : error.message;
  }

  async probe() {
    const nonce = randomUUID();
    return probeKind(await this.bridge.execute(probeScript(nonce), { accept: value => probeKind(value, nonce) !== null }), nonce);
  }

  // If executed code can't answer at all, Signal Run must still work through its own inspect message.
  async signalRunAnswers() {
    try {
      const inspection = await this.bridge.request({ protocol: 1, type: 'inspect', requestId: randomUUID() });
      validateSnapshot(inspection.snapshot);
      return true;
    } catch {
      return false;
    }
  }

  async recognise() {
    let kind;
    let failure;
    try {
      kind = await this.probe();
    } catch (error) {
      failure = error;
    }
    if (kind === 'signal-run') return { game: 'signal-run' };
    if (!kind) {
      if (await this.signalRunAnswers()) return { game: 'signal-run' };
      return { game: 'unknown', reason: 'unreachable', detail: failure?.message ?? 'no answer' };
    }
    if (kind === 'other') this.installed = false;
    if (!this.installed) {
      let source;
      try {
        source = await this.loadSource();
      } catch (error) {
        return { game: 'unknown', reason: 'agent-missing', detail: error.message };
      }
      const started = Date.now();
      try {
        await this.client.install(source);
      } catch (error) {
        return { game: 'unknown', reason: 'agent-failed', detail: await this.installFailure(error, started) };
      }
      this.installed = true;
    }
    let hello;
    try {
      hello = validateHello(await this.client.call({ op: 'hello' }));
    } catch (error) {
      return { game: 'unknown', reason: 'agent-failed', detail: error.message };
    }
    if (hello.game === 'flamme-rouge' && hello.table.matched) return { game: 'flamme-rouge', hello };
    if (hello.game === 'flamme-rouge') return { game: 'unknown', reason: 'mismatch', problems: hello.table.problems };
    return { game: 'unknown', reason: 'unsupported' };
  }
}

const tables = 'Signal Run or the Workshop game Flamme Rouge [ENG] [RUS]';

export function recognitionMessage(result) {
  switch (result.reason) {
    case 'unreachable':
      return `Waiting for Tabletop Simulator. Start it and load ${tables}, and Buddy will join.`;
    case 'mismatch':
      return "This looks like Flamme Rouge, but the table isn't set up the way Buddy expects" +
        (result.problems?.length ? ': ' + result.problems.join('; ') : '') +
        '. Reload the Workshop game and Buddy will check again. Buddy takes no actions until then.';
    case 'agent-missing':
      return `${result.detail} Buddy can still play Signal Run.`;
    case 'agent-failed':
      return `Buddy could not start its helper on this table (${result.detail}). It will try again in a few seconds.`;
    default:
      return `This table isn't one Buddy can play yet. Load ${tables}. Buddy takes no actions here and will check again in a few seconds.`;
  }
}

// Checks every few seconds until a supported table is loaded, printing each new situation once.
export async function waitForSupportedTable({ recogniser, log, sleep = delay, stopped, recheckMs = 3000 }) {
  let last;
  while (!stopped()) {
    const result = await recogniser.recognise();
    if (result.game !== 'unknown') return result;
    const message = recognitionMessage(result);
    if (message !== last) log(message);
    last = message;
    if (stopped()) break;
    await sleep(recheckMs);
  }
  return null;
}
