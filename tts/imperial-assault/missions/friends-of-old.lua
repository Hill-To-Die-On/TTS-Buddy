-- Friends of Old, a red side mission of the Core Set campaign, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 11) and the
-- red side mission card (hero and reward card). The official FAQ (version 2.1.1) has no errata for this mission. In our
-- own words: numbers, ids and squares only, no wording from the book. Squares are on the mission's grid,
-- maps/friends-of-old.lua.
--
-- The four mission tokens are named by colour, not by square: their colours are dealt at random over the four marked
-- spaces (map.tokenSpaces, and the grid's token points), face down. Buddy reports each reveal with the token's id and
-- colour, and who revealed it (by='hero' or by='imperial').
IAMissions = IAMissions or {}

local function squad(colour, extra)
  local effects = {{kind='revealToken', token='token-'..colour}}
  for _,e in ipairs(extra) do effects[#effects+1] = e end
  return effects
end
local greens = {points={'green-ne', 'green-se', 'green-south'}, choice='imperial'}

IAMissions['friends-of-old'] = {
  id = 'friends-of-old', name = 'Friends of Old', campaign = 'core', kind = 'side mission (red)',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide page 11 (The User\'s copy) and the red side mission card, read 12 November 2026; no FAQ errata',

  map = {
    grid = 'friends-of-old', -- IAMap.maps['friends-of-old']
    placement = nil,         -- no placement on the mod's table read yet
    areas = {},
    objects = {
      {id='crate-1', kind='crate', at='9,3'}, {id='crate-2', kind='crate', at='5,4'},
      {id='crate-3', kind='crate', at='4,10'}, {id='crate-4', kind='crate', at='7,10'},
    },
    points = {
      {id='entrance', kind='entrance', at='1,8'},
      {id='green-ne', kind='deployment', colour='green', at='10,1'},
      {id='green-se', kind='deployment', colour='green', at='10,11'},
      {id='green-south', kind='deployment', colour='green', at='4,13'},
    },
  },

  setup = {
    -- the four face-down tokens are dealt at random over the marked spaces (IAMission.start)
    deal = {{tokens={'token-red', 'token-blue', 'token-green', 'token-yellow'}, spaces={'4,2', '7,7', '10,12', '1,13'}, random=true}},
    threat = 0, round = 1,
    threatLevel = 2,          -- the earliest side-mission slot's; the campaign log gives the real one (IAMission.new opts.threatLevel)
    threatGain = {threatLevel=2}, optionalDeployment = true,
    requiredHeroes = {'gideon'},
    allies = {barred={'rebelTrooper'}},
    heroes = 'entrance',
    initial = {'officer', 'stormtrooper'},
    reserved = {'officerElite', 'probeDroid', 'stormtrooper'},
    open = 3,
    positions = {             -- where the mission map shows the initial groups
      stormtrooper = {'9,7', '8,9', '8,10'},
      officer = {'9,10'},
    },
  },

  tokens = {
    {id='token-red', kind='mission', colour='red', side='neutral', facedown=true},
    {id='token-blue', kind='mission', colour='blue', side='neutral', facedown=true},
    {id='token-green', kind='mission', colour='green', side='neutral', facedown=true},
    {id='token-yellow', kind='mission', colour='yellow', side='neutral', facedown=true},
  },

  -- The Rebel Troopers hiding under the red, blue and green tokens (yellow hides an Imperial Officer instead).
  figures = {
    {id='trooper-red', name='Rebel Trooper', unit='rebelTrooper', side='rebel', mods={health={threatLevel=1}}},
    {id='trooper-blue', name='Rebel Trooper', unit='rebelTrooper', side='rebel', mods={health={threatLevel=1}}},
    {id='trooper-green', name='Rebel Trooper', unit='rebelTrooper', side='rebel', mods={health={threatLevel=1}}},
  },

  rules = {
    {id='hidden-rebels', kind='interact', target='mission', by='hero', test={attributes={'insight'}, successes=1},
      text='A hero may interact with a mission token, testing Insight, to reveal it. A revealed token becomes a Rebel Trooper (see The Squad).'},
    {id='trooper-allies', kind='ally', figure='rebelTrooper', cost=0,
      text='The heroes control the revealed Rebel Troopers as allies.'},
    {id='trooper-limits', kind='modify', figure='rebelTrooper', mods={health={threatLevel=1}}, abilities={'one-move-action'},
      text='Each Rebel Trooper has extra health equal to the threat level and may spend at most one action a turn on moving.'},
    {id='trooper-escape', kind='escape', via='entrance', by='rebelTrooper',
      text='A Rebel Trooper may escape at the entrance.'},
    {id='imperial-reveals',
      text='From the end of round 4, at the end of each round the Imperial player reveals one face-down token of his choice; a Rebel Trooper that comes out suffers damage equal to the threat level and is stunned.'},
  },

  events = {
    {id='squad-red', when={on='tokenRevealed', match={colour='red'}},
      text='The red token: a Rebel Trooper who patches up a hero, and Imperial reinforcements.',
      effects=squad('red', {
        {kind='replaceToken', token='token-red', with='trooper-red', text='A Rebel Trooper takes the token\'s place.'},
        {kind='heal', amount=5, target='hero', within=3, from='trooper-red', text='A hero within 3 spaces of this trooper recovers 5 damage.'},
        {kind='deploy', group='stormtrooper', to=greens, text='The reserved Stormtroopers deploy at a green point.'},
      })},
    {id='squad-blue', when={on='tokenRevealed', match={colour='blue'}},
      text='The blue token: a focused Rebel Trooper who may attack at once, and the Empire gains threat.',
      effects=squad('blue', {
        {kind='replaceToken', token='token-blue', with='trooper-blue', text='A Rebel Trooper takes the token\'s place.'},
        {kind='condition', condition='focused', target='trooper-blue'},
        {kind='interrupt', figure='trooper-blue', actions={'attack'}, text='The trooper may attack at once.'},
        {kind='threat', amount={threatLevel=1}, text='The Imperial player gains threat equal to the threat level.'},
      })},
    {id='squad-green', when={on='tokenRevealed', match={colour='green'}},
      text='The green token: a Rebel Trooper, a free move or attack for the active hero, and a Probe Droid.',
      effects=squad('green', {
        {kind='replaceToken', token='token-green', with='trooper-green', text='A Rebel Trooper takes the token\'s place.'},
        {kind='interrupt', figure='active-hero', actions={'move', 'attack'}, pick=1, text='The active hero, if there is one, may move or attack at once.'},
        {kind='deploy', group='probeDroid', to=greens, text='The reserved Probe Droid deploys at a green point.'},
      })},
    {id='squad-yellow', when={on='tokenRevealed', match={colour='yellow'}},
      text='The yellow token: the traitor, an Imperial Officer, steps out instead of a trooper.',
      effects=squad('yellow', {
        {kind='removeToken', token='token-yellow'},
        {kind='deploy', group='officerElite', to={near='token-yellow'}, text='The reserved elite Imperial Officer takes the token\'s place.'},
        {kind='interrupt', figure='officerElite', actions={'move', 'attack'}, text='The officer may move once and attack once at once.'},
      })},
    {id='imperial-reveal', repeating=true, limit=4,
      when={on='endOfRound', fromRound=4, ['if']={any={
        {['not']={tokenRevealed='token-red'}}, {['not']={tokenRevealed='token-blue'}},
        {['not']={tokenRevealed='token-green'}}, {['not']={tokenRevealed='token-yellow'}}}}},
      text='From the end of round 4, while any token is face down, the Imperial player reveals one.',
      effects={{kind='instruction', text='The Imperial player picks a face-down mission token and reveals it. Report it as revealed by the Imperial player.'}}},
    {id='revealed-under-fire', repeating=true, limit=3,
      when={on='tokenRevealed', match={by='imperial', colour={'red', 'blue', 'green'}}},
      text='A Rebel Trooper revealed by the Imperial player comes out hurt and stunned.',
      effects={
        {kind='damage', amount={threatLevel=1}, target='revealed-trooper', text='The new trooper suffers damage equal to the threat level.'},
        {kind='condition', condition='stunned', target='revealed-trooper'},
      }},
  },

  endings = {
    {id='reunion', winner='rebel', when={on='escaped', match={unit='rebelTrooper'}, count=2},
      text='Two Rebel Troopers escape: the Rebels win.',
      effects={{kind='rewardCard', card='Fearless Leader', hero='gideon'}, {kind='ally', ally='rebelTrooper'}}},
    {id='comrades-lost', winner='imperial',
      when={any={{on='defeated', match={unit='rebelTrooper'}, count=2}, {on='heroesWounded'}}},
      text='Two Rebel Troopers are defeated, or every hero is wounded: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'The heroes land under fire near a forest meeting point where Gideon\'s old squad should be hiding, but only Imperial patrols are in sight.',
    rebelWin = 'The squad is reunited. After some awkward apologies the drinks flow, and the heroes hear more of Gideon\'s past than they wanted.',
    imperialWin = 'Gideon grieves for his lost comrades and says nothing on the long flight back.',
  },
}
