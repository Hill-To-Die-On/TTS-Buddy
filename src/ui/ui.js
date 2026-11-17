// The settings page's script (docs/settings-page.md). It talks only to this page's own API, sending the token from
// the address as a bearer header. Everything shown is built with textContent, never as HTML.
const token = new URLSearchParams(location.search).get('token') ?? '';

async function api(path, body) {
  const options = { method: body === undefined ? 'GET' : 'POST', headers: { authorization: `Bearer ${token}` } };
  if (body !== undefined) {
    options.headers['content-type'] = 'application/json';
    options.body = JSON.stringify(body);
  }
  const response = await fetch(`/api/${path}`, options);
  const json = await response.json().catch(() => ({ ok: false, error: 'Buddy did not answer. Is its settings window still open?' }));
  if (!response.ok || !json.ok) throw Error(json.error ?? `Buddy answered ${response.status}.`);
  return json;
}

// el('p', { class: 'muted' }, 'text', child) with attributes, properties (on*) and children.
function el(tag, attributes = {}, ...children) {
  const node = document.createElement(tag);
  for (const [name, value] of Object.entries(attributes)) {
    if (value === undefined || value === null || value === false) continue;
    if (name.startsWith('on')) node.addEventListener(name.slice(2), value);
    else if (name === 'value' || name === 'checked' || name === 'disabled' || name === 'selected') node[name] = value;
    else node.setAttribute(name, value === true ? '' : String(value));
  }
  for (const child of children.flat()) if (child !== null && child !== undefined && child !== false) node.append(child instanceof Node ? child : String(child));
  return node;
}
const $ = id => document.getElementById(id);
// Replaces a node's children, leaving out empty ones (replaceChildren would show null as text).
const fill = (node, ...children) => node.replaceChildren(...children.flat().filter(child => child !== null && child !== undefined && child !== false));
const gb = bytes => (bytes ? `${(bytes / 2 ** 30).toFixed(1)} GB` : 'size not known');

function notice(text, { error = false } = {}) {
  const box = $('notice');
  box.textContent = text;
  box.className = error ? 'notice error' : 'notice';
  box.hidden = !text;
  if (text && !error) setTimeout(() => { if (box.textContent === text) box.hidden = true; }, 6000);
}
const tryIt = work => async event => {
  event?.preventDefault?.();
  try {
    const message = await work(event);
    if (typeof message === 'string') notice(message);
  } catch (problem) {
    notice(problem.message, { error: true });
  }
};

// A typed confirmation: the person types the name shown before anything is removed.
function confirmTyped(text, word) {
  return new Promise(resolve => {
    const dialog = $('confirm');
    const input = $('confirm-input');
    const ok = $('confirm-ok');
    $('confirm-text').textContent = text;
    $('confirm-word').textContent = word;
    input.value = '';
    ok.disabled = true;
    input.oninput = () => { ok.disabled = input.value.trim() !== word; };
    dialog.onclose = () => resolve(dialog.returnValue === 'ok' && input.value.trim() === word);
    dialog.returnValue = '';
    dialog.showModal();
    input.focus();
  });
}

// Tabs -------------------------------------------------------------------------------------------------------------

let currentTab = 'models';
function showTab(name) {
  currentTab = name;
  for (const button of document.querySelectorAll('nav button')) {
    if (button.dataset.tab === name) button.setAttribute('aria-current', 'page');
    else button.removeAttribute('aria-current');
  }
  for (const panel of document.querySelectorAll('[data-panel]')) panel.hidden = panel.dataset.panel !== name;
  ({ models: loadModels, games: loadGames, training: loadJobs, status: loadStatus })[name]?.();
}

// Models -----------------------------------------------------------------------------------------------------------

let models = [];
let settings = null;

function meter(share) {
  const bar = el('div', { class: 'meter' }, el('span'));
  bar.firstChild.style.width = `${Math.round(Math.min(1, Math.max(0, share)) * 100)}%`;
  return bar;
}

async function loadModels() {
  const [view, saved] = await Promise.all([api('models'), api('settings')]).catch(problem => {
    notice(problem.message, { error: true });
    return [];
  });
  if (!view) return;
  models = view.models;
  settings = saved;
  const hw = view.hardware ?? {};
  const graphics = hw.graphics;
  const box = $('hardware');
  fill(box, 
    el('p', {}, view.line),
    graphics
      ? el('div', {},
        el('p', {}, `${graphics.name}: ${gb(graphics.freeBytes)} free of ${gb(graphics.totalBytes)}. Buddy keeps ${gb(view.reserveBytes)} free for Tabletop Simulator and Windows.`),
        meter((graphics.totalBytes - graphics.freeBytes) / graphics.totalBytes))
      : el('p', { class: 'muted' }, `No graphics reading: ${hw.problem ?? 'nvidia-smi gave no reading'}.`),
    hw.processor ? el('div', {}, el('p', {}, `Processor: ${Math.round(hw.processor.busy * 100)}% busy over the last second.`), meter(hw.processor.busy)) : null,
    hw.system ? el('p', {}, `Memory: ${gb(hw.system.freeBytes)} free of ${gb(hw.system.totalBytes)}.`) : null,
    el('div', { class: 'buttons' }, el('button', { type: 'button', onclick: tryIt(loadModels) }, 'Read again')),
  );
  const list = $('model-list');
  const loaded = models.filter(model => model.loaded);
  fill(list, 
    el('h3', {}, 'Loaded now'),
    loaded.length ? el('ul', {}, loaded.map(model => el('li', {}, `${model.provider}: ${model.name}${model.size ? ` (${gb(model.size)})` : ''}`))) : el('p', { class: 'muted' }, 'No local model is loaded.'),
    el('h3', {}, 'Installed'),
    models.length
      ? el('table', {}, el('tr', {}, el('th', {}, 'Provider'), el('th', {}, 'Model'), el('th', {}, 'Size'), el('th', {}, 'Loaded')),
        models.map(model => el('tr', {}, el('td', {}, model.provider), el('td', {}, model.name), el('td', {}, gb(model.size)), el('td', {}, model.loaded ? 'yes' : ''))))
      : el('p', { class: 'muted' }, 'Buddy found no local models.'),
    view.problems.length ? el('ul', { class: 'muted' }, view.problems.map(line => el('li', {}, line))) : null,
    el('p', { class: 'muted' }, 'Unsloth Studio lists only its loaded models here, so Buddy never asks it to scan its model folder.'),
  );
  renderPlayer();
}

const primaryNames = {
  auto: "Buddy's usual order: a local model that fits, then a connected desktop assistant, then the rules-based player",
  rules: 'The rules-based player',
  model: 'One local model',
  local: 'Any local model that fits',
  assistant: 'A desktop assistant (Claude or ChatGPT)',
};
const fallbackNames = { local: 'Any local model that fits', assistant: 'A desktop assistant', rules: 'The rules-based player' };

function renderPlayer() {
  const form = $('player');
  const current = settings.settings;
  const player = { ...current.player, fallbacks: [...current.player.fallbacks] };
  const env = settings.environment;
  // The fallback order: the chosen ones in order, then the rest, unticked.
  let order = [...player.fallbacks, ...settings.choices.fallbacks.filter(step => !player.fallbacks.includes(step))];
  let ticked = new Set(player.fallbacks);

  const modelSelect = el('select', { id: 'player-model', 'aria-label': 'Local model' },
    models.length ? null : el('option', { value: '' }, 'No local models found'),
    models.map(model => el('option', { value: JSON.stringify({ provider: model.provider, name: model.name }), selected: player.model?.provider === model.provider && player.model?.name === model.name },
      `${model.provider}: ${model.name}${model.loaded ? ' (loaded)' : ''}`)));
  if (player.model && !models.some(model => model.provider === player.model.provider && model.name === player.model.name)) {
    modelSelect.prepend(el('option', { value: JSON.stringify(player.model), selected: true }, `${player.model.provider}: ${player.model.name} (not found now)`));
  }

  const fallbackList = el('ol', { class: 'order' });
  const drawFallbacks = () => {
    const primary = form.elements.primary?.value ?? player.primary;
    const usable = order.filter(step => step !== primary);
    fill(fallbackList, ...usable.map((step, at) => el('li', {},
      el('label', { class: 'inline' }, el('input', { type: 'checkbox', checked: ticked.has(step), onchange: event => { if (event.target.checked) ticked.add(step); else ticked.delete(step); } }), fallbackNames[step]),
      el('button', { type: 'button', disabled: at === 0, 'aria-label': `Move ${fallbackNames[step]} up`, onclick: () => { const i = order.indexOf(step); const j = order.indexOf(usable[at - 1]); [order[i], order[j]] = [order[j], order[i]]; drawFallbacks(); } }, 'Up'),
      ' ',
      el('button', { type: 'button', disabled: at === usable.length - 1, 'aria-label': `Move ${fallbackNames[step]} down`, onclick: () => { const i = order.indexOf(step); const j = order.indexOf(usable[at + 1]); [order[i], order[j]] = [order[j], order[i]]; drawFallbacks(); } }, 'Down'))));
    const noFallbacks = primary === 'auto' || primary === 'rules';
    fallbackBox.hidden = noFallbacks;
    modelSelect.disabled = primary !== 'model';
  };
  const fallbackBox = el('fieldset', {}, el('legend', {}, 'Then, in this order'), fallbackList,
    el('p', { class: 'muted' }, 'Ticked ones are tried after the first choice, top first. Buddy always ends with the rules-based player, which always works.'));

  fill(form, 
    env.pinnedModel ? el('p', { class: 'error' }, `TTS_BUDDY_MODEL is set to ${env.pinnedModel}, which wins over the choice below at start-up.`) : null,
    el('fieldset', {}, el('legend', {}, 'First choice'),
      settings.choices.primaries.map(primary => el('label', {},
        el('input', { type: 'radio', name: 'primary', value: primary, checked: player.primary === primary, onchange: drawFallbacks }), ' ', primaryNames[primary],
        primary === 'model' ? [' ', modelSelect] : null))),
    fallbackBox,
    el('fieldset', {}, el('legend', {}, 'Graphics memory'),
      el('label', {}, el('input', { type: 'checkbox', name: 'assistantWhenShort', checked: current.assistantWhenShort }),
        ' When another app\'s model fills the graphics card, move to a desktop assistant (at start-up, and mid-game from a local model)'),
      el('label', {}, el('input', { type: 'checkbox', name: 'mayUnloadModels', checked: current.mayUnloadModels }),
        ' Buddy may unload another app\'s model to make room, and reloads it when it stops'),
      env.mayUnload ? el('p', { class: 'muted' }, 'TTS_BUDDY_MAY_UNLOAD=1 is set, so Buddy may unload models whatever this box says.') : null),
    el('p', { class: 'muted' }, `Saved in ${settings.file}. Flags given to start-buddy.cmd, such as --baseline, --assistant or --may-unload-models, still win at start-up.`),
    el('div', { class: 'buttons' }, el('button', { class: 'primary', type: 'submit' }, 'Save')),
  );
  drawFallbacks();
  form.onsubmit = tryIt(async () => {
    const primary = form.elements.primary.value;
    const chosen = { primary, fallbacks: primary === 'auto' || primary === 'rules' ? [] : order.filter(step => step !== primary && ticked.has(step)) };
    if (primary === 'model') {
      if (!modelSelect.value) throw Error('Choose a local model first.');
      chosen.model = JSON.parse(modelSelect.value);
    }
    settings = await api('settings', { player: chosen, assistantWhenShort: form.elements.assistantWhenShort.checked, mayUnloadModels: form.elements.mayUnloadModels.checked });
    renderPlayer();
    return 'Saved. Buddy uses these settings the next time it starts.';
  });
}

// Games ------------------------------------------------------------------------------------------------------------

const openGames = new Set();

async function loadGames() {
  let view;
  try {
    view = await api('games');
  } catch (problem) {
    return notice(problem.message, { error: true });
  }
  const panel = $('games');
  let others = [];
  try {
    const known = new Set(view.games.map(game => game.id));
    others = (await api('tables')).tables.filter(table => !known.has(table.game));
  } catch {}
  fill(panel, el('h2', {}, 'Games Buddy knows'),
    el('p', { class: 'muted' }, 'Defaults saved here are used when Buddy starts on that game. A flag given to start-buddy.cmd, such as --seats or --chat, still wins.'),
    view.games.map(gameCard),
    others.length ? el('details', {}, el('summary', {}, 'Other mods Buddy has studied'), tableBox(others)) : null);
}

function gameCard(game) {
  const details = el('details', { open: openGames.has(game.id), ontoggle: () => (details.open ? openGames.add(game.id) : openGames.delete(game.id)) },
    el('summary', {}, game.title),
    el('div', {}, defaultsForm(game), tunedForm(game), game.campaigns ? campaignList(game) : null, tableBox(game.tables ?? [], game.title), memoryBox(game)));
  return details;
}

const count = (n, one) => `${n} ${n === 1 ? one : one + 's'}`;

// What Buddy knows about this table (docs/mod-study.md): the mod scan and the model-written study, read-only.
function tableBox(tables, title) {
  const box = el('div', {}, el('h3', {}, 'What Buddy knows about this table'));
  if (!tables.length) {
    box.append(el('p', { class: 'muted' }, `Buddy has not studied the scripts of ${title ? `the ${title} mod` : 'this mod'} yet. Start it with start-buddy.cmd --study <Workshop ID>.`));
    return box;
  }
  for (const table of tables) {
    const scan = table.scan;
    // append would show an empty part as the word null, so the parts go through el, which leaves them out.
    box.append(el('div', {},
      el('p', {}, `${table.saveName ?? 'Workshop mod'} (Workshop ${table.workshopId}), ${table.trust}: scanned ${new Date(table.scannedAt).toLocaleDateString('en-GB')}, ` +
        `${scan.scripts} scripts, ${scan.buttons} buttons (${scan.tinyButtons} tiny), ${scan.colourChecks} player colour checks, ${scan.events} event handlers, ${scan.xmlHandlers} UI handlers.`),
      table.study
        ? el('p', {}, `Study by the ${table.study.model}, ${new Date(table.study.writtenAt).toLocaleDateString('en-GB')}: ${count(table.study.features, 'feature')} ` +
          `(${table.decisions.use} use, ${table.decisions.wrap} wrap, ${table.decisions.own} own), ${count(table.steps.length, 'step')} of play, ${count(table.study.checks, 'check')}.`)
        : el('p', { class: 'muted' }, table.missing ?? 'No model-written study yet.'),
      table.steps.length
        ? el('details', {}, el('summary', {}, 'Play flow'),
          el('ol', {}, table.steps.map(step => el('li', {}, `${step.who}: ${step.control || 'no control'}${step.oddities.length ? `. Oddities: ${step.oddities.join('; ')}` : ''}`))))
        : null,
      table.notebook?.guidance?.length
        ? el('details', {}, el('summary', {}, "The author's Notebook"),
          el('ul', {}, table.notebook.guidance.map(note => el('li', {}, `${note.tab}: scripts ${note.scripts}${note.changesPlay ? `. Changes play: ${note.how || 'yes'}` : ''}`))))
        : null,
      table.notebook?.privateTabs ? el('p', { class: 'muted' }, `${count(table.notebook.privateTabs, 'Notebook tab')} private to one seat, kept for that seat only.`) : null,
      table.features.length
        ? el('details', {}, el('summary', {}, 'Feature map'),
          el('ul', {}, table.features.map(feature => el('li', {}, `${feature.decision.toUpperCase()} ${feature.name}${feature.control ? `: ${feature.control}` : ''}`))))
        : null,
      el('p', { class: 'muted' }, `Drafted until a person checks it and it is played. To study again: start-buddy.cmd --study ${table.workshopId}. To forget it: --study-forget ${table.workshopId}.`)));
  }
  return box;
}

function defaultsForm(game) {
  if (!game.options.length) return el('p', { class: 'muted' }, `${game.title} has no start-up options to save yet.`);
  const saved = game.defaults ?? {};
  const fields = [];
  const form = el('form', {});
  for (const option of game.options) {
    if (option === 'seats') {
      fields.push(el('label', {}, 'Seats ', el('input', { name: 'seats', class: 'wide', value: saved.seats ?? '', placeholder: 'Red=person,Blue=buddy' }),
        el('span', { class: 'muted' }, ` Colour=person, buddy or empty. Colours: ${game.colours.join(', ')}.`)));
    }
    if (option === 'heroes') {
      fields.push(el('label', {}, 'Heroes ', el('input', { name: 'heroes', class: 'wide', value: saved.heroes ?? '', placeholder: 'Blue=fenn,Red=gaarkhan' }),
        el('span', { class: 'muted' }, ' Rebel seat=hero: fenn, gaarkhan, diala, jyn, mak or gideon.')));
    }
    if (option === 'campaign') {
      fields.push(el('label', {}, 'Play group to carry on ', el('input', { name: 'campaign', value: saved.campaign ?? '', placeholder: 'friday-group' }),
        el('span', { class: 'muted' }, ' Leave empty for no campaign.')));
    }
    if (option === 'monsters') {
      const chosen = new Set((saved.monsters ?? '').split(',').filter(Boolean));
      fields.push(el('fieldset', {}, el('legend', {}, 'Monsters (leave all unticked for the table\'s choice)'),
        game.monsters.map(name => el('label', { class: 'inline' }, el('input', { type: 'checkbox', name: 'monster', value: name, checked: chosen.has(name) }), name))));
    }
    if (option === 'guided') {
      fields.push(el('label', {}, el('input', { type: 'checkbox', name: 'guided', checked: saved.guided === true }), ' Guided game: the table pauses before each turn and Buddy explains'));
    }
    if (option === 'chat') {
      fields.push(el('label', {}, 'Table chat ', el('select', { name: 'chat' },
        [['auto', 'On, and quiet in a guided game'], ['on', 'On'], ['quiet', 'Quiet: only when asked'], ['off', 'Off']]
          .map(([value, text]) => el('option', { value, selected: (saved.chat ?? 'auto') === value }, text)))));
    }
    if (option === 'taunts') {
      fields.push(el('label', {}, el('input', { type: 'checkbox', name: 'taunts', checked: saved.taunts !== false }), ' Good-natured taunts when Buddy is an opponent'));
    }
  }
  form.append(el('h3', {}, 'Start-up defaults'), ...fields, el('div', { class: 'buttons' }, el('button', { class: 'primary', type: 'submit' }, 'Save defaults')));
  form.onsubmit = tryIt(async () => {
    const values = {};
    const e = form.elements;
    if (e.seats) values.seats = e.seats.value;
    if (e.heroes) values.heroes = e.heroes.value;
    if (e.campaign) values.campaign = e.campaign.value;
    if (game.options.includes('monsters')) values.monsters = [...form.querySelectorAll('input[name="monster"]:checked')].map(box => box.value).join(',');
    if (e.guided) values.guided = e.guided.checked;
    if (e.chat) values.chat = e.chat.value;
    if (e.taunts) values.taunts = e.taunts.checked;
    await api(`games/${game.id}/defaults`, values);
    await loadGames();
    return `Saved the ${game.title} defaults.`;
  });
  return form;
}

const fieldValue = (settings, name) => name.split('.').reduce((value, key) => value?.[key], settings);

function tunedForm(game) {
  const tuned = game.tuned;
  if (!tuned) return null;
  const form = el('form', {});
  const rows = tuned.fields.map(field => {
    const value = fieldValue(tuned.settings, field.name);
    const builtIn = fieldValue(tuned.defaults, field.name);
    let input;
    if (field.type === 'boolean') input = el('input', { type: 'checkbox', name: field.name, checked: value === true });
    else if (field.type === 'choice') input = el('select', { name: field.name }, field.choices.map(([v, text]) => el('option', { value: v, selected: value === v }, text)));
    else input = el('input', { type: 'number', name: field.name, value: String(value), min: field.min, max: field.max, step: field.type === 'whole' ? 1 : 'any', required: true });
    const shown = field.type === 'choice' ? field.choices.find(([v]) => v === builtIn)?.[1] : field.type === 'boolean' ? (builtIn ? 'yes' : 'no') : builtIn;
    return el('tr', {}, el('td', {}, el('label', {}, field.label)), el('td', {}, input),
      el('td', { class: 'muted' }, `built in ${shown}${field.min !== undefined ? `, ${field.min} to ${field.max}` : ''}`));
  });
  form.append(el('h3', {}, 'Rules-based player settings'), el('p', { class: tuned.source === 'unreadable' ? 'error' : 'muted' }, tuned.line),
    el('table', {}, rows),
    el('div', { class: 'buttons' },
      el('button', { class: 'primary', type: 'submit' }, 'Save settings'),
      el('button', { type: 'button', disabled: tuned.source === 'built-in', onclick: tryIt(async () => {
        const { message } = await api(`games/${game.id}/tuned/reset`, {});
        await loadGames();
        return message;
      }) }, 'Reset to the built-in settings')));
  form.onsubmit = tryIt(async () => {
    const settings = {};
    for (const field of tuned.fields) {
      const input = form.elements[field.name];
      const value = field.type === 'boolean' ? input.checked : field.type === 'choice' ? input.value : Number(input.value);
      const [head, tail] = field.name.split('.');
      if (tail) (settings[head] ??= {})[tail] = value;
      else settings[head] = value;
    }
    const { message } = await api(`games/${game.id}/tuned`, { settings });
    await loadGames();
    return message;
  });
  return form;
}

function campaignList(game) {
  const box = el('div', {}, el('h3', {}, 'Play groups and campaigns'));
  if (!game.campaigns.length) {
    box.append(el('p', { class: 'muted' }, 'No campaigns yet. Start one with a play group name above, or start-buddy.cmd --campaign friday-group.'));
    return box;
  }
  const shown = el('div', {});
  box.append(el('table', {}, el('tr', {}, el('th', {}, 'Play group'), el('th', {}, 'Campaign'), el('th', {}, 'Stage'), el('th', {}, 'Now'), el('th', {}, 'Saved'), el('th', {})),
    game.campaigns.map(c => el('tr', {}, el('td', {}, c.group), el('td', {}, c.campaign), el('td', {}, String(c.stage)), el('td', {}, c.winner ? `${c.winner} won` : c.step ?? ''),
      el('td', {}, c.savedAt ? new Date(c.savedAt).toLocaleString('en-GB') : ''),
      el('td', {},
        el('button', { type: 'button', onclick: tryIt(async () => {
          const { campaign } = await api(`campaigns/${encodeURIComponent(c.group)}`);
          fill(shown, el('h3', {}, `${c.group}: what the Rebels may know`), campaignView(campaign));
        }) }, 'Open'), ' ',
        el('button', { type: 'button', class: 'danger', onclick: tryIt(async () => {
          if (!await confirmTyped(`This deletes the Imperial Assault campaign record for ${c.group}. It cannot be undone.`, c.group)) return 'Nothing was changed.';
          const { message } = await api(`campaigns/${encodeURIComponent(c.group)}/forget`, { confirm: c.group });
          await loadGames();
          return message;
        }) }, 'Forget'))))), shown);
  return box;
}

function campaignView(c) {
  const list = items => (items?.length ? items.join(', ') : 'none');
  return el('div', {},
    el('p', {}, `${c.campaign}, stage ${c.stage}${c.step ? `, now: ${c.step}` : ''}${c.current ? ` (${c.current})` : ''}. Credits ${c.credits}, influence ${c.influence}. Allies: ${list(c.allies)}.`),
    el('table', {}, el('tr', {}, el('th', {}, 'Hero'), el('th', {}, 'XP'), el('th', {}, 'Items'), el('th', {}, 'Class cards'), el('th', {}, 'Rewards')),
      c.heroes.map(h => el('tr', {}, el('td', {}, h.id), el('td', {}, String(h.xp ?? 0)), el('td', {}, list(h.items)), el('td', {}, list(h.classCards)), el('td', {}, list(h.rewards))))),
    el('p', {}, `Empire: ${c.imperial.class ?? 'class not chosen'}, ${c.imperial.xp} XP. Villains: ${list(c.imperial.villains)}. Agendas in play: ${list(c.imperial.agendaInPlay)}.`),
    el('h3', {}, 'Missions played'),
    c.played.length ? el('ol', {}, c.played.map(p => el('li', {}, `${p.mission}: ${p.winner ?? 'no winner'}`))) : el('p', { class: 'muted' }, 'None yet.'),
    c.winner ? el('p', { class: 'ok' }, `The campaign is over: ${c.winner} won.`) : null);
}

function memoryBox(game) {
  const memory = game.memory;
  const box = el('div', {}, el('h3', {}, 'What Buddy learned'));
  if (!memory.exists) {
    box.append(el('p', { class: 'muted' }, `Buddy has no memory of ${game.title} on this PC yet.`));
    return box;
  }
  box.append(
    el('p', {}, memory.learned.length ? `Learned: ${memory.learned.join(', ')}.` : 'Nothing learned yet.', ` History: ${memory.history} ${memory.history === 1 ? 'record' : 'records'}.`),
    el('p', { class: 'muted' }, `Kept in ${memory.folder}.`),
    el('div', { class: 'buttons' },
      el('button', { type: 'button', class: 'danger', disabled: !memory.learned.length, onclick: tryIt(async () => {
        if (!await confirmTyped(`This removes what Buddy learned about ${game.title} on this PC: ${memory.learned.join(', ')}. Its history and the built-in game pack stay.`, game.id)) return 'Nothing was changed.';
        const { message } = await api(`games/${game.id}/reset-learnings`, { confirm: game.id });
        await loadGames();
        return message;
      }) }, 'Reset learnings'),
      el('button', { type: 'button', class: 'danger', onclick: tryIt(async () => {
        const campaigns = game.campaigns?.length ? `, its ${game.campaigns.length} campaign ${game.campaigns.length === 1 ? 'record' : 'records'}` : '';
        if (!await confirmTyped(`This deletes Buddy's memory of ${game.title} on this PC, including its history${campaigns}. The built-in game pack stays. It cannot be undone.`, game.id)) return 'Nothing was changed.';
        const { message } = await api(`games/${game.id}/forget`, { confirm: game.id });
        await loadGames();
        return message;
      }) }, 'Forget this game')));
  return box;
}

// Training ---------------------------------------------------------------------------------------------------------

const optionInputs = {
  subject: () => el('select', { name: 'subject' }, [['rules', 'Rules-based Buddy'], ['biggest', 'Always the biggest card'], ['random', 'Random legal moves'], ['model', 'A local model']].map(([v, t]) => el('option', { value: v }, t))),
  provider: () => el('select', { name: 'provider' }, [['ollama', 'Ollama'], ['lmstudio', 'LM Studio (model already loaded)']].map(([v, t]) => el('option', { value: v }, t))),
  model: () => el('input', { name: 'model', placeholder: 'qwen3:4b-instruct-2507-q4_K_M' }),
  pairs: kind => el('input', { type: 'number', name: 'pairs', min: kind === 'tune' ? 10 : 1, max: 500, value: kind === 'tune' ? '200' : '50' }),
  games: (kind, game) => el('input', { type: 'number', name: 'games', min: kind === 'tune' ? 10 : 1, max: game === 'imperial-assault' ? 500 : 1000, value: kind === 'tune' ? '200' : game === 'imperial-assault' ? '50' : '100' }),
  campaigns: () => el('input', { type: 'number', name: 'campaigns', min: 1, max: 50, value: '4' }),
  firstSeed: () => el('input', { type: 'number', name: 'firstSeed', min: 1, value: '1' }),
  heroes: () => el('input', { name: 'heroes', value: '2,3' }),
  monsters: () => el('input', { name: 'monsters', class: 'wide', value: 'dracula,creature' }),
  workers: (_kind, _game, max) => el('input', { type: 'number', name: 'workers', min: 1, max, value: String(max) }),
};
const optionLabels = {
  subject: 'Player to test against the rules-based Buddy', provider: 'Provider', model: 'Model', pairs: 'Seeds (each raced twice, sides swapped)', games: 'Games',
  campaigns: 'Campaigns for each party size', firstSeed: 'First seed', heroes: 'Seat counts', monsters: 'Monsters', workers: 'Workers',
};
let jobTimer = null;
let catalogue = null;

async function loadJobs() {
  let view;
  try {
    view = await api('jobs');
  } catch (problem) {
    return notice(problem.message, { error: true });
  }
  if (!catalogue) {
    catalogue = view;
    renderJobForm();
  }
  renderJob(view.current);
}

function renderJobForm() {
  const form = $('job-form');
  const gameSelect = el('select', { name: 'game' }, catalogue.catalogue.map(g => el('option', { value: g.game }, g.title)));
  const kindSelect = el('select', { name: 'kind' });
  const optionsBox = el('div', {});
  const drawKinds = () => {
    const game = catalogue.catalogue.find(g => g.game === gameSelect.value);
    fill(kindSelect, ...game.kinds.map(k => el('option', { value: k.kind }, k.title)));
    drawOptions();
  };
  const drawOptions = () => {
    const game = catalogue.catalogue.find(g => g.game === gameSelect.value);
    const kind = game.kinds.find(k => k.kind === kindSelect.value);
    fill(optionsBox, ...kind.options.map(name => el('label', {}, `${optionLabels[name] ?? name} `, optionInputs[name](kind.kind, game.game, catalogue.maxWorkers))));
  };
  gameSelect.onchange = drawKinds;
  kindSelect.onchange = drawOptions;
  fill(form, el('label', {}, 'Game ', gameSelect), el('label', {}, 'Job ', kindSelect), optionsBox,
    el('p', { class: 'muted' }, 'A model benchmark refuses to start while Tabletop Simulator is running. The other jobs run below normal priority.'),
    el('div', { class: 'buttons' }, el('button', { class: 'primary', type: 'submit', id: 'job-start' }, 'Start')));
  drawKinds();
  form.onsubmit = tryIt(async () => {
    const options = {};
    for (const input of optionsBox.querySelectorAll('input, select')) {
      if (input.value === '') continue;
      options[input.name] = input.type === 'number' ? Number(input.value) : input.value;
    }
    const { current } = await api('jobs', { game: gameSelect.value, kind: kindSelect.value, options });
    renderJob(current);
    return `${current.title} started.`;
  });
}

function renderJob(job) {
  const box = $('job');
  clearTimeout(jobTimer);
  const start = $('job-start');
  if (start) start.disabled = job?.state === 'running' || job?.state === 'cancelling';
  if (!job) {
    box.hidden = true;
    return;
  }
  box.hidden = false;
  const end = job.endedAt ? new Date(job.endedAt) : new Date();
  const minutes = ((end - new Date(job.startedAt)) / 60000).toFixed(1);
  const states = { running: 'Running', cancelling: 'Stopping', finished: 'Finished', failed: 'Stopped with an error', cancelled: 'Cancelled' };
  const heading = `${job.title}: ${states[job.state] ?? job.state}, ${minutes} minutes`;
  const output = job.lines.join('\n') || 'No output yet.';
  // While the job stays the same, only the heading and output change, so a button is never replaced under a click.
  const key = `${job.id}:${job.state}:${job.saveable}:${job.saved}`;
  if (shownJob?.key === key) {
    shownJob.heading.textContent = heading;
    const atEnd = shownJob.pre.scrollTop + shownJob.pre.clientHeight >= shownJob.pre.scrollHeight - 4;
    shownJob.pre.textContent = output;
    if (atEnd) shownJob.pre.scrollTop = shownJob.pre.scrollHeight;
    if (job.state === 'running' || job.state === 'cancelling') jobTimer = setTimeout(() => { if (currentTab === 'training') loadJobs(); }, 1000);
    return;
  }
  const pre = el('pre', {}, output);
  const title = el('h3', {}, heading);
  shownJob = { key, heading: title, pre };
  fill(box,
    title,
    pre,
    el('div', { class: 'buttons' },
      job.state === 'running' ? el('button', { type: 'button', class: 'danger', onclick: tryIt(async () => { renderJob((await api('jobs/cancel', {})).current); return 'Cancelling the job.'; }) }, 'Cancel') : null,
      job.saveable ? el('button', { type: 'button', class: 'primary', onclick: tryIt(async () => {
        const { message, current } = await api('jobs/save', {});
        renderJob(current);
        return message;
      }) }, job.saveable === 'settings' ? 'Save these settings into game memory' : 'Keep this model as a tested player') : null,
      job.saved ? el('span', { class: 'ok' }, 'Saved into game memory.') : null,
      job.state === 'finished' && !job.saveable && !job.saved && job.kind === 'tune' ? el('span', { class: 'muted' }, 'Nothing better was found, so there is nothing to save.') : null));
  pre.scrollTop = pre.scrollHeight;
  if (job.state === 'running' || job.state === 'cancelling') jobTimer = setTimeout(() => { if (currentTab === 'training') loadJobs(); }, 1000);
}
let shownJob = null;

// Status -----------------------------------------------------------------------------------------------------------

let statusTimer = null;
async function loadStatus() {
  clearTimeout(statusTimer);
  let status;
  try {
    status = await api('status');
  } catch (problem) {
    return notice(problem.message, { error: true });
  }
  const words = { looking: 'running, looking for a table it can play', attached: 'running, attached to a table', starting: 'starting', stopped: 'stopped', ended: 'not running (it ended without saying so)', never: 'not running' };
  const seats = status.seats ? Object.entries(status.seats).map(([colour, who]) => `${colour}: ${who}`).join(', ') : null;
  fill($('buddy-status'), 
    el('p', { class: status.running ? 'ok' : 'muted' }, `Buddy is ${status.running ? words[status.state] ?? 'running' : words[status.state] ?? 'not running'}.`),
    status.game ? el('p', {}, `Game: ${status.game}.`) : null,
    seats ? el('p', {}, `Seats: ${seats}.`) : null,
    status.player ? el('p', {}, `Player: ${status.player}.`) : null,
    status.study ? el('p', {}, status.study) : null,
    status.updatedAt ? el('p', { class: 'muted' }, `Last update ${new Date(status.updatedAt).toLocaleString('en-GB')}.`) : null,
    status.state === 'never' ? el('p', { class: 'muted' }, 'Start Buddy with start-buddy.cmd and this shows its table, seats and recent lines.') : null,
    status.lines.length ? el('pre', {}, status.lines.join('\n')) : null,
  );
  if (currentTab === 'status') statusTimer = setTimeout(loadStatus, 3000);
}

// Start ------------------------------------------------------------------------------------------------------------

for (const button of document.querySelectorAll('nav button')) button.addEventListener('click', () => showTab(button.dataset.tab));
if (!token) notice('This address has no token. Open the address Buddy printed in its window.', { error: true });
showTab('models');
