// Buddy's tool helper (docs/desktop-assistants.md). A desktop assistant starts this small program and talks to it
// over standard input and output with the Model Context Protocol (JSON-RPC 2.0, one message per line). It offers
// three tools that reach Buddy's brain port on 127.0.0.1, using the port and token Buddy writes to its
// connection file in the user's local app data folder. Only protocol messages go to standard output.
import { createInterface } from 'node:readline';
import { pathToFileURL } from 'node:url';
import { brainFilePath, readConnection } from './brain.js';

const supportedVersions = ['2025-06-18', '2025-03-26', '2024-11-05'];
const serverInfo = { name: 'tts-buddy', title: 'TTS Buddy', version: '0.1.2' };
const defaultWaitSeconds = 25;

const notRunning = "Buddy isn't running, or isn't ready for a desktop assistant. Start Buddy with --assistant (for example " +
  'start-buddy.cmd --assistant), then call wait_for_decision again.';

const instructions = 'You can play a board game in Tabletop Simulator as Buddy. Call wait_for_decision, read the question, ' +
  'then call choose_move with its question_id and one of the offered letters. Repeat until the player says the game is over. ' +
  "You only choose among the letters Buddy offers; Buddy's rules engine checks each move and its table agent moves the pieces. " +
  'Sometimes, in a cooperative game, wait_for_decision gives you a chat message instead: answer it with say_in_chat. ' +
  "When Buddy is learning a Workshop mod, wait_for_decision may give you a study question about the mod's scripts instead: answer it with answer_study.";

export const tools = [
  {
    name: 'wait_for_decision',
    title: "Wait for Buddy's next decision",
    description: "Waits for Buddy's next decision in Tabletop Simulator and returns it: the public state of the table, Buddy's own " +
      'cards and a short list of legal moves, each with a letter. It waits for up to timeout_seconds (25 unless you say), then says ' +
      'nothing is waiting, so call it again to keep playing. You are playing as Buddy and you are seeing Buddy\'s own cards: keep ' +
      "them to yourself and don't repeat them to the player. You may only answer with choose_move and one of the offered letters. " +
      'Never try to control Tabletop Simulator, click the table or move pieces yourself.',
    inputSchema: {
      type: 'object',
      properties: {
        timeout_seconds: { type: 'integer', minimum: 1, maximum: 50, description: 'How long to wait for a decision, in seconds (1 to 50).' },
      },
      additionalProperties: false,
    },
    annotations: { readOnlyHint: true, openWorldHint: false },
  },
  {
    name: 'choose_move',
    title: "Choose Buddy's move",
    description: 'Answers the decision Buddy is waiting for, with its question_id and one letter. Only a letter listed in that question ' +
      'is accepted, and each question takes one answer: a letter that was not offered pauses Buddy. The optional reason is one short ' +
      "line shown to the player in Buddy's window, so never mention Buddy's cards or hand in it.",
    inputSchema: {
      type: 'object',
      properties: {
        question_id: { type: 'string', description: 'The question_id from wait_for_decision.' },
        letter: { type: 'string', pattern: '^[A-Z]$', description: 'One of the letters offered in that question.' },
        reason: { type: 'string', maxLength: 200, description: "Optional. One short public line, without Buddy's cards." },
      },
      required: ['question_id', 'letter'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
  },
  {
    name: 'say_in_chat',
    title: 'Say a line in the table chat',
    description: "Answers a chat question from wait_for_decision (docs/table-chat.md): Buddy's reply to a person at the table, in one " +
      'or two short sentences of plain British English, at most 200 characters, with no em dashes. Buddy sends it to the table chat. ' +
      "Chat questions only come in a cooperative game, where everything you know may be shared. Never claim to be a person.",
    inputSchema: {
      type: 'object',
      properties: {
        question_id: { type: 'string', description: 'The question_id of the chat question from wait_for_decision.' },
        text: { type: 'string', minLength: 1, maxLength: 200, description: "Buddy's reply." },
      },
      required: ['question_id', 'text'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
  },
  {
    name: 'answer_study',
    title: "Answer Buddy's study of a mod",
    description: 'Answers a study question from wait_for_decision (docs/mod-study.md): Buddy is learning a Tabletop Simulator Workshop ' +
      "mod and asks you to read part of its scripts. Send the JSON the question asks for, in exactly its shape, as text. Use your own " +
      "words and never copy the mod's code. Buddy checks the shape and may ask again once if it can't use the answer.",
    inputSchema: {
      type: 'object',
      properties: {
        question_id: { type: 'string', description: 'The question_id of the study question from wait_for_decision.' },
        json: { type: 'string', minLength: 2, maxLength: 400000, description: 'The JSON answer, as text.' },
      },
      required: ['question_id', 'json'],
      additionalProperties: false,
    },
    annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
  },
  {
    name: 'get_status',
    title: "Buddy's status",
    description: 'Says whether Buddy is running, which game it is playing and whether a decision is waiting. It never changes anything.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    annotations: { readOnlyHint: true, openWorldHint: false },
  },
];

const letterList = letters => letters.length < 2 ? letters.join('') : letters.slice(0, -1).join(', ') + ' or ' + letters.at(-1);
const textResult = (text, { isError = false, structured } = {}) => ({
  content: [{ type: 'text', text }],
  ...(structured && { structuredContent: structured }),
  isError,
});

export function createHelper({ file = brainFilePath(), fetchImpl = globalThis.fetch, write }) {
  async function brain(path, { method = 'GET', body, timeoutMs = 10_000 } = {}) {
    const connection = readConnection(file);
    if (!connection) return null;
    try {
      const response = await fetchImpl(connection.url + path, {
        method,
        headers: { authorization: 'Bearer ' + connection.token, ...(body && { 'content-type': 'application/json' }) },
        body: body && JSON.stringify(body),
        signal: AbortSignal.timeout(timeoutMs),
        redirect: 'error',
      });
      return { status: response.status, body: await response.json() };
    } catch {
      return null;
    }
  }

  const call = {
    async wait_for_decision(args) {
      const seconds = Math.min(Math.max(Math.round(Number(args.timeout_seconds ?? defaultWaitSeconds)) || defaultWaitSeconds, 1), 50);
      const reply = await brain(`/api/question?wait=${seconds * 1000}`, { timeoutMs: seconds * 1000 + 10_000 });
      if (!reply || reply.status !== 200) return textResult(notRunning);
      const asked = reply.body;
      if (!asked.waiting) {
        return textResult('Buddy has no decision waiting yet. Call wait_for_decision again to keep playing.', { structured: { waiting: false } });
      }
      if (asked.kind === 'study') {
        return textResult([
          `Buddy is studying a Workshop mod's scripts and asks you to read part ${asked.part} of ${asked.of}.`,
          `Question ID: ${asked.id}`,
          '',
          asked.prompt,
          '',
          `Answer by calling answer_study with question_id "${asked.id}" and your JSON, then call wait_for_decision again for the next part.`,
        ].join('\n'), { structured: { waiting: true, kind: 'study', questionId: asked.id, part: asked.part, of: asked.of } });
      }
      if (asked.kind === 'chat') {
        return textResult([
          `A person at the table said something to Buddy${asked.game ? ' in ' + asked.game : ''}.`,
          `Question ID: ${asked.id}`,
          '',
          asked.prompt,
          '',
          `Answer by calling say_in_chat with question_id "${asked.id}" and Buddy's reply, then call wait_for_decision again.`,
        ].join('\n'), { structured: { waiting: true, kind: 'chat', questionId: asked.id, prompt: asked.prompt, game: asked.game ?? null } });
      }
      return textResult([
        `Buddy is waiting for a decision${asked.game ? ' in ' + asked.game : ''}.`,
        `Question ID: ${asked.id}`,
        '',
        asked.prompt,
        '',
        `Answer by calling choose_move with question_id "${asked.id}" and one letter: ${letterList(asked.letters)}.`,
      ].join('\n'), { structured: { waiting: true, questionId: asked.id, letters: asked.letters, prompt: asked.prompt, game: asked.game ?? null } });
    },

    async choose_move(args) {
      if (typeof args.question_id !== 'string' || typeof args.letter !== 'string') {
        return textResult('Give the question_id from wait_for_decision and one letter.', { isError: true });
      }
      const reply = await brain('/api/answer', {
        method: 'POST',
        body: { id: args.question_id, letter: args.letter.trim().toUpperCase(), ...(typeof args.reason === 'string' && { reason: args.reason }) },
      });
      if (!reply) return textResult(notRunning, { isError: true });
      if (reply.status === 200) return textResult(`Buddy took ${reply.body.letter}. Call wait_for_decision for the next decision.`);
      return textResult(reply.body?.error ?? 'Buddy did not accept that answer.', { isError: true });
    },

    async say_in_chat(args) {
      if (typeof args.question_id !== 'string' || typeof args.text !== 'string') {
        return textResult('Give the question_id of the chat question and the text to say.', { isError: true });
      }
      const reply = await brain('/api/chat', { method: 'POST', body: { id: args.question_id, text: args.text } });
      if (!reply) return textResult(notRunning, { isError: true });
      if (reply.status === 200) return textResult('Buddy will say it in the table chat. Call wait_for_decision to carry on.');
      return textResult(reply.body?.error ?? 'Buddy did not take that line.', { isError: true });
    },

    async answer_study(args) {
      if (typeof args.question_id !== 'string' || typeof args.json !== 'string') {
        return textResult('Give the question_id of the study question and the JSON answer as text.', { isError: true });
      }
      const reply = await brain('/api/study', { method: 'POST', body: { id: args.question_id, text: args.json }, timeoutMs: 30_000 });
      if (!reply) return textResult(notRunning, { isError: true });
      if (reply.status === 200) return textResult('Buddy has the answer and is checking it. Call wait_for_decision for the next part.');
      return textResult(reply.body?.error ?? 'Buddy did not take that answer.', { isError: true });
    },

    async get_status() {
      const reply = await brain('/api/status');
      if (!reply || reply.status !== 200) return textResult(notRunning);
      const { game, waiting } = reply.body;
      return textResult(`Buddy is running${game ? ' and playing ' + game : ''}. ` +
        (waiting ? 'A decision is waiting: call wait_for_decision to see it.' : 'No decision is waiting.'));
    },
  };

  const reply = (id, result) => write({ jsonrpc: '2.0', id, result });
  const fail = (id, code, message) => write({ jsonrpc: '2.0', id, error: { code, message } });

  return async function handle(line) {
    if (!line.trim()) return;
    let message;
    try {
      message = JSON.parse(line);
    } catch {
      return fail(null, -32700, 'Parse error');
    }
    if (!message || typeof message !== 'object' || Array.isArray(message) || message.jsonrpc !== '2.0' || typeof message.method !== 'string') {
      return fail(message?.id ?? null, -32600, 'Invalid request');
    }
    const { id, method, params = {} } = message;
    const isNotification = id === undefined;
    if (isNotification) return undefined;
    switch (method) {
      case 'initialize': {
        const asked = params.protocolVersion;
        return reply(id, {
          protocolVersion: supportedVersions.includes(asked) ? asked : supportedVersions[0],
          capabilities: { tools: {} },
          serverInfo,
          instructions,
        });
      }
      case 'ping':
        return reply(id, {});
      case 'tools/list':
        return reply(id, { tools });
      case 'tools/call': {
        const tool = call[params.name];
        if (!tool) return fail(id, -32602, `Unknown tool: ${String(params.name).slice(0, 60)}`);
        try {
          return reply(id, await tool(params.arguments ?? {}));
        } catch {
          return reply(id, textResult('The tool helper could not finish that call.', { isError: true }));
        }
      }
      default:
        return fail(id, -32601, 'Method not found');
    }
  };
}

// Runs the helper on standard input and output until its client closes standard input.
export function runHelper({ input = process.stdin, output = process.stdout, file } = {}) {
  const handle = createHelper({ file, write: message => output.write(JSON.stringify(message) + '\n') });
  const lines = createInterface({ input, crlfDelay: Infinity });
  const inFlight = new Set();
  lines.on('line', line => {
    const work = handle(line).finally(() => inFlight.delete(work));
    inFlight.add(work);
  });
  return new Promise(resolve => lines.once('close', async () => {
    await Promise.allSettled([...inFlight]);
    resolve();
  }));
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  await runHelper();
  process.exit(0);
}
