import assert from 'node:assert/strict';
import test from 'node:test';
import {
  GB, Strain, defaultResources, gbText, hardwareLine, measureHardware, modelNeed, nvidiaSmiArgs, nvidiaSmiCommand,
  parseNvidiaSmi, planBudget, processorLine, runCommand, startTableWatch,
} from '../src/resources.js';

const MiB = 2 ** 20;
// What nvidia-smi printed on the development PC with a 27B model loaded in LM Studio beside Tabletop Simulator.
const busyCard = 'NVIDIA GeForce RTX 4090, 24564, 23231, 908, 100\r\n';
const system = { totalmem: () => 64 * GB, freemem: () => 40 * GB };

function fakeRun(output) {
  const calls = [];
  const run = async (command, args, options) => {
    calls.push({ command, args, options });
    if (output instanceof Error) throw output;
    return output;
  };
  return { run, calls };
}

const card = (freeGb, totalGb = 24) => ({ name: 'Test card', totalBytes: totalGb * GB, usedBytes: (totalGb - freeGb) * GB, freeBytes: freeGb * GB, utilization: 10 });
const measured = (freeGb, { systemFreeGb = 40 } = {}) => ({ graphics: card(freeGb), system: { totalBytes: 64 * GB, freeBytes: systemFreeGb * GB } });

test('nvidia-smi output is read as bytes of graphics memory', () => {
  assert.deepEqual(parseNvidiaSmi(busyCard), {
    name: 'NVIDIA GeForce RTX 4090', totalBytes: 24564 * MiB, usedBytes: 23231 * MiB, freeBytes: 908 * MiB, utilization: 100,
  });
  assert.equal(parseNvidiaSmi('NVIDIA GeForce RTX 4090, 24564, [N/A], 908, [N/A]').utilization, null);
  for (const bad of ['', 'No devices were found', 'card, [N/A], 1, 2, 3', 'card, 100, 1, 200, 3', 'card, 0, 0, 0, 0']) {
    assert.equal(parseNvidiaSmi(bad), null, bad);
  }
});

test('Buddy runs nvidia-smi with an argument array and a short timeout, and reads system memory', async () => {
  const { run, calls } = fakeRun(busyCard);
  const hardware = await measureHardware({ run, command: 'nvidia-smi.exe', ...system });
  assert.deepEqual(calls, [{
    command: 'nvidia-smi.exe',
    args: ['--query-gpu=name,memory.total,memory.used,memory.free,utilization.gpu', '--format=csv,noheader,nounits'],
    options: { timeoutMs: 3000 },
  }]);
  assert.deepEqual(nvidiaSmiArgs, calls[0].args);
  assert.equal(hardware.graphics.freeBytes, 908 * MiB);
  assert.deepEqual(hardware.system, { totalBytes: 64 * GB, freeBytes: 40 * GB });
  assert.equal(hardware.problem, undefined);
});

test('a PC without a readable NVIDIA card says why graphics memory could not be measured', async () => {
  const cases = [
    [Object.assign(Error('spawn nvidia-smi ENOENT'), { code: 'ENOENT' }), 'nvidia-smi was not found'],
    [Object.assign(Error('timed out'), { code: 'ETIMEDOUT' }), 'nvidia-smi did not answer in time'],
    [Object.assign(Error('exit 9'), { code: 'EXIT' }), 'nvidia-smi gave no reading'],
    ['No devices were found\n', 'nvidia-smi gave no reading'],
  ];
  for (const [output, problem] of cases) {
    const hardware = await measureHardware({ run: fakeRun(output).run, command: 'nvidia-smi', ...system });
    assert.equal(hardware.graphics, null);
    assert.equal(hardware.problem, problem);
    assert.equal(hardware.system.freeBytes, 40 * GB);
  }
});

test('on Windows the driver copy of nvidia-smi is used by its full path when it is there', () => {
  const env = { SystemRoot: 'C:\\Windows', ProgramFiles: 'C:\\Program Files' };
  assert.equal(nvidiaSmiCommand({ platform: 'win32', env, exists: path => path === 'C:\\Windows\\System32\\nvidia-smi.exe' }), 'C:\\Windows\\System32\\nvidia-smi.exe');
  assert.equal(nvidiaSmiCommand({ platform: 'win32', env, exists: path => path.includes('NVSMI') }), 'C:\\Program Files\\NVIDIA Corporation\\NVSMI\\nvidia-smi.exe');
  assert.equal(nvidiaSmiCommand({ platform: 'win32', env, exists: () => false }), 'nvidia-smi.exe');
  assert.equal(nvidiaSmiCommand({ platform: 'linux', env, exists: () => true }), 'nvidia-smi');
});

test('the command runner returns output, reports a missing program and stops waiting without stopping the program', async () => {
  assert.equal(await runCommand(process.execPath, ['-e', 'process.stdout.write("reading")']), 'reading');
  await assert.rejects(runCommand('tts-buddy-no-such-program', []), error => error.code === 'ENOENT');
  await assert.rejects(runCommand(process.execPath, ['-e', 'process.exit(3)']), error => error.code === 'EXIT');
  const started = Date.now();
  await assert.rejects(runCommand(process.execPath, ['-e', 'setTimeout(() => {}, 1500)'], { timeoutMs: 100 }), error => error.code === 'ETIMEDOUT');
  assert.ok(Date.now() - started < 1400, 'Buddy stopped waiting at the timeout');
});

test('messages round to whole GB and never claim memory that is not there', () => {
  assert.equal(gbText(24564 * MiB), '24 GB');
  assert.equal(gbText(908 * MiB), '1 GB');
  assert.equal(gbText(0.3 * GB), 'less than 1 GB');
  assert.equal(gbText(16.7 * GB, { floor: true }), '16 GB');
  assert.equal(gbText(0.7 * GB, { floor: true }), 'less than 1 GB');
});

test('a model needs its size on disk plus an allowance for its context', () => {
  assert.equal(modelNeed(2.5 * GB), 3.5 * GB);
  assert.equal(defaultResources.graphicsReserveBytes, 3 * GB);
});

test('a model is only loaded when free graphics memory covers its need and the reserve', () => {
  const plenty = planBudget(measured(20), defaultResources);
  assert.equal(plenty.measured, true);
  assert.equal(plenty.roomForGame, true);
  assert.equal(plenty.fits(2.5 * GB), true);
  assert.equal(plenty.fits(16 * GB), true, '16 + 1 for context + 3 reserve = 20');
  assert.equal(plenty.fits(16.5 * GB), false);

  const tight = planBudget(measured(5), defaultResources);
  assert.equal(tight.roomForGame, true);
  assert.equal(tight.fits(2.5 * GB), false, '2.5 + 1 + 3 is more than 5');
  assert.equal(tight.fits(0.9 * GB), true);

  const busy = planBudget(measured(908 / 1024), defaultResources);
  assert.equal(busy.roomForGame, false);
  assert.equal(busy.fits(0.1 * GB), false);

  const lowSystem = planBudget(measured(20, { systemFreeGb: 3 }), defaultResources);
  assert.equal(lowSystem.systemShort, true);
  assert.equal(lowSystem.fits(1 * GB), false, 'Buddy keeps 4 GB of system memory free');

  const larger = planBudget(measured(8), { graphicsReserveBytes: 6 * GB });
  assert.equal(larger.fits(1.5 * GB), false, 'a game can ask for a bigger reserve');

  const unmeasured = planBudget({ graphics: null, problem: 'nvidia-smi was not found', system: { totalBytes: 64 * GB, freeBytes: 40 * GB } });
  assert.equal(unmeasured.measured, false);
  assert.equal(unmeasured.roomForGame, true);
  assert.equal(unmeasured.fits(5 * GB), true, 'the cautious size rule applies elsewhere');
  assert.equal(planBudget(null).measured, false);
});

test('the start-up line names the card, what is free, what is loaded and what Buddy decided', () => {
  const loaded = [{ provider: 'LM Studio', name: 'qwen3.5-27b', size: 13e9 }];
  const busy = { graphics: parseNvidiaSmi(busyCard), system: { totalBytes: 64 * GB, freeBytes: 40 * GB } };
  assert.equal(hardwareLine(busy, defaultResources, loaded),
    '24 GB graphics card, 1 GB free. LM Studio has qwen3.5-27b loaded. Buddy needs 3 GB free for Tabletop Simulator and Windows, so it won\'t use a local model.');
  assert.equal(hardwareLine(measured(20), defaultResources, []),
    '24 GB graphics card, 20 GB free. Buddy keeps 3 GB free for Tabletop Simulator and Windows, so it can load a model of up to 16 GB.');
  assert.equal(hardwareLine(measured(14), defaultResources, [...loaded, { provider: 'Ollama', name: 'llama3.2:3b', size: 2e9 }]),
    '24 GB graphics card, 14 GB free. LM Studio has qwen3.5-27b loaded and Ollama has llama3.2:3b loaded. ' +
    'Buddy keeps 3 GB free for Tabletop Simulator and Windows, so it can use a model that is already loaded or load another of up to 10 GB.');
  assert.equal(hardwareLine(measured(4), defaultResources, []),
    '24 GB graphics card, 4 GB free. Buddy keeps 3 GB free for Tabletop Simulator and Windows, so it will only use a model that is already loaded.');
  assert.equal(hardwareLine(measured(20, { systemFreeGb: 3 }), defaultResources, []),
    '24 GB graphics card, 20 GB free. Buddy keeps 3 GB free for Tabletop Simulator and Windows, so it will only use a model that is already loaded. ' +
    'This PC has 3 GB of memory free and Buddy keeps 4 GB free for Windows, so it won\'t load a model.');
  assert.equal(hardwareLine({ graphics: null, problem: 'nvidia-smi was not found', system: { totalBytes: 64 * GB, freeBytes: 40 * GB } }, defaultResources, []),
    'Buddy could not read the graphics card\'s memory (nvidia-smi was not found), so it will play safe: it won\'t use a model over 6 GB or load one beside another model.');
  for (const line of [hardwareLine(measured(20), defaultResources, loaded), hardwareLine({ graphics: null, problem: 'nvidia-smi was not found' }, defaultResources, [])]) {
    assert.doesNotMatch(line, /\u2014/);
  }
});

// The back-off watcher (decision 6): two slow table calls in a row, or free graphics memory under 0.5 GB.
test('two table calls in a row over 3 seconds give one reason to pause', () => {
  const strain = new Strain();
  assert.equal(strain.call(3500), null);
  assert.match(strain.call(4000), /^Buddy paused because the table took more than 3 seconds to answer twice in a row/);
  assert.equal(strain.call(4000), null, 'the count starts again after a reason');
  assert.equal(strain.call(200), null);
  assert.equal(strain.call(3100), null, 'a quick call in between breaks the run');
  strain.reset();
  assert.equal(strain.call(3100), null);
  assert.match(strain.call(3100), /more than 3 seconds/);
  assert.equal(strain.call(3000), null, 'exactly 3 seconds is not over the limit');
});

test('free graphics memory under 0.5 GB gives a reason to pause, read at most every few seconds', async () => {
  let now = 0;
  let free = 8 * GB;
  let reads = 0;
  const strain = new Strain({ now: () => now, readGraphics: async () => { reads++; return { ...card(0), freeBytes: free }; } });
  assert.equal(await strain.memory(), null);
  free = 0.4 * GB;
  now = 1000;
  assert.equal(await strain.memory(), null, 'the last reading is reused within five seconds');
  assert.equal(reads, 1);
  now = 6000;
  assert.match(await strain.memory(), /^Buddy paused because the graphics card has less than 1 GB free/);
  free = 6 * GB;
  strain.reset();
  assert.equal(await strain.memory(), null, 'resume takes a fresh reading');
  assert.equal(reads, 3);

  assert.equal(await new Strain().memory(), null, 'no reading, no memory check');
  assert.equal(await new Strain({ readGraphics: async () => null }).memory(), null);
  assert.equal(await new Strain({ readGraphics: async () => { throw Error('no reading'); } }).memory(), null);
});

// Decision 8: while a model answers its start-up sample turn, Buddy times the table's answers.
test('the table watch reports two slow answers in a row while a model is thinking', async () => {
  let now = 0;
  const costs = [4000, 4000];
  const watch = startTableWatch({ ping: async () => { now += costs.shift() ?? 10; }, now: () => now, intervalMs: 0 });
  await new Promise(resolve => setTimeout(resolve, 20));
  const verdict = await watch.stop();
  assert.equal(verdict.slow, true);
  assert.equal(verdict.answers, 2, 'the watch stops asking once it has its answer');
});

test('the table watch stays quiet for a quick table and counts a failed answer by its time', async () => {
  let now = 0;
  let pings = 0;
  const quick = startTableWatch({ ping: async () => { pings++; now += 50; }, now: () => now, intervalMs: 0, cpus: () => cpuTimes(0, 0) });
  await new Promise(resolve => setTimeout(resolve, 20));
  assert.deepEqual(await quick.stop(), { slow: false, answers: pings, busy: false });
  assert.ok(pings > 2);

  const timedOut = startTableWatch({ ping: async () => { now += 5000; throw Error('Table response timed out'); }, now: () => now, intervalMs: 0 });
  await new Promise(resolve => setTimeout(resolve, 20));
  assert.equal((await timedOut.stop()).slow, true);
});

// Processor load: a short sample at start-up and in the table watch. A busy processor rules out a large local model.
const cpuTimes = (busy, idle) => [{ times: { user: busy * 0.8, nice: 0, sys: busy * 0.2, idle, irq: 0 } }];
function fakeCpus(...readings) {
  let at = 0;
  return () => readings[Math.min(at++, readings.length - 1)];
}

test('Buddy samples processor load at start-up beside the graphics reading', async () => {
  const waits = [];
  const hardware = await measureHardware({
    run: fakeRun(busyCard).run, command: 'nvidia-smi', ...system,
    cpus: fakeCpus(cpuTimes(0, 0), cpuTimes(75, 25)), wait: async ms => { waits.push(ms); },
  });
  assert.deepEqual(hardware.processor, { busy: 0.75 });
  assert.deepEqual(waits, [1000], 'a one-second sample');
  const quick = await measureHardware({ run: fakeRun(busyCard).run, command: 'nvidia-smi', ...system, processorMs: 0, cpus: assert.fail });
  assert.equal(quick.processor, null, 'a graphics-only reading takes no processor sample');
  const flat = await measureHardware({ run: fakeRun(busyCard).run, command: 'nvidia-smi', ...system, cpus: fakeCpus(cpuTimes(5, 5)), wait: async () => {} });
  assert.equal(flat.processor, null, 'no time passed, so no reading');
});

test('a busy processor rules out a large model but not a small one', () => {
  const busy = { ...measured(20), processor: { busy: 0.9 } };
  const plan = planBudget(busy);
  assert.equal(plan.processorBusy, true);
  assert.equal(plan.fits(2.5e9), true);
  assert.equal(plan.fits(9e9), false, 'over 6 GB is large');
  assert.equal(plan.heavy(9e9), true);
  assert.equal(planBudget({ ...measured(20), processor: { busy: 0.84 } }).fits(9e9), true, 'under 85% is not busy');
  assert.equal(planBudget({ graphics: null, problem: 'x', system: measured(20).system, processor: { busy: 0.9 } }).fits(5 * GB), true);
  assert.equal(processorLine({ busy: 0.934 }),
    'The processor is at 93% over the last second, so Buddy won\'t use a local model over 6 GB, which would slow the game down.');
  assert.equal(hardwareLine(measured(20), defaultResources, []),
    '24 GB graphics card, 20 GB free. Buddy keeps 3 GB free for Tabletop Simulator and Windows, so it can load a model of up to 16 GB.', 'no processor reading, no change');
});

test('the table watch reports a processor that stays busy while a model is thinking', async () => {
  let now = 0;
  const high = startTableWatch({
    ping: async () => { now += 1000; }, now: () => now, intervalMs: 0,
    cpus: fakeCpus(cpuTimes(0, 0), cpuTimes(90, 10), cpuTimes(180, 20), cpuTimes(270, 30)),
  });
  await new Promise(resolve => setTimeout(resolve, 20));
  const verdict = await high.stop();
  assert.equal(verdict.slow, false);
  assert.equal(verdict.busy, true);

  now = 0;
  const once = startTableWatch({
    ping: async () => { now += 1000; }, now: () => now, intervalMs: 0,
    cpus: fakeCpus(cpuTimes(0, 0), cpuTimes(90, 10), cpuTimes(100, 100), cpuTimes(190, 110), cpuTimes(200, 200)),
  });
  await new Promise(resolve => setTimeout(resolve, 20));
  assert.equal((await once.stop()).busy, false, 'one busy reading at a time is not sustained');
});
