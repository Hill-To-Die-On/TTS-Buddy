// Each game's saved defaults from the settings page (docs/settings-page.md): the same options the start-up flags
// give, kept in settings.json under games.<game>. They are checked with the same parsers as the flags, both when the
// page saves them and when Buddy starts. At start-up a flag always wins; a saved value that no longer parses is
// reported in one line and skipped, so a stale setting never stops Buddy.
import { isPlayGroup } from './ia-campaign.js';
import { parseHeroes } from './imperial-assault.js';
import { parseMonsters, parseSeats } from './multi-seat.js';
import { chatModes } from './table-chat.js';

export const seatColours = ['Yellow', 'Blue', 'Orange', 'Pink', 'Green', 'Red', 'Purple', 'Teal', 'White', 'Brown', 'Grey', 'Black'];
export const horrifiedMonsters = ['dracula', 'mummy', 'frankenstein', 'creature', 'wolfman', 'invisibleman'];

export const gameTitles = { 'signal-run': 'Signal Run', 'flamme-rouge': 'Flamme Rouge', horrified: 'Horrified', 'imperial-assault': 'Imperial Assault' };
// Which options each game has, in the order the page shows them.
export const gameOptions = {
  'signal-run': [],
  'flamme-rouge': ['chat', 'taunts'],
  horrified: ['seats', 'monsters', 'guided', 'chat', 'taunts'],
  'imperial-assault': ['seats', 'heroes', 'campaign', 'chat', 'taunts'],
};

const seatText = seats => Object.entries(seats.assign).map(([colour, who]) => `${colour}=${who}${seats.players[colour] ? ':' + seats.players[colour] : ''}`).join(',');

// Each option: how to check the saved value (returning what is stored) and how to turn it into what start-up uses.
const checks = {
  chat: value => {
    if (value === 'auto' || value === null) return undefined;
    if (!chatModes.includes(value)) throw Error(`Choose the chat as auto, ${chatModes.join(', ')}.`);
    return value;
  },
  taunts: value => {
    if (typeof value !== 'boolean') throw Error('Taunts are on or off.');
    return value;
  },
  guided: value => {
    if (typeof value !== 'boolean') throw Error('The guided game is on or off.');
    return value;
  },
  seats: value => (String(value ?? '').trim() ? seatText(parseSeats(value, seatColours)) : undefined),
  monsters: value => (String(value ?? '').trim() ? parseMonsters(value, horrifiedMonsters).join(',') : undefined),
  heroes: value => (String(value ?? '').trim() ? Object.entries(parseHeroes(value)).map(([seat, hero]) => `${seat}=${hero}`).join(',') : undefined),
  campaign: value => {
    const group = String(value ?? '').trim().toLowerCase();
    if (!group) return undefined;
    if (!isPlayGroup(group)) throw Error('Name the play group in lower-case letters, digits and dashes, for example friday-group.');
    return group;
  },
};

// A checked copy of one game's defaults: only the options the game has, with empty ones left out.
export function checkGameDefaults(game, value) {
  const options = gameOptions[game];
  if (!options) throw Error('Not a game Buddy knows.');
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw Error('Send the game defaults as an object.');
  const out = {};
  for (const [name, given] of Object.entries(value)) {
    if (!options.includes(name)) throw Error(`${gameTitles[game]} has no ${name} option.`);
    const checked = checks[name](given);
    if (checked !== undefined) out[name] = checked;
  }
  return out;
}

const flagFor = { seats: '--seats', monsters: '--monsters', heroes: '--heroes', guided: '--guided', campaign: '--campaign', chat: '--chat', taunts: '--no-taunts' };
const optionWords = { seats: 'seats', monsters: 'Monsters', heroes: 'heroes', campaign: 'play group', chat: 'chat setting', taunts: 'taunts setting', guided: 'guided setting' };

// What start-up uses for this game: base holds the values from the flags ({ seats, monsters, heroes, guided,
// campaignGroup }); a saved value fills in only where its flag was not given. chatOptions ({ mode, taunts }) is
// set for this game in place, since every session reads it.
export function gameStartOptions({ game, argv = [], settings = {}, base = {}, chatOptions, log = () => {} }) {
  const saved = settings?.games?.[game];
  const out = { ...base };
  const given = name => argv.includes(flagFor[name]);
  const use = (name, apply) => {
    if (saved?.[name] === undefined || given(name) || !gameOptions[game]?.includes(name)) return;
    try {
      apply(checks[name](saved[name]));
    } catch (problem) {
      log(`Buddy did not use the saved ${optionWords[name]} for ${gameTitles[game]} (${problem.message}) Change them on the settings page.`);
    }
  };
  use('seats', value => { if (value) out.seats = parseSeats(value, seatColours); });
  use('monsters', value => { if (value) out.monsters = value.split(','); });
  use('heroes', value => { if (value) out.heroes = parseHeroes(value); });
  use('campaign', value => { if (value) out.campaignGroup = value; });
  use('guided', value => { out.guided = value; });
  if (chatOptions) {
    if (!given('chat')) chatOptions.mode = null;
    if (!given('taunts')) chatOptions.taunts = true;
    use('chat', value => { chatOptions.mode = value ?? null; });
    use('taunts', value => { chatOptions.taunts = value; });
  }
  return out;
}
