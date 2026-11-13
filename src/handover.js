import { performance } from 'node:perf_hooks';
import { GB, lowGraphicsBytes } from './resources.js';

// Handing over mid-game (docs/resource-awareness.md, "Handing over mid-game"). While Buddy plays with its own local
// model, two things move its moves to a desktop assistant: graphics memory running short (the back-off threshold),
// or another app loading a model. Buddy says why in one line, releases its model and hands the next decision to a
// connected assistant, with no restart: each session reads the table afresh, so the game state carries over. Once
// on the assistant it stays there for the rest of the game, so it never flips back and forth.
//
// With no assistant connected Buddy pauses and offers two ways on: connect one and type resume, or type baseline.
//
// - model: the local-model player (label, provider, name, release).
// - brain: the brain port, to see whether an assistant is connected.
// - useAssistant(): says the privacy line and returns the assistant player.
// - listLoaded(): the models loaded in each provider now, as { provider, name }.
// - known: the models loaded once Buddy chose its player, so only a model loaded after that counts as new.
// - measure(): a graphics reading, so the line after an unload can say how much was freed.
// - mayUnload(), ask(question), onRestore(restore): for a model that was loaded before Buddy started (borrowed),
//   which Buddy frees only with the saved permission or a yes, and offers back when it stops.
export function createHandover({
  model, brain, useAssistant, listLoaded, known = [], log = () => {}, lowBytes = lowGraphicsBytes, checkEveryMs = 5000,
  now = () => performance.now(), measure, mayUnload = () => false, ask, onRestore = () => {},
}) {
  let current = model;
  let ended = false;
  let lastListed = null;
  let newModel = null;
  const key = entry => `${entry?.provider}\u0000${entry?.name}`;
  const seen = new Set([...known.map(key), key(model)]);
  const lowText = `the graphics card has less than ${Math.max(1, Math.ceil(lowBytes / GB))} GB free`;

  // The delegating player: every decision goes to whoever plays now.
  const player = {
    get label() { return current.label; },
    get kind() { return current.kind; },
    get usesGraphics() { return current === model && model.usesGraphics === true; },
    pick: question => current.pick(question),
    choose: snapshot => current.choose(snapshot),
    explain: step => current.explain?.(step),
    // The table chat's voice follows whoever plays now (src/table-chat.js decides where an assistant may speak).
    get talk() { return current.talk; },
  };

  async function lookForNewModel() {
    if (!listLoaded || (lastListed !== null && now() - lastListed < checkEveryMs)) return newModel;
    lastListed = now();
    try {
      newModel = (await listLoaded() ?? []).find(entry => entry?.name && !seen.has(key(entry))) ?? null;
    } catch {
      newModel = null;
    }
    return newModel;
  }

  // Called with the back-off watcher's reading before each decision. Returns a reason to pause, or null.
  async function check(lowReason) {
    if (ended || current !== model) return null;
    const short = Boolean(lowReason);
    const appeared = short ? null : await lookForNewModel();
    if (!short && !appeared) return null;
    if (!brain?.connected()) {
      return short
        ? `Buddy paused because ${lowText}, and the game can freeze when it runs out. ${waysOn}`
        : `Buddy paused because another app has loaded ${appeared.name} in ${appeared.provider}, and two models beside the game can freeze it. ${waysOn}`;
    }
    const why = short ? lowText[0].toUpperCase() + lowText.slice(1) : `Another app has loaded ${appeared.name} in ${appeared.provider}`;
    log(`${why}, so Buddy will release its local model and hand its moves to the desktop assistant for the rest of this game.`);
    // The model is freed before the assistant's first move. A failed unload never stops the switch.
    await freeModel();
    current = useAssistant();
    return null;
  }

  async function freeModel() {
    try {
      if (model.release) {
        await model.release(log, { measure });
      } else if (model.borrowed) {
        await freeBorrowed(model.borrowed, { log, measure, mayUnload, ask, onRestore });
      } else {
        log(`Buddy stopped using ${model.label}. It was loaded before Buddy started, so Buddy left it loaded.`);
      }
    } catch (failure) {
      log(`Buddy could not unload its model (${failure?.message ?? failure}). Unload it yourself if you don't need it.`);
    }
  }

  // After baseline the rules-based player plays, which needs no graphics memory.
  const stop = () => { ended = true; };
  return { player, check, stop, handedOver: () => current !== model };
}

// Frees a model that was loaded before Buddy started and that Buddy used, when Buddy moves to an assistant: at once
// with the saved permission, otherwise after a yes. Without either it stays loaded and one line says how to allow it.
export async function freeBorrowed(lent, { log = () => {}, measure, mayUnload = () => false, ask, onRestore = () => {} }) {
  let yes = mayUnload() === true;
  if (!yes && ask) {
    const answer = await ask(`Buddy was using ${lent.name} in ${lent.provider}, which was loaded before Buddy started, and another app may be using it. ` +
      'Unload it now that the desktop assistant is playing? [y/N] ');
    yes = /^(y|yes)$/i.test(String(answer ?? '').trim());
    if (!yes) {
      log(`Buddy left ${lent.name} loaded in ${lent.provider}.`);
      return;
    }
  }
  if (!yes) {
    log(`Buddy left ${lent.name} loaded in ${lent.provider}. To let Buddy unload a model it was using when it moves to an assistant, ` +
      'start with --may-unload-models or set TTS_BUDDY_MAY_UNLOAD=1.');
    return;
  }
  const restore = await lent.free({ report: log, measure });
  if (restore) onRestore(restore);
}

const waysOn ='Connect a desktop assistant such as Claude or ChatGPT and type resume to let it take over, or type baseline to carry on with the rules-based player.';
