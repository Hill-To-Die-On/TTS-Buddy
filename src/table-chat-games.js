import { describeView as describeFlammeRouge, kindNames } from './flamme-rouge.js';
import { chooseHorrifiedRules, describeHorrifiedAction, describeHorrifiedPublic, heroNames as horrifiedHeroes, monsterNames, scoreHorrifiedActions } from './horrified.js';
import { describeImperialAssaultPublic, heroNames as rebelHeroes, imperialSeat } from './imperial-assault.js';

// Each game's part of Buddy in the table chat (docs/table-chat.md): who its Buddy seats are and on which side, what
// each may say, the rules answers, and the moments worth a word. public(view) keeps only what everyone can see;
// TableChat reads nothing else for an opponent.

const lowerFirst = text => text ? text[0].toLowerCase() + text.slice(1) : text;
const listed = items => items.length < 2 ? items.join('') : items.slice(0, -1).join(', ') + ' and ' + items.at(-1);
const without = (view, fields) => Object.fromEntries(Object.entries(view).filter(([field]) => !fields.includes(field)));
const seatOnly = ['you', 'legalActions', 'decision', 'question', 'suggested', 'reason', 'seat', 'lastRound', 'humanCommitted'];

// "guides Maria to the Barn" -> "guide Maria to the Barn"; "keeps its Perk" -> "keep my Perk".
export function firstPerson(text) {
  return String(text ?? '').replace(/^(\w+)/, word => {
    if (/(ss|ch|sh|x|o)es$/.test(word)) return word.slice(0, -2);
    return word.endsWith('s') ? word.slice(0, -1) : word;
  }).replace(/\bits\b/g, 'my');
}

// Flamme Rouge: Buddy is always an opponent with a hidden hand ----------------------------------------------------
const frWaiting = {
  start: 'The race starts when the person at the Buddy window types start.',
  'human-placement': 'Put your two riders on the start squares, then type ready in the Buddy window.',
  'human-cards': 'Draw four cards for each rider, put one face down for each, then type reveal in the Buddy window.',
};
export const flammeRougeChat = {
  game: 'flamme-rouge',
  title: 'Flamme Rouge',
  public: view => ({ ...without(view, seatOnly), turn: null }),
  buddySeats: view => (view.seats?.buddy ? [{ colour: view.seats.buddy, role: 'opponent', team: 'buddy', label: 'Buddy', names: ['buddy', view.seats.buddy] }] : []),
  teamOf: (view, colour) => (colour === view.seats?.buddy ? 'buddy' : 'people'),
  label: (view, colour) => (colour === view.seats?.buddy ? 'Buddy' : colour),
  persona: () => 'You race against the person, with a cycling commentator\'s cheek.',
  publicContext: view => describeFlammeRouge({ ...view, note: '' }),
  help: view => [
    frWaiting[view.waitingFor] ?? '',
    'Each round you pick one card from four for each rider and it moves that many squares. Riders who end a move with a gap ahead take an exhaustion card, and riders one square behind another catch the slipstream.',
  ].filter(Boolean).join(' '),
  noAdvice: "I'm racing you, so no tips from me. Type help for the rules.",
  deflections: ['A rider never shows their cards.', 'Nice try. Keep pedalling.', "You'll see my cards when everyone else does."],
  retorts: ['Talk is cheap, pedalling is not.', "We'll settle this on the road.", 'Save your breath for the climb.'],
  hiddenWords: [/\bhand\b/i, /\bcards?\b/i, /\bdecks?\b/i, /\b(holding|kept back|up my sleeve)\b/i],
  entityNames: () => [],
  moments(previous, view) {
    const out = [];
    const front = v => Math.max(0, ...v.riders.map(rider => rider.pos));
    const leader = v => v.riders.filter(rider => rider.pos === front(v) && rider.pos > 0).map(rider => rider.team);
    const now = leader(view);
    if (view.round > 0 && now.length === 1 && now[0] === 'buddy' && leader(previous).join() !== 'buddy') out.push({ kind: 'lead', by: 'opponent', key: `lead:${view.round}` });
    if (view.winner === 'buddy' && !previous.winner) out.push({ kind: 'win', by: 'opponent', key: 'win' });
    return out;
  },
  lines: {
    lead: ['Enjoy the view of my back wheel.', 'Just stretching my legs at the front.', 'The air is lovely up here at the front.'],
    win: ['Across the line first! Good race, that.', 'A win for me. Fancy a rematch?'],
  },
};

// Horrified: every Buddy is a teammate and everything is public ---------------------------------------------------
const horrifiedHero = hero => horrifiedHeroes[hero] ?? hero;
const horrifiedOption = (view, action) => firstPerson(describeHorrifiedAction(view, action));
export const horrifiedChat = {
  game: 'horrified',
  title: 'Horrified',
  public: view => without(view, seatOnly),
  buddySeats: view => view.seats.filter(seat => seat.controller === 'buddy').map(seat => {
    const hero = seat.hero ? horrifiedHero(seat.hero) : null;
    return {
      colour: seat.colour, role: 'teammate', team: seat.team ?? 'heroes',
      label: `Buddy (${seat.colour}${hero ? ', the ' + hero : ''})`,
      names: [seat.colour, ...(hero ? [hero, ...hero.split(' ').filter(word => word.length > 3)] : [])],
    };
  }),
  teamOf: (view, colour) => view.seats.find(seat => seat.colour === colour)?.team ?? 'heroes',
  label: (view, colour) => {
    const seat = view.seats.find(entry => entry.colour === colour);
    return seat?.hero ? `${colour} (the ${horrifiedHero(seat.hero)})` : colour;
  },
  persona: () => 'You are a calm, steady teammate in a cooperative game against classic monsters.',
  quietByDefault: view => Boolean(view.guided) || view.status === 'tutorial',
  assistantMaySpeak: true,
  mayReadSeat: () => true,
  publicContext: describeHorrifiedPublic,
  seatContext(own) {
    const hero = own.state?.heroes.find(entry => entry.seat === own.seat);
    const perks = hero?.perks?.map(perk => perk.text || perk.perk).filter(Boolean) ?? [];
    const options = scoreHorrifiedActions(own).filter(entry => entry.action.type !== 'pass').slice(0, 3).map(entry => horrifiedOption(own, entry.action));
    return [
      describeHorrifiedPublic(own),
      hero ? `You are the ${horrifiedHero(hero.hero)}${hero.space ? ' at the ' + hero.space : ''}.` : '',
      perks.length ? `Your Perks: ${perks.join('; ')}.` : '',
      options.length ? `Your best options now: ${options.join('; ')}.` : '',
    ].filter(Boolean).join(' ');
  },
  help: (view, colour) => [
    view.turn?.seat === colour && view.turn.step === 'hero' ? `It's your turn, with ${view.turn.actionsLeft} ${view.turn.actionsLeft === 1 ? 'action' : 'actions'} left.` : '',
    'Each action can move you, guide a Villager, pick up Items, share Items, work on a Monster\'s task or defeat it. Talk about your Perks: you can play them on any turn.',
  ].filter(Boolean).join(' '),
  plan(own) {
    if (!own.legalActions?.length && !own.decision) return null;
    const id = chooseHorrifiedRules(own);
    const action = [...own.legalActions, ...(own.decision?.options ?? [])].find(entry => entry.id === id);
    if (!action || action.type === 'pass') return "I'm keeping my Perk for now, and waiting for my turn.";
    return `I'm going to ${horrifiedOption(own, action)}.`;
  },
  advice({ asker }) {
    if (!asker) return "I can't see your options just now.";
    const options = scoreHorrifiedActions(asker).filter(entry => !['pass', 'end'].includes(entry.action.type)).slice(0, 2);
    if (!options.length) return "It isn't your turn yet. Ask me again when it is.";
    return `If I were you I'd ${options.map(entry => horrifiedOption(asker, entry.action)).join(', or ')}.`;
  },
  suggests: text => /\b(move|go|head|run|walk|guide|bring|escort|lead|pick|grab|collect|give|share|trade|advance|work|defeat|kill|beat|perk|use|send|end)\b/i.test(text),
  verbs: {
    move: ['move', 'go', 'head', 'run', 'walk'], guide: ['guide', 'bring', 'escort', 'lead'], pickup: ['pick', 'grab', 'collect'],
    share: ['give', 'share', 'trade'], advance: ['advance', 'work', 'task'], defeat: ['defeat', 'kill', 'beat'], perk: ['perk'],
    end: ['end'],
  },
  actionWords: (view, action) => `${describeHorrifiedAction(view, action)} ${action.label ?? ''} ${action.to ?? ''} ${action.villager ?? ''}`,
  optionText: horrifiedOption,
  theName: name => (/^[A-Z][a-z]+$/.test(name) && !Object.values(monsterNames).includes(name) ? name : `the ${name}`),
  entityNames(view) {
    const s = view.state;
    if (!s) return [];
    return [...new Set([
      ...s.villagers.flatMap(villager => [villager.name, villager.space]),
      ...s.monsters.flatMap(monster => [monsterNames[monster.name] ?? monster.name, monster.space].filter(Boolean)),
      ...s.heroes.flatMap(hero => [horrifiedHero(hero.hero), hero.space].filter(Boolean)),
      ...Object.keys(s.itemsAt ?? {}),
    ])];
  },
  affectsPerson(own, action, people) {
    const heroOf = colour => own.state?.heroes.find(hero => hero.seat === colour)?.hero;
    const theirs = people.map(heroOf).filter(Boolean).map(horrifiedHero);
    if (action.type === 'share' && (people.includes(action.from) || people.includes(action.to))) return true;
    return Boolean(action.hero && theirs.some(name => String(action.hero).includes(name)));
  },
  deflections: ['Everything in this game is on the table, so have a look.'],
  retorts: ['Steady on, we are on the same side.'],
  moments(previous, view) {
    const out = [];
    for (const monster of view.state?.monsters ?? []) {
      const before = previous.state?.monsters.find(entry => entry.name === monster.name);
      if (monster.defeated && before && !before.defeated) out.push({ kind: 'cheer', by: 'teammate', key: `defeated:${monster.name}` });
    }
    if (view.winner === 'heroes' && !previous.winner) out.push({ kind: 'win', by: 'teammate', key: 'win' });
    return out;
  },
  lines: {
    cheer: ['Nicely done. One fewer to worry about.', "That's one Monster sorted.", 'Good work, team.'],
    win: ['We did it. The village is safe.', 'A win for the Heroes. Well played, everyone.'],
  },
};

// Imperial Assault: Black is Buddy, the Empire, an opponent holding secrets; a Rebel Buddy is a teammate ----------
const rebelName = hero => rebelHeroes[hero] ?? hero;
const iaOption = (view, action) => lowerFirst(action.label || action.type);
const figureName = (view, id) => view.state?.figures.find(figure => figure.id === id)?.name;
export const imperialAssaultChat = {
  game: 'imperial-assault',
  title: 'Imperial Assault',
  public: view => without(view, seatOnly),
  buddySeats: view => view.seats.filter(seat => seat.controller === 'buddy').map(seat => {
    if (seat.colour === imperialSeat || seat.side === 'imperial') {
      return { colour: seat.colour, role: 'opponent', team: 'empire', label: 'Buddy (the Empire)', names: ['empire', 'imperial', 'imperials', 'black', 'games master', 'gm'] };
    }
    const hero = seat.hero ? rebelName(seat.hero) : null;
    return {
      colour: seat.colour, role: 'teammate', team: 'rebels', label: `Buddy (${seat.colour}${hero ? ', ' + hero : ''})`,
      names: [seat.colour, ...(hero ? [hero, hero.split(' ')[0]] : [])],
    };
  }),
  teamOf: (view, colour) => view.seats.find(seat => seat.colour === colour)?.team ?? 'rebels',
  label: (view, colour) => {
    const seat = view.seats.find(entry => entry.colour === colour);
    return seat?.hero ? `${colour} (${rebelName(seat.hero)})` : colour;
  },
  persona: seat => (seat.role === 'opponent'
    ? 'You speak for the Galactic Empire as its games master: dry, confident and polite.'
    : 'You play a Rebel hero beside the person: warm, brave and practical.'),
  modCommand: /^(clearmap|sounds (on|off)|clips (on|off)|timer\b.*|[a-z]\d{1,2}[ab]?)$/i,
  mayReadSeat: (view, colour, buddy) => {
    const team = colour2 => view.seats.find(seat => seat.colour === colour2)?.team;
    return team(colour) === 'rebels' && team(buddy) === 'rebels';
  },
  publicContext(view) {
    const heroes = (view.state?.figures ?? []).filter(figure => figure.side === 'rebel')
      .map(figure => `${figure.name} ${figure.wounded ? 'wounded' : `${figure.damage} damage of ${figure.health}`}`);
    const imperials = (view.state?.figures ?? []).filter(figure => figure.side === 'imperial' && figure.alive).map(figure => figure.name);
    return [
      describeImperialAssaultPublic(view),
      view.missionInfo?.goals?.length ? `Goals: ${view.missionInfo.goals.join(' ')}` : '',
      heroes.length ? `Heroes: ${heroes.join(', ')}.` : '',
      imperials.length ? `Imperial figures on the board: ${listed([...new Set(imperials)])}.` : '',
    ].filter(Boolean).join(' ');
  },
  seatContext(own) {
    const options = (own.legalActions ?? []).slice(0, 4).map(action => iaOption(own, action));
    const pick = own.legalActions?.find(action => action.id === own.suggested);
    return [
      imperialAssaultChat.publicContext(own),
      options.length ? `Your options now: ${options.join('; ')}.` : '',
      pick ? `Your own pick: ${iaOption(own, pick)}.` : '',
    ].filter(Boolean).join(' ');
  },
  help: (view, colour) => [
    view.turn?.seat === colour ? "It's your activation." : '',
    'On an activation a hero takes two actions: move, attack, interact with a door, terminal or crate, rest, or use an ability. Press your choices on Buddy\'s board.',
  ].filter(Boolean).join(' '),
  plan(own) {
    const pick = own.legalActions?.find(action => action.id === own.suggested) ?? own.legalActions?.[0];
    return pick ? `I'm going to ${iaOption(own, pick)}.` : null;
  },
  advice({ asker }) {
    if (!asker?.legalActions?.length) return "It isn't your activation yet. Ask me again when it is.";
    const pick = asker.legalActions.find(action => action.id === asker.suggested);
    const others = asker.legalActions.filter(action => action !== pick && action.type !== 'end').slice(0, pick ? 1 : 2);
    return `If I were you I'd ${[pick, ...others].filter(Boolean).map(action => iaOption(asker, action)).join(', or ')}.`;
  },
  noAdvice: 'Advice from the Empire? Surrender would be my advice.',
  teammateProbe: "I can't see the Empire's hidden cards any more than you can.",
  suggests: text => /\b(attack|charge|shoot|hit|blast|strike|move|go|run|head|step|open|interact|terminal|door|crate|rest|recover|use|end)\b/i.test(text),
  verbs: {
    attack: ['attack', 'charge', 'shoot', 'hit', 'blast', 'strike'], move: ['move', 'run', 'head', 'step'],
    interact: ['open', 'interact', 'door', 'crate'], rest: ['rest', 'recover'], end: ['end'],
  },
  actionWords: (view, action) => `${action.label ?? ''} ${action.type} ${figureName(view, action.target) ?? ''} ${figureName(view, action.figure) ?? ''}`,
  optionText: iaOption,
  theName: name => `the ${name}`,
  entityNames(view) {
    const s = view.state;
    if (!s) return [];
    return [...new Set([
      ...s.figures.flatMap(figure => [figure.name, figure.unit].filter(Boolean)),
      ...s.objects.map(object => object.kind),
      'officer', 'stormtrooper', 'probe droid', 'trooper',
    ])];
  },
  affectsPerson(own, action, people) {
    const theirs = own.seats.filter(seat => people.includes(seat.colour)).map(seat => seat.hero);
    return Boolean(action.hero && theirs.includes(action.hero)) || (action.type === 'campaign' && Number(action.cost) > 0);
  },
  deflections: ["The Empire's plans are on a need-to-know basis.", "You'll find out soon enough.", 'Nice try. My lips are sealed.'],
  retorts: ['Your optimism is noted.', 'Bold words from the Rebellion.', "We'll see how long that lasts."],
  hiddenWords: [/\breserves?\b/i, /\bagenda\b/i, /\bdecks?\b/i, /\bhidden\b/i, /\bkept\b/i, /\bsecrets?\b/i, /\bevents?\b/i,
    /\bplan(s|ned|ning)?\b/i, /\breinforce/i, /\bdeploy/i, /\bcards?\b/i, /\bsurprise\b/i],
  moments(previous, view) {
    const out = [];
    const before = id => previous.state?.figures.find(figure => figure.id === id);
    for (const figure of view.state?.figures ?? []) {
      const was = before(figure.id);
      if (!was) continue;
      if (figure.side === 'rebel' && figure.wounded && !was.wounded) out.push({ kind: 'heroWounded', by: 'opponent', key: `wounded:${figure.id}` });
      if (figure.side === 'imperial' && !figure.alive && was.alive) out.push({ kind: 'cheer', by: 'teammate', key: `defeated:${figure.id}` });
    }
    for (const object of view.state?.objects ?? []) {
      const was = previous.state?.objects.find(entry => entry.id === object.id);
      if (object.kind === 'terminal' && object.destroyed && was && !was.destroyed) out.push({ kind: 'objectiveLost', by: 'opponent', key: `terminal:${object.id}` });
    }
    if (view.winner === 'empire' && !previous.winner) out.push({ kind: 'win', by: 'opponent', key: 'win' });
    if (view.winner === 'rebels' && !previous.winner) out.push({ kind: 'cheer', by: 'teammate', key: 'win' });
    return out;
  },
  lines: {
    heroWounded: ['A flesh wound, surely. Do carry on.', 'The Empire sends its regards.', 'Perhaps sit the next one out?'],
    objectiveLost: ['That terminal was looking lonely anyway.', 'We have plenty more where that came from.', 'A minor setback. Noted.'],
    win: ['The Empire thanks you for your cooperation.', 'Order is restored. Good game.'],
    cheer: ['Nice shooting!', 'One fewer trooper to worry about.', 'That is how the Rebellion does it.'],
  },
};

export const chatProfiles = { 'flamme-rouge': flammeRougeChat, horrified: horrifiedChat, 'imperial-assault': imperialAssaultChat };
export const riderName = kind => kindNames[kind] ?? kind;
