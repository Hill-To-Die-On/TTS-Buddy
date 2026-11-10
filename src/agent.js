import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { isAbsolute, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { asciiJson, luaString } from './lua.js';

// Talking to Buddy's in-game agent (protocol version 1 in docs/workshop-attach.md).
// Every request goes through call(), which adds a call ID and checks the reply echoes it.
// How a request reaches the table is a transport, so the fallback (agent installed as the Global
// script, answering through onExternalMessage) can replace executeTransport without changing callers.

export const repositoryRoot = fileURLToPath(new URL('..', import.meta.url));
export const flammeRougeManifest = 'tts/flamme-rouge/agent-files.json';

function replyCallId(value) {
  if (typeof value !== 'string') return undefined;
  try {
    return JSON.parse(value)?.callId;
  } catch {
    return undefined;
  }
}

// The agent is loaded and called through "Execute Lua Code" on Global.
export function executeTransport(bridge) {
  return {
    name: 'execute',
    exchange(callId, requestJson, { timeoutMs } = {}) {
      return bridge.execute(`return TTSBuddy.handle(${luaString(requestJson)})`, {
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
  constructor(transport) {
    this.transport = transport;
  }

  install(source, options) {
    return this.transport.install(source, options);
  }

  async call(request, options) {
    const callId = randomUUID();
    const responseJson = await this.transport.exchange(callId, asciiJson({ ...request, protocol: 1, callId }), options);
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
    return response;
  }
}

// Paths in the manifest are from the repository root. Only Lua files inside it are read.
function safePath(path) {
  return typeof path === 'string' && path.endsWith('.lua') && !isAbsolute(path) && !/^[a-z]:/i.test(path) &&
    !normalize(path).split(/[\\/]/).includes('..');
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
  return sources.join('\n').replace(/\r\n/g, '\n');
}
