import { spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { cpus as osCpus, freemem as osFreemem, totalmem as osTotalmem } from 'node:os';
import { win32 } from 'node:path';
import { performance } from 'node:perf_hooks';
import { setTimeout as delay } from 'node:timers/promises';

// Hardware and resource awareness (docs/resource-awareness.md). Buddy shares the PC with Tabletop Simulator and
// Windows, so it measures what is free before it loads a model and backs off while it plays.

// Sizes are in bytes. Messages show whole GB of 2^30 bytes, as Windows and nvidia-smi count them.
export const GB = 2 ** 30;
const MiB = 2 ** 20;

// Each game keeps this much graphics memory free once its table is loaded (decision 2 and 8).
export const defaultResources = Object.freeze({ graphicsReserveBytes: 3 * GB });
// Buddy also keeps this much system memory free for Windows.
export const systemReserveBytes = 4 * GB;
// A model needs its size on disk plus room for Buddy's 2048-token context and working buffers.
export const contextAllowanceBytes = GB;
// Back-off while playing (decision 6).
export const slowCallMs = 3000;
export const lowGraphicsBytes = GB / 2;
// A model over this size is large: the cautious limit when graphics memory can't be measured, and the limit while
// the processor is busy, because a large model slows the whole PC down while it thinks.
export const largeModelBytes = 6 * GB;
// The processor counts as busy at this share of its time or more, over a one-second sample.
export const highProcessorLoad = 0.85;
const processorSampleMs = 1000;

export const nvidiaSmiArgs = ['--query-gpu=name,memory.total,memory.used,memory.free,utilization.gpu', '--format=csv,noheader,nounits'];
const nvidiaSmiTimeoutMs = 3000;

// The driver installs nvidia-smi.exe in System32 (or NVSMI on older drivers). A full path avoids running a
// program of the same name from the current folder.
export function nvidiaSmiCommand({ platform = process.platform, env = process.env, exists = existsSync } = {}) {
  if (platform !== 'win32') return 'nvidia-smi';
  const places = [
    win32.join(env.SystemRoot || 'C:\\Windows', 'System32', 'nvidia-smi.exe'),
    win32.join(env.ProgramFiles || 'C:\\Program Files', 'NVIDIA Corporation', 'NVSMI', 'nvidia-smi.exe'),
  ];
  return places.find(place => exists(place)) ?? 'nvidia-smi.exe';
}

// Runs a program with an argument array (no shell) and returns what it printed. On timeout Buddy stops waiting
// but leaves the program to finish on its own: Buddy never stops a process.
export function runCommand(command, args, { timeoutMs = nvidiaSmiTimeoutMs, maxBytes = 65536 } = {}) {
  return new Promise((resolve, reject) => {
    let child;
    try {
      child = spawn(command, args, { shell: false, windowsHide: true, stdio: ['ignore', 'pipe', 'ignore'] });
    } catch (error) {
      reject(error);
      return;
    }
    let output = '';
    let settled = false;
    const finish = (error, value) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      if (error) {
        child.stdout?.destroy();
        child.unref();
        reject(error);
      } else {
        resolve(value);
      }
    };
    const timer = setTimeout(() => finish(Object.assign(Error(command + ' timed out'), { code: 'ETIMEDOUT' })), timeoutMs);
    child.stdout.setEncoding('utf8');
    child.stdout.on('data', chunk => {
      output += chunk;
      if (output.length > maxBytes) finish(Object.assign(Error(command + ' printed too much'), { code: 'EXIT' }));
    });
    child.once('error', error => finish(error));
    child.once('close', code => {
      if (code === 0) finish(null, output);
      else finish(Object.assign(Error(command + ' exited with ' + code), { code: 'EXIT' }));
    });
  });
}

// One line per card: name, total, used and free memory in MiB, then utilisation in percent. The first card that
// reads cleanly is the one Buddy plans with.
export function parseNvidiaSmi(text) {
  for (const line of String(text).split(/\r?\n/)) {
    const fields = line.split(',').map(field => field.trim());
    if (fields.length < 5) continue;
    const number = field => (/^\d+(\.\d+)?$/.test(field) ? Number(field) : null);
    const [total, used, free, utilization] = fields.slice(-4).map(number);
    if (!(total > 0) || free === null || free > total) continue;
    return {
      name: fields.slice(0, -4).join(',').replace(/[^\x20-\x7e]/g, '').slice(0, 100),
      totalBytes: total * MiB,
      usedBytes: used === null ? null : used * MiB,
      freeBytes: free * MiB,
      utilization,
    };
  }
  return null;
}

function nvidiaProblem(error) {
  if (error?.code === 'ENOENT') return 'nvidia-smi was not found';
  if (error?.code === 'ETIMEDOUT') return 'nvidia-smi did not answer in time';
  return 'nvidia-smi gave no reading';
}

// The share of processor time spent busy between two readings of os.cpus(), from 0 to 1, or null when no time
// passed or the readings don't match.
export function processorBusy(before, after) {
  if (!Array.isArray(before) || !Array.isArray(after) || before.length !== after.length || !before.length) return null;
  let total = 0;
  let idle = 0;
  for (let core = 0; core < after.length; core++) {
    const was = before[core]?.times ?? {};
    const is = after[core]?.times ?? {};
    for (const key of ['user', 'nice', 'sys', 'idle', 'irq']) total += (Number(is[key]) || 0) - (Number(was[key]) || 0);
    idle += (Number(is.idle) || 0) - (Number(was.idle) || 0);
  }
  if (!(total > 0)) return null;
  return Math.min(1, Math.max(0, 1 - idle / total));
}

async function sampleProcessor(cpus, ms, wait) {
  try {
    const before = cpus();
    await wait(ms);
    const busy = processorBusy(before, cpus());
    return busy === null ? null : { busy };
  } catch {
    return null;
  }
}

// Total and free graphics memory (from nvidia-smi), system memory and processor load. A PC where graphics memory
// can't be read gets graphics: null and the reason. The processor is sampled for processorMs while nvidia-smi
// runs; processorMs: 0 takes a graphics-only reading, as the in-play check does.
export async function measureHardware({
  run = runCommand, command = nvidiaSmiCommand(), timeoutMs = nvidiaSmiTimeoutMs, totalmem = osTotalmem, freemem = osFreemem,
  cpus = osCpus, processorMs = processorSampleMs, wait = delay,
} = {}) {
  const system = { totalBytes: totalmem(), freeBytes: freemem() };
  const sampling = processorMs > 0 ? sampleProcessor(cpus, processorMs, wait) : Promise.resolve(null);
  let graphics = null;
  let problem;
  try {
    graphics = parseNvidiaSmi(await run(command, nvidiaSmiArgs, { timeoutMs }));
    if (!graphics) problem = nvidiaProblem();
  } catch (error) {
    problem = nvidiaProblem(error);
  }
  return { graphics, ...(problem && { problem }), system, processor: await sampling };
}

// Whole GB for messages. "Up to" figures round down, so Buddy never offers memory that isn't there.
export function gbText(bytes, { floor = false } = {}) {
  const whole = (floor ? Math.floor : Math.round)(bytes / GB);
  return whole < 1 ? 'less than 1 GB' : `${whole} GB`;
}

export const modelNeed = sizeBytes => (Number(sizeBytes) || 0) + contextAllowanceBytes;

// What Buddy can spare for a model on this PC while the game keeps its reserve.
export function planBudget(hardware, resources = defaultResources) {
  const reserve = resources?.graphicsReserveBytes ?? defaultResources.graphicsReserveBytes;
  const graphics = hardware?.graphics ?? null;
  const system = hardware?.system;
  const systemShort = Boolean(system) && system.freeBytes < systemReserveBytes;
  // A busy processor rules out a large model, loaded or not (heavy). Without a graphics reading the cautious size
  // rule already keeps every model small.
  const processorBusy = (hardware?.processor?.busy ?? 0) >= highProcessorLoad;
  const heavy = sizeBytes => processorBusy && (Number(sizeBytes) || 0) > largeModelBytes;
  if (!graphics) {
    return { measured: false, reserve, roomForGame: true, systemShort, processorBusy, heavy, spare: Infinity, fits: () => !systemShort };
  }
  const spare = graphics.freeBytes - reserve;
  return {
    measured: true,
    reserve,
    graphics,
    system,
    systemShort,
    processorBusy,
    heavy,
    roomForGame: spare >= 0,
    spare,
    fits: sizeBytes => !systemShort && !heavy(sizeBytes) && spare >= modelNeed(sizeBytes),
  };
}

export const processorLine = processor =>
  `The processor is at ${Math.round(processor.busy * 100)}% over the last second, so Buddy won't use a local model over ${gbText(largeModelBytes)}, which would slow the game down.`;

const joinAnd = items => items.length < 3 ? items.join(' and ') : items.slice(0, -1).join(', ') + ' and ' + items.at(-1);

// "LM Studio has qwen3.5-27b loaded." for each model already in memory.
export function loadedText(loaded = []) {
  const items = loaded.slice(0, 4).map(entry => `${entry.provider} has ${entry.name} loaded`);
  return items.length ? joinAnd(items) + '.' : '';
}

export const cardText = graphics => `${gbText(graphics.totalBytes)} graphics card, ${gbText(graphics.freeBytes)} free.`;
const reserveText = reserve => `${gbText(reserve)} free for Tabletop Simulator and Windows`;
const sentence = parts => parts.filter(Boolean).join(' ');

export function unmeasuredLine(problem) {
  return `Buddy could not read the graphics card's memory (${problem || 'no reading'}), so it will play safe: it won't use a model over 6 GB or load one beside another model.`;
}

export function systemShortText(system) {
  return `This PC has ${gbText(system.freeBytes)} of memory free and Buddy keeps ${gbText(systemReserveBytes)} free for Windows, so it won't load a model.`;
}

// The one start-up line (decision 5): the card, what is free, what is loaded and what Buddy decided.
export function hardwareLine(hardware, resources, loaded = []) {
  const plan = planBudget(hardware, resources);
  if (!plan.measured) return unmeasuredLine(hardware?.problem);
  let decision;
  const loadable = plan.spare - contextAllowanceBytes;
  if (!plan.roomForGame) {
    decision = `Buddy needs ${reserveText(plan.reserve)}, so it won't use a local model.`;
  } else if (plan.systemShort || loadable < GB) {
    decision = `Buddy keeps ${reserveText(plan.reserve)}, so it will only use a model that is already loaded.`;
  } else if (loaded.length) {
    decision = `Buddy keeps ${reserveText(plan.reserve)}, so it can use a model that is already loaded or load another of up to ${gbText(loadable, { floor: true })}.`;
  } else {
    decision = `Buddy keeps ${reserveText(plan.reserve)}, so it can load a model of up to ${gbText(loadable, { floor: true })}.`;
  }
  return sentence([cardText(plan.graphics), loadedText(loaded), decision, plan.roomForGame && plan.systemShort && systemShortText(plan.system)]);
}

// When the card is already short of memory (decision 4).
export function noRoomAdvice(loaded = []) {
  const names = loaded.slice(0, 4).map(entry => `${entry.name} in ${entry.provider}`);
  return names.length
    ? `Unload ${joinAnd(names)} to make room, or start with --baseline to play against the rules-based Buddy.`
    : 'Close programs that use the graphics card to make room, or start with --baseline to play against the rules-based Buddy.';
}

export const noFitLine = 'No local model fits in the graphics memory Buddy can spare. ' +
  'Unload a model or close programs that use the graphics card, or start with --baseline to play against the rules-based Buddy.';

export function skipLine(label, sizeBytes, plan) {
  return `Buddy won't load ${label}: it needs about ${gbText(modelNeed(sizeBytes))} of graphics memory and only ${gbText(Math.max(plan.spare, 0), { floor: true })} can be spared.`;
}

// A model pinned with TTS_BUDDY_MODEL (decision 7): the same findings, and a clear warning when it doesn't fit.
// isLoaded says it is already in memory; sizeBytes is its size on disk, or undefined when Buddy couldn't find it.
export function pinnedLines(hardware, resources, loaded, model, { isLoaded = false, sizeBytes } = {}) {
  const plan = planBudget(hardware, resources);
  if (!plan.measured) return [`Buddy could not read the graphics card's memory (${hardware?.problem || 'no reading'}), so it can't check that ${model} fits.`];
  const findings = [cardText(plan.graphics), loadedText(loaded)];
  const tail = 'Buddy will use it because TTS_BUDDY_MODEL is set, but the game may slow down or stop responding.';
  if (!plan.roomForGame) {
    return [
      sentence([...findings, `Buddy needs ${reserveText(plan.reserve)}.`]),
      `Warning: there is no room for ${model} beside the game. ${tail}`,
    ];
  }
  if (isLoaded) return [sentence([...findings, `Buddy keeps ${reserveText(plan.reserve)}, and ${model} fits.`])];
  if (sizeBytes === undefined) {
    return [sentence([...findings, `Buddy keeps ${reserveText(plan.reserve)}, but it could not find ${model} in Ollama to check that it fits.`])];
  }
  if (plan.systemShort) {
    return [
      sentence([...findings, `Buddy keeps ${reserveText(plan.reserve)}.`]),
      `Warning: this PC has ${gbText(plan.system.freeBytes)} of memory free and Buddy keeps ${gbText(systemReserveBytes)} free for Windows. ${tail}`,
    ];
  }
  if (!plan.fits(sizeBytes)) {
    return [
      sentence([...findings, `Buddy keeps ${reserveText(plan.reserve)}.`]),
      `Warning: ${model} needs about ${gbText(modelNeed(sizeBytes))} of graphics memory and only ${gbText(plan.spare, { floor: true })} can be spared. ${tail}`,
    ];
  }
  return [sentence([...findings, `Buddy keeps ${reserveText(plan.reserve)}, and ${model} fits.`])];
}

// Watches the game while Buddy plays (decision 6). Two table calls in a row over slowMs, or free graphics memory
// under lowBytes, each give one reason to pause. The session pauses once, says why and waits for resume.
export class Strain {
  constructor({
    readGraphics, slowMs = slowCallMs, inARow = 2, lowBytes = lowGraphicsBytes, checkEveryMs = 5000, now = () => performance.now(),
  } = {}) {
    this.readGraphics = readGraphics;
    this.slowMs = slowMs;
    this.inARow = inARow;
    this.lowBytes = lowBytes;
    this.checkEveryMs = checkEveryMs;
    this.now = now;
    this.reset();
  }

  // After resume Buddy starts counting again and takes a fresh reading.
  reset() {
    this.slowCalls = 0;
    this.lastRead = null;
    this.lastGraphics = null;
  }

  // Called after each table call with how long it took. Returns a reason to pause, or null.
  call(durationMs) {
    if (!(durationMs > this.slowMs)) {
      this.slowCalls = 0;
      return null;
    }
    this.slowCalls++;
    if (this.slowCalls < this.inARow) return null;
    this.slowCalls = 0;
    const seconds = this.slowMs / 1000;
    return `Buddy paused because the table took more than ${seconds} ${seconds === 1 ? 'second' : 'seconds'} to answer ${this.inARow === 2 ? 'twice' : this.inARow + ' times'} in a row, ` +
      'which suggests the game is struggling. Type resume when it runs smoothly again.';
  }

  // Called before Buddy asks a model for a move. Reads graphics memory at most every checkEveryMs.
  async memory() {
    if (!this.readGraphics) return null;
    const now = this.now();
    if (this.lastRead === null || now - this.lastRead >= this.checkEveryMs) {
      this.lastRead = now;
      try {
        this.lastGraphics = await this.readGraphics();
      } catch {
        this.lastGraphics = null;
      }
    }
    const free = this.lastGraphics?.freeBytes;
    if (!Number.isFinite(free) || free >= this.lowBytes) return null;
    return `Buddy paused because the graphics card has less than ${Math.max(1, Math.ceil(this.lowBytes / GB))} GB free, ` +
      "and the game can freeze when it runs out. Close programs or unload models you don't need, then type resume.";
  }
}

// Times the table's answers while a model answers its start-up sample turn (decision 8). It asks the table
// (ping) one call at a time, intervalMs apart, until stop(). If two answers in a row take over slowMs, the model
// is too heavy for this PC right now, whatever the memory figures say. stop() waits for a call in flight, so the
// table connection is free again afterwards. It also reads processor load at most every processorEveryMs: two busy
// readings in a row (busy) mean the processor stayed busy while the model was thinking.
export function startTableWatch({
  ping, slowMs = slowCallMs, inARow = 2, intervalMs = 1000, now = () => performance.now(), cpus = osCpus, processorEveryMs = processorSampleMs,
}) {
  const strain = new Strain({ slowMs, inARow, now });
  const halt = new AbortController();
  let slow = false;
  let busy = false;
  let answers = 0;
  let busyReadings = 0;
  let last = null;
  const readProcessor = () => {
    try {
      if (last && now() - last.at < processorEveryMs) return;
      const reading = cpus();
      if (last) {
        const share = processorBusy(last.reading, reading);
        busyReadings = share !== null && share >= highProcessorLoad ? busyReadings + 1 : 0;
        if (busyReadings >= 2) busy = true;
      }
      last = { at: now(), reading };
    } catch {
      // No processor reading, no processor verdict.
    }
  };
  const running = (async () => {
    readProcessor();
    while (!halt.signal.aborted) {
      const started = now();
      try {
        await ping();
      } catch {
        // A failed or timed-out answer still counts by how long it took.
      }
      answers++;
      readProcessor();
      if (strain.call(now() - started)) {
        slow = true;
        return;
      }
      await delay(intervalMs, undefined, { signal: halt.signal }).catch(() => {});
    }
  })();
  return {
    async stop() {
      halt.abort();
      await running;
      return { slow, answers, busy };
    },
  };
}
