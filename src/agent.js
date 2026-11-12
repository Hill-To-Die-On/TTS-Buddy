import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { isAbsolute, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { asciiJson, luaString } from './lua.js';

// Talking to Buddy's in-game agent (protocol version 1 in docs/workshop-attach.md).
// Every request goes through call(), which adds a call ID and checks the reply echoes it.
// How a request reaches the table is a transport. The live game confirmed that executed code keeps
// its globals, so executeTransport is the one in use; call() stays the single seam all the same.

export const repositoryRoot = fileURLToPath(new URL('..', import.meta.url));
export const flammeRougeManifest = 'tts/flamme-rouge/agent-files.json';
export const horrifiedManifest = 'tts/horrified/agent-files.json';
export const imperialAssaultManifest = 'tts/imperial-assault/agent-files.json';

function replyCallId(value) {
  if (typeof value !== 'string') return undefined;
  try {
    return JSON.parse(value)?.callId;
  } catch {
    return undefined;
  }
}

// The Lua that runs one call. A Lua error would give a return with no value and the error text in a
// separate message, so the call runs under pcall and an error comes back as a JSON reply with the
// call ID. A missing agent (for example, after another table was loaded) is reported the same way.
export function callScript(callId, requestJson) {
  const missing = asciiJson({ ok: false, callId, agentMissing: true, error: "Buddy's table agent is not loaded" });
  return [
    '-- TTS Buddy call',
    `if type(TTSBuddy) ~= 'table' or type(TTSBuddy.handle) ~= 'function' then return ${luaString(missing)} end`,
    `local ok, reply = pcall(TTSBuddy.handle, ${luaString(requestJson)})`,
    "if ok and type(reply) == 'string' then return reply end",
    `return JSON.encode({ok = false, callId = ${luaString(callId)}, luaError = true, error = ok and 'TTSBuddy.handle returned no text' or tostring(reply)})`,
  ].join('\n');
}

// The agent is loaded and called through "Execute Lua Code" on Global.
export function executeTransport(bridge) {
  return {
    name: 'execute',
    exchange(callId, requestJson, { timeoutMs } = {}) {
      return bridge.execute(callScript(callId, requestJson), {
        timeoutMs,
        accept: value => replyCallId(value) === callId,
      });
    },
    // The source runs as one chunk. The marker return tells Buddy it ran to the end without an error.
    async install(source, { timeoutMs = 15000 } = {}) {
      const marker = 'tts-buddy-installed:' + randomUUID();
      await bridge.execute(`${source}\nreturn ${luaString(marker)}`, { timeoutMs, accept: value => value === marker });
    },
  };
}

export class AgentClient {
  // protocol is the version every request carries unless a call says otherwise: 1 (docs/workshop-attach.md), or 2
  // for a game with several seats (docs/multi-seat.md).
  constructor(transport, { protocol = 1 } = {}) {
    this.transport = transport;
    this.protocol = protocol;
  }

  install(source, options) {
    return this.transport.install(source, options);
  }

  async call(request, options = {}) {
    const callId = randomUUID();
    const { protocol = this.protocol, ...rest } = options;
    const responseJson = await this.transport.exchange(callId, asciiJson({ ...request, protocol, callId }), rest);
    let response;
    try {
      response = JSON.parse(responseJson);
    } catch {
      throw Error('Unclear table reply');
    }
    if (!response || typeof response !== 'object' || Array.isArray(response) ||
        response.callId !== callId || typeof response.ok !== 'boolean') {
      throw Error('Unclear table reply');
    }
    // Errors caught by the call script, as opposed to the agent's own ok:false answers. An error
    // part-way through a request leaves its outcome unknown, so it is never treated as settled.
    const detail = String(response.error ?? '').replace(/[\x00-\x1f\x7f]/g, ' ').slice(0, 300);
    if (response.agentMissing === true) throw Object.assign(Error(detail || "Buddy's table agent is not loaded"), { agentMissing: true });
    if (response.luaError === true) throw Error('Table script error: ' + detail);
    return response;
  }
}

// Paths in the manifest are from the repository root. Only Lua files inside it are read.
function safePath(path) {
  return typeof path === 'string' && path.endsWith('.lua') && !isAbsolute(path) && !/^[a-z]:/i.test(path) &&
    !normalize(path).split(/[\\/]/).includes('..');
}

// The chunk sent to the table: the files in order. A scoped manifest ({scoped: true, files: [...]}) puts each file in a
// do block of its own, so each keeps its own 200 locals (Lua's limit for one function); files share only globals.
export function agentBundle(sources, scoped = false) {
  return scoped ? sources.map(source => `do\n${source}\nend`).join('\n') : sources.join('\n');
}

export async function loadAgentSource({ root = repositoryRoot, manifest = flammeRougeManifest } = {}) {
  let text;
  try {
    text = await readFile(join(root, manifest), 'utf8');
  } catch (error) {
    if (error.code === 'ENOENT') {
      throw Error(`Buddy's table agent is missing: ${manifest} was not found. Extract the whole TTS Buddy folder again.`);
    }
    throw Error(`Buddy's table agent list ${manifest} could not be read (${error.code ?? error.message}).`);
  }
  let listed;
  try {
    listed = JSON.parse(text);
  } catch {
    throw Error(`Buddy's table agent list ${manifest} could not be read (not valid JSON).`);
  }
  const files = Array.isArray(listed) ? listed : listed?.files;
  if (!Array.isArray(files) || files.length === 0) throw Error(`Buddy's table agent list ${manifest} lists no files.`);
  const sources = [];
  for (const file of files) {
    if (!safePath(file)) throw Error(`Buddy's table agent list ${manifest} names ${JSON.stringify(file)}, which is not a Lua file inside the TTS Buddy folder.`);
    try {
      sources.push(await readFile(join(root, file), 'utf8'));
    } catch {
      throw Error(`Buddy's table agent is incomplete: ${file} was not found. Extract the whole TTS Buddy folder again.`);
    }
  }
  return agentBundle(sources, listed?.scoped === true).replace(/\r\n/g, '\n');
}
