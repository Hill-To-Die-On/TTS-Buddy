import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { AgentClient, executeTransport, flammeRougeManifest, horrifiedManifest, imperialAssaultManifest, loadAgentSource } from './agent.js';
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

// The Workshop games Buddy has a table agent for, tried in this order on a table that isn't Signal Run. A game whose
// hello lists protocol version 2 (docs/multi-seat.md) is played with the several-seat loop.
export const workshopAgents = [
  { game: 'flamme-rouge', manifest: flammeRougeManifest },
  { game: 'horrified', manifest: horrifiedManifest, protocol: 2 },
  { game: 'imperial-assault', manifest: imperialAssaultManifest, protocol: 2 },
];
const games = new Set(workshopAgents.map(entry => entry.game));

export function validateHello(reply) {
  const table = reply?.table;
  let problems = table?.problems ?? [];
  if (problems && !Array.isArray(problems) && typeof problems === 'object' && Object.keys(problems).length === 0) problems = [];
  if (reply?.ok !== true || typeof reply.agent !== 'string' || reply.agent.length > 100 || typeof reply.game !== 'string' ||
      !table || typeof table.matched !== 'boolean' || !Array.isArray(problems) || problems.some(item => typeof item !== 'string')) {
    throw Error('Invalid hello reply');
  }
  let protocols = reply.protocols ?? [1];
  if (!Array.isArray(protocols) || protocols.length > 10 || !protocols.every(n => Number.isInteger(n) && n >= 1 && n <= 99)) throw Error('Invalid hello reply');
  protocols = [...new Set(protocols)];
  return {
    agent: plain(reply.agent, 100),
    game: games.has(reply.game) ? reply.game : 'unknown',
    protocols,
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
    bridge, client = new AgentClient(executeTransport(bridge)), loadSource = manifest => loadAgentSource({ manifest }), errorGraceMs = 500,
    agents = workshopAgents,
  }) {
    this.bridge = bridge;
    this.client = client;
    this.loadSource = loadSource;
    this.errorGraceMs = errorGraceMs;
    this.agents = agents;
    // Each agent is sent once per table: on the first check, and again only if the table lost it. The one in
    // place is asked first on later checks; the others are only tried again on a new table.
    this.installed = null;
    this.tried = new Set();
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
    if (kind === 'other') {
      this.installed = null;
      this.tried = new Set();
    }
    if (this.installed) {
      const result = await this.ask(this.installed);
      if (result.game !== 'unknown' || result.reason !== 'unsupported') return result;
    }
    let missing = null;
    for (const agent of this.agents) {
      if (this.tried.has(agent.game)) continue;
      let source;
      try {
        source = await this.loadSource(agent.manifest);
      } catch (error) {
        missing ??= error.message;
        continue;
      }
      const started = Date.now();
      try {
        await this.client.install(source);
      } catch (error) {
        return { game: 'unknown', reason: 'agent-failed', detail: await this.installFailure(error, started) };
      }
      this.tried.add(agent.game);
      this.installed = agent;
      const result = await this.ask(agent);
      if (result.game !== 'unknown' || result.reason !== 'unsupported') return result;
    }
    if (missing && !this.tried.size) return { game: 'unknown', reason: 'agent-missing', detail: missing };
    return { game: 'unknown', reason: 'unsupported' };
  }

  // hello is asked at protocol version 1, and again at version 2 if the agent only answers that.
  async hello() {
    let reply = await this.client.call({ op: 'hello' }, { protocol: 1 });
    if (reply?.ok === false) reply = await this.client.call({ op: 'hello' }, { protocol: 2 });
    return validateHello(reply);
  }

  async ask(agent) {
    let hello;
    try {
      hello = await this.hello();
    } catch (error) {
      return { game: 'unknown', reason: 'agent-failed', detail: error.message };
    }
    if (hello.game !== agent.game) return { game: 'unknown', reason: 'unsupported' };
    if (!hello.table.matched) return { game: 'unknown', reason: 'mismatch', problems: hello.table.problems, title: titles[agent.game] };
    if (agent.protocol === 2 && !hello.protocols.includes(2)) {
      return { game: 'unknown', reason: 'agent-failed', detail: `its ${titles[agent.game]} helper does not speak protocol version 2` };
    }
    return { game: agent.game, hello, protocol: agent.protocol === 2 ? 2 : 1 };
  }
}

const titles = { 'flamme-rouge': 'Flamme Rouge', horrified: 'Horrified', 'imperial-assault': 'Imperial Assault' };

const tables = 'Signal Run, or the Workshop game Flamme Rouge [ENG] [RUS], Horrified - All Versions + Krampus Expansion - HD or Imperial Assault 3D';

export function recognitionMessage(result) {
  switch (result.reason) {
    case 'unreachable':
      return `Waiting for Tabletop Simulator. Start it and load ${tables}, and Buddy will join.`;
    case 'mismatch':
      return `This looks like ${result.title ?? 'Flamme Rouge'}, but the table isn't set up the way Buddy expects` +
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
