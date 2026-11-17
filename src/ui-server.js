// The settings page (docs/settings-page.md): a small local web page for Buddy's settings, games, training jobs and
// status. It follows the brain port's rules (src/brain.js): it listens on 127.0.0.1 only, every API request needs a
// random token made at start-up, the Host must name this port on the loopback address, and a browser's Origin, when
// sent, must be this page. Changes are JSON only, so a plain web form elsewhere cannot make one. Node built-ins
// only; the page's script and style are files in src/ui/, served from here, with nothing from a CDN. No secret is
// shown or stored: API keys stay in the environment, and log lines are redacted (src/buddy-status.js).
import { randomBytes, timingSafeEqual } from 'node:crypto';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { createServer } from 'node:http';
import { join } from 'node:path';
import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { readStatus, statusPath } from './buddy-status.js';
import { checkFlammeRougeSettings, defaultFlammeRougeSettings } from './flamme-rouge.js';
import { GameMemory, gameFolder, memoryHome as memoryHomePath } from './game-memory.js';
import { packFor } from './game-packs.js';
import { checkHorrifiedSettings, defaultHorrifiedSettings, settingNames as horrifiedNames } from './horrified.js';
import { forgetCampaign, isPlayGroup, listCampaigns, loadCampaign } from './ia-campaign.js';
import { flammeRougeSettingsFrom, horrifiedSettingsFrom, saveEditedSettings } from './learnings.js';
import { listLocalModels } from './local-models.js';
import { defaultResources, hardwareLine, measureHardware } from './resources.js';
import { checkGameDefaults, gameOptions, gameTitles, horrifiedMonsters, seatColours } from './saved-defaults.js';
import { checkPlayer, defaultPlayer, modelProviders, playerFallbacks, playerPrimaries, readSettings, settingsPath, writeSettings } from './settings.js';
import { JobRunner, jobCatalogue, maxWorkers } from './ui-jobs.js';
import { tableInteractionView, tableInteractionsOf } from './mod-study/memory.js';

export const defaultUiPort = 39996;
const maxBodyBytes = 64 * 1024;
const files = {
  '/ui.js': { file: new URL('./ui/ui.js', import.meta.url), type: 'text/javascript; charset=utf-8' },
  '/ui.css': { file: new URL('./ui/ui.css', import.meta.url), type: 'text/css; charset=utf-8' },
};
const pageFile = new URL('./ui/index.html', import.meta.url);

const pageHeaders = {
  'content-type': 'text/html; charset=utf-8',
  'content-security-policy': "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self'; form-action 'none'; frame-ancestors 'none'; base-uri 'none'",
  'x-frame-options': 'DENY',
  'cache-control': 'no-store',
  'referrer-policy': 'no-referrer',
  'x-content-type-options': 'nosniff',
};

const fail = (status, message) => Object.assign(Error(message), { status });

// Tuned settings the page can edit: each field with its bounds. Flamme Rouge's bounds are the range its tuner
// searches; Horrified's are the range its settings check allows.
const flammeRougeFields = [
  { name: 'runIn.R', label: 'Rouleur run-in (squares from the line)', type: 'whole', min: 0, max: 80 },
  { name: 'runIn.S', label: 'Sprinteur run-in (squares from the line)', type: 'whole', min: 0, max: 80 },
  { name: 'holdFrom.R', label: 'Rouleur holds back cards from', type: 'whole', min: 3, max: 8 },
  { name: 'holdFrom.S', label: 'Sprinteur holds back cards from', type: 'whole', min: 3, max: 10 },
  { name: 'placeFirst', label: 'Placed first', type: 'choice', choices: [['R', 'Rouleur'], ['S', 'Sprinteur']] },
  { name: 'drawFirst', label: 'Drawn for first', type: 'choice', choices: [['R', 'Rouleur'], ['S', 'Sprinteur']] },
];
const horrifiedWhole = new Set(['dawnFromTerror', 'blockFromTerror', 'reserveItems']);
const horrifiedFields = Object.entries(defaultHorrifiedSettings).map(([name, value]) => (typeof value === 'boolean'
  ? { name, label: horrifiedNames[name] ?? name, type: 'boolean' }
  : name === 'distanceDecay'
    ? { name, label: horrifiedNames[name] ?? name, type: 'number', min: 0.05, max: 1 }
    : { name, label: horrifiedNames[name] ?? name, type: horrifiedWhole.has(name) ? 'whole' : 'number', min: 0, max: 1000 }));

const tunedGames = {
  'flamme-rouge': { load: flammeRougeSettingsFrom, defaults: defaultFlammeRougeSettings, fields: flammeRougeFields },
  horrified: { load: horrifiedSettingsFrom, defaults: defaultHorrifiedSettings, fields: horrifiedFields },
};

const getPath = (object, path) => path.split('.').reduce((value, key) => value?.[key], object);

function checkTuned(game, given) {
  if (!given || typeof given !== 'object' || Array.isArray(given)) throw fail(400, 'Send the settings as an object.');
  const { fields } = tunedGames[game];
  for (const field of fields) {
    const value = getPath(given, field.name);
    if (value === undefined) continue;
    if (field.type === 'whole' || field.type === 'number') {
      if (typeof value !== 'number' || !Number.isFinite(value) || (field.type === 'whole' && !Number.isInteger(value)) || value < field.min || value > field.max) {
        throw fail(400, `${field.label} must be ${field.type === 'whole' ? 'a whole number' : 'a number'} from ${field.min} to ${field.max}.`);
      }
    }
  }
  if (game === 'flamme-rouge') {
    const settings = checkFlammeRougeSettings(given);
    if (!settings) throw fail(400, 'Those are not Flamme Rouge settings Buddy can use.');
    return settings;
  }
  const known = new Set(Object.keys(defaultHorrifiedSettings));
  if (Object.keys(given).some(name => !known.has(name))) throw fail(400, 'Those are not Horrified settings Buddy can use.');
  const settings = checkHorrifiedSettings({ ...defaultHorrifiedSettings, ...given });
  if (!settings) throw fail(400, 'Those are not Horrified settings Buddy can use.');
  return settings;
}

// Only what the Rebels may know of a campaign record (as IACampaign.rebelView keeps it in the Lua layer): never the
// Imperial agenda hand or deck, the side mission deck, the item decks or the random state.
function campaignSummary(group, record) {
  const imperial = record.imperial ?? {};
  return {
    group, campaign: record.campaign, stage: record.stage, part: record.part ?? null, step: record.step ?? null, current: record.current ?? null,
    story: record.story ?? null, forced: record.forced ?? [], credits: record.credits ?? 0, influence: record.influence ?? 0, allies: record.allies ?? [],
    heroes: (record.heroes ?? []).map(hero => ({ id: hero.id, xp: hero.xp, items: hero.items, classCards: hero.classCards, rewards: hero.rewards })),
    imperial: { class: imperial.class ?? null, xp: imperial.xp ?? 0, classCards: imperial.classCards ?? [], agendaInPlay: imperial.agendaInPlay ?? [], villains: imperial.villains ?? [], rewards: imperial.rewards ?? [] },
    activeSide: record.activeSide ?? null, played: record.played ?? [], winner: record.winner ?? null,
  };
}

export class SettingsPage {
  static async open({ port = defaultUiPort, ...options } = {}) {
    const page = new SettingsPage(options);
    await page.listen(port);
    return page;
  }

  constructor({
    home = memoryHomePath(), env = process.env, statusFile = statusPath(home), jobs = new JobRunner({ home }),
    measure = () => measureHardware(), listModels = keys => listLocalModels(keys),
  } = {}) {
    this.home = home;
    this.env = env;
    this.statusFile = statusFile;
    this.jobs = jobs;
    this.measure = measure;
    this.listModels = listModels;
    this.token = randomBytes(32).toString('base64url');
    this.server = createServer((request, response) => {
      this.handle(request, response).catch(failure => {
        if (response.headersSent) return response.destroy();
        this.send(response, failure?.status ?? 500, { ok: false, error: failure?.status ? failure.message : 'Buddy could not handle that request.' });
      });
    });
  }

  listen(port) {
    const attempt = value => new Promise((resolve, reject) => {
      const failed = error => { this.server.off('listening', done); reject(error); };
      const done = () => { this.server.off('error', failed); resolve(); };
      this.server.once('error', failed);
      this.server.once('listening', done);
      this.server.listen(value, '127.0.0.1');
    });
    return attempt(port).catch(error => {
      if (error.code !== 'EADDRINUSE' || port === 0) throw error;
      return attempt(0);
    });
  }

  get port() { return this.server.address().port; }
  get url() { return `http://127.0.0.1:${this.port}`; }
  get pageUrl() { return `${this.url}/?token=${this.token}`; }

  close() {
    this.jobs.close();
    return new Promise(resolve => {
      this.server.close(() => resolve());
      this.server.closeAllConnections?.();
    });
  }

  send(response, status, body) {
    response.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
    response.end(JSON.stringify(body));
  }

  tokenMatches(given) {
    const expected = Buffer.from(this.token);
    const actual = Buffer.from(String(given ?? ''));
    return actual.length === expected.length && timingSafeEqual(actual, expected);
  }

  async readJson(request) {
    if (!/^application\/json\b/i.test(request.headers['content-type'] ?? '')) throw fail(415, 'Send changes as JSON.');
    let size = 0;
    const chunks = [];
    for await (const chunk of request) {
      size += chunk.length;
      if (size > maxBodyBytes) throw fail(413, 'That request is too large.');
      chunks.push(chunk);
    }
    const text = Buffer.concat(chunks).toString('utf8');
    try {
      return text ? JSON.parse(text) : {};
    } catch {
      throw fail(400, 'Buddy could not read that JSON.');
    }
  }

  async handle(request, response) {
    // As the brain port: only the loopback address may be named as the host, which stops a web page reaching the
    // page by a site name that points here, and a browser's Origin must be this page.
    const hosts = [`127.0.0.1:${this.port}`, `localhost:${this.port}`];
    if (!hosts.includes(request.headers.host ?? '')) return this.send(response, 421, { ok: false, error: 'Wrong host.' });
    const origin = request.headers.origin;
    if (origin !== undefined && !hosts.map(host => 'http://' + host).includes(origin)) return this.send(response, 403, { ok: false, error: 'Wrong origin.' });
    const url = new URL(request.url, this.url);

    if (request.method === 'GET' && files[url.pathname]) {
      const { file, type } = files[url.pathname];
      response.writeHead(200, { 'content-type': type, 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
      return response.end(readFileSync(file));
    }
    if (request.method === 'GET' && url.pathname === '/') {
      if (!this.tokenMatches(url.searchParams.get('token'))) {
        response.writeHead(403, pageHeaders);
        return response.end('<!doctype html><html lang="en-GB"><meta charset="utf-8"><title>TTS Buddy</title><p>Wrong or missing token. Open the address Buddy printed.</p></html>\n');
      }
      response.writeHead(200, pageHeaders);
      return response.end(readFileSync(pageFile));
    }
    if (!url.pathname.startsWith('/api/')) return this.send(response, 404, { ok: false, error: 'Not found.' });
    const bearer = /^Bearer (.+)$/.exec(request.headers.authorization ?? '')?.[1];
    if (!this.tokenMatches(bearer)) return this.send(response, 403, { ok: false, error: 'Wrong or missing token.' });

    const parts = url.pathname.split('/').slice(2).map(decodeURIComponent);
    const route = `${request.method} /${parts.join('/')}`;
    const body = request.method === 'POST' ? await this.readJson(request) : undefined;
    const answer = await this.route(request.method, parts, body);
    if (answer === undefined) return this.send(response, 404, { ok: false, error: `Not found: ${route.slice(0, 80)}` });
    return this.send(response, 200, { ok: true, ...answer });
  }

  async route(method, [area, id, action, more], body) {
    if (area === 'settings' && !id) {
      if (method === 'GET') return this.settingsView();
      if (method === 'POST') return this.saveSettings(body);
    }
    if (area === 'models' && !id && method === 'GET') return this.modelsView();
    if (area === 'status' && !id && method === 'GET') return readStatus(this.statusFile);
    if (area === 'tables' && !id && method === 'GET') return { tables: this.tablesView() };
    if (area === 'games') {
      if (!id && method === 'GET') return { games: this.gamesView() };
      if (!gameTitles[id]) return undefined;
      if (method !== 'POST') return undefined;
      if (action === 'defaults' && !more) return this.saveDefaults(id, body);
      if (action === 'tuned' && !more && tunedGames[id]) return this.saveTuned(id, body);
      if (action === 'tuned' && more === 'reset' && tunedGames[id]) return this.resetTuned(id);
      if (action === 'reset-learnings' && !more) return this.resetLearnings(id, body);
      if (action === 'forget' && !more) return this.forgetGame(id, body);
      return undefined;
    }
    if (area === 'campaigns' && id) {
      if (!isPlayGroup(id)) return undefined;
      if (method === 'GET' && !action) {
        const record = loadCampaign({ home: this.home, group: id });
        return record ? { campaign: campaignSummary(id, record) } : undefined;
      }
      if (method === 'POST' && action === 'forget') {
        if (body?.confirm !== id) throw fail(400, `To forget this campaign, type the play group's name, ${id}, to confirm.`);
        if (!forgetCampaign({ home: this.home, group: id })) return undefined;
        return { message: `Buddy forgot the Imperial Assault campaign for ${id}.` };
      }
      return undefined;
    }
    if (area === 'jobs') {
      if (!id && method === 'GET') return { current: this.jobs.view(), catalogue: jobCatalogue(), maxWorkers };
      // A refused option or result is the page's to show, not a server failure.
      const plainly = async work => {
        try {
          return await work();
        } catch (problem) {
          throw problem.status ? problem : fail(400, problem.message);
        }
      };
      if (!id && method === 'POST') return { current: await plainly(() => this.jobs.start({ game: body?.game, kind: body?.kind, options: body?.options ?? {} })) };
      if (id === 'cancel' && method === 'POST') return { current: this.jobs.cancel() };
      if (id === 'save' && method === 'POST') return { message: await plainly(() => this.jobs.save()), current: this.jobs.view() };
    }
    return undefined;
  }

  // Settings --------------------------------------------------------------------------------------------------------

  settingsView() {
    const saved = readSettings(this.home);
    let player = defaultPlayer;
    try { player = checkPlayer(saved.player); } catch {}
    return {
      settings: { mayUnloadModels: saved.mayUnloadModels === true, assistantWhenShort: saved.assistantWhenShort !== false, player },
      file: settingsPath(this.home),
      choices: { primaries: playerPrimaries, fallbacks: playerFallbacks, providers: modelProviders },
      // What in the environment wins over the saved settings at start-up. Names only, never a key.
      environment: {
        pinnedModel: this.env.TTS_BUDDY_MODEL ? String(this.env.TTS_BUDDY_MODEL).slice(0, 200) : null,
        mayUnload: this.env.TTS_BUDDY_MAY_UNLOAD === '1',
      },
    };
  }

  saveSettings(body) {
    if (!body || typeof body !== 'object' || Array.isArray(body)) throw fail(400, 'Send the settings as an object.');
    const changes = {};
    for (const [name, value] of Object.entries(body)) {
      if (name === 'mayUnloadModels' || name === 'assistantWhenShort') {
        if (typeof value !== 'boolean') throw fail(400, `${name} is on or off.`);
        changes[name] = value;
      } else if (name === 'player') {
        try {
          changes.player = checkPlayer(value);
        } catch (problem) {
          throw fail(400, problem.message);
        }
      } else {
        throw fail(400, `Buddy has no setting called ${String(name).slice(0, 40)}.`);
      }
    }
    writeSettings(this.home, changes);
    return this.settingsView();
  }

  async modelsView() {
    const keys = { lmStudioKey: this.env.TTS_BUDDY_LM_STUDIO_API_KEY, unslothKey: this.env.TTS_BUDDY_UNSLOTH_API_KEY };
    const [hardware, listing] = await Promise.all([
      Promise.resolve().then(() => this.measure()).catch(() => ({ graphics: null, problem: 'nvidia-smi gave no reading' })),
      Promise.resolve().then(() => this.listModels(keys)).catch(() => ({ models: [], problems: ['Buddy could not ask the local model servers.'] })),
    ]);
    const models = listing?.models ?? [];
    return {
      hardware, models, problems: listing?.problems ?? [],
      line: hardwareLine(hardware, defaultResources, models.filter(model => model.loaded)),
      reserveBytes: defaultResources.graphicsReserveBytes,
    };
  }

  // Games -----------------------------------------------------------------------------------------------------------

  // A game's memory, opened only if its folder already exists, so looking never creates one.
  memory(game, { create = false } = {}) {
    if (!create && !existsSync(gameFolder(this.home, game))) return null;
    return GameMemory.open({ home: this.home, pack: packFor(game, gameTitles[game]) });
  }

  gamesView() {
    const saved = readSettings(this.home);
    return Object.entries(gameTitles).map(([id, title]) => {
      const memory = this.memory(id);
      const tuned = tunedGames[id];
      let tunedView = null;
      if (tuned) {
        const loaded = tuned.load(memory);
        tunedView = { source: loaded.source, line: loaded.line, settings: loaded.settings, defaults: tuned.defaults, fields: tuned.fields };
      }
      return {
        id, title, options: gameOptions[id], defaults: saved.games?.[id] ?? {},
        memory: memory
          ? { exists: true, folder: memory.folder, learned: memory.learnedParts().map(part => part.title), history: memory.historyCount() }
          : { exists: false, folder: gameFolder(this.home, id), learned: [], history: 0 },
        tuned: tunedView,
        // What Buddy knows about this game's tables (docs/mod-study.md): a summary of each scan and study, read-only.
        tables: tableInteractionsOf(memory).map(tableInteractionView),
        ...(id === 'imperial-assault' && { campaigns: listCampaigns({ home: this.home }) }),
        ...(id === 'horrified' && { monsters: horrifiedMonsters }),
        ...(gameOptions[id].includes('seats') && { colours: seatColours }),
      };
    });
  }

  // Every table Buddy has scanned, in every game's memory, including mods with no game of their own yet.
  tablesView() {
    let folders = [];
    try {
      folders = readdirSync(join(this.home, 'games'), { withFileTypes: true }).filter(entry => entry.isDirectory()).map(entry => entry.name).sort();
    } catch {
      return [];
    }
    const tables = [];
    for (const game of folders) {
      let memory = null;
      try {
        memory = GameMemory.open({ home: this.home, pack: packFor(game, gameTitles[game] ?? game) });
      } catch {
        continue;
      }
      tables.push(...tableInteractionsOf(memory).map(tableInteractionView));
    }
    return tables;
  }

  saveDefaults(game, body) {
    let checked;
    try {
      checked = checkGameDefaults(game, body);
    } catch (problem) {
      throw fail(400, problem.message);
    }
    const games = { ...(readSettings(this.home).games ?? {}), [game]: checked };
    writeSettings(this.home, { games });
    return { defaults: checked };
  }

  saveTuned(game, body) {
    const settings = checkTuned(game, body?.settings);
    const memory = this.memory(game, { create: true });
    if (!memory) throw fail(500, 'Buddy could not open the game memory.');
    const previous = tunedGames[game].load(memory).settings;
    saveEditedSettings(memory, game, settings, { previous });
    return { message: `Buddy saved the ${gameTitles[game]} settings. It uses them from the next game.` };
  }

  resetTuned(game) {
    const memory = this.memory(game);
    const removed = memory ? memory.forgetPart('settings') : false;
    return { message: removed ? `Buddy will use its built-in ${gameTitles[game]} settings from the next game.` : `Buddy already uses its built-in ${gameTitles[game]} settings.` };
  }

  resetLearnings(game, body) {
    if (body?.confirm !== game) throw fail(400, `To reset what Buddy learned, type ${game} to confirm.`);
    const memory = this.memory(game);
    const removed = memory ? memory.reset().map(part => part.title) : [];
    return { removed, message: removed.length ? `Buddy removed what it learned about ${gameTitles[game]}. Its history stays.` : `Buddy had not learned anything about ${gameTitles[game]}.` };
  }

  forgetGame(game, body) {
    if (body?.confirm !== game) throw fail(400, `To forget this game, type ${game} to confirm.`);
    const forgot = GameMemory.forget({ home: this.home, game });
    return { message: forgot ? `Buddy forgot ${gameTitles[game]}. Its built-in game pack is still there.` : `Buddy had no memory of ${gameTitles[game]} on this PC.` };
  }
}

// start-buddy.cmd --ui and buddy-ui.cmd: opens the page, prints its address once, and keeps it open until the
// window is closed or stop is typed. --open also opens it in the default browser.
export async function runSettingsPage({
  argv = process.argv.slice(2), env = process.env, stdin = process.stdin, log = console.log, error = console.error, port = defaultUiPort, open = openBrowser,
} = {}) {
  const home = memoryHomePath({ env });
  let page;
  try {
    page = await SettingsPage.open({ port, home, env });
  } catch {
    error('Buddy could not open its settings page on 127.0.0.1.');
    return 1;
  }
  log("Buddy's settings page is open. Only this PC can reach it, and its address works until this window closes:");
  log(page.pageUrl);
  log('Type stop, or close this window, to close the page.');
  if (argv.includes('--open')) open(page.pageUrl);
  await new Promise(resolve => {
    const reader = createInterface({ input: stdin });
    reader.on('line', line => { if (/^(stop|quit)$/i.test(line.trim())) reader.close(); });
    reader.once('close', resolve);
    process.once('SIGINT', () => reader.close());
  });
  await page.close();
  return 0;
}

function openBrowser(url) {
  if (process.platform !== 'win32') return;
  try {
    spawn('explorer.exe', [url], { detached: true, stdio: 'ignore', windowsHide: true }).unref();
  } catch {}
}
