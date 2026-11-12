-- Incoming, a Core Set campaign story mission, in Buddy's mission format (missions/FORMAT.md).
-- Checked on 12 November 2026 against the mission entry in The User's copy of the Core Campaign Guide (pages 32 and
-- 33). The FAQ has no correction for this mission. In our own words: numbers, ids and squares only, no wording from
-- the book. Squares are on the mission's grid, maps/incoming.lua.
--
-- Reading: once a Rebel figure first enters the Corridor, the Imperial player bombards the structure at once and at
-- the end of every round from then on, the round of entry included (the briefing says each round; the event summary
-- says the rounds following, which we read as the same thing).

-- Bombarding the structure, as Bombardment, the end of each round, Schematics and Hidden Passage all do it.
local function bombard(why)
  return {
    {kind='addCounter', counter='bombardments', by=1},
    -- Where the rubble goes, and damage or Stun for each figure, are the Imperial player's choices at the table.
    {kind='instruction', text=why..': place 1 rubble token (an Imperial mission token) on any interior space in line of sight of an Imperial figure; each figure of any side within 3 spaces of it suffers 2 damage or becomes Stunned, as the Imperial player picks.'},
  }
end
local function also(list, more) for _,e in ipairs(more) do list[#list+1] = e end return list end

IAMissions = IAMissions or {}
IAMissions.incoming = {
  id = 'incoming', name = 'Incoming', campaign = 'core', kind = 'story mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide pages 32 and 33 (The User\'s copy), checked 12 November 2026',

  map = {
    grid = 'incoming',
    areas = {'corridor'},
    objects = {
      -- Face down at setup: two are yellow and two are other colours, shuffled at random (setup.special).
      {id='terminal-1', kind='terminal', at='2,3', facedown=true},
      {id='terminal-2', kind='terminal', at='10,4', facedown=true},
      {id='terminal-3', kind='terminal', at='3,10', facedown=true},
      {id='terminal-4', kind='terminal', at='8,10', facedown=true},
      {id='crate-1', kind='crate', at='10,2'}, {id='crate-2', kind='crate', at='1,5'},
      {id='crate-3', kind='crate', at='11,9'}, {id='crate-4', kind='crate', at='2,12'},
    },
    points = {
      {id='entrance', kind='entrance', at='6,17'},
      {id='green-1', kind='deployment', colour='green', at='3,17'},
      {id='green-2', kind='deployment', colour='green', at='8,18'},
      {id='red', kind='deployment', colour='red', at='6,6'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- the default for testing; a campaign reads it from the log
    heroes = 'entrance',
    initial = {'stormtrooper', 'trandoshan'},
    reserved = {'officer', 'officerElite', 'stormtrooperElite'},
    open = 2,
    positions = {          -- where the mission map shows the initial groups
      stormtrooper = {'6,12', '9,13', '7,14'},
      trandoshan = {'3,13', '1,14'},
    },
    -- The terminals' colours are dealt at random, face down (setup.deal with colours).
    deal = {{tokens={'terminal-1', 'terminal-2', 'terminal-3', 'terminal-4'}, colours={'yellow', 'yellow', 'other', 'other'}, random=true}},
    special = 'Take 2 yellow terminals and 2 terminals of other colours, shuffle them and place one face down on each terminal space. Set aside 8 Imperial mission tokens (rubble) and 1 neutral mission token (the blast door).',
    terminalColours = {'yellow', 'yellow', 'other', 'other'},
  },

  counters = {bombardments=0},
  tokens = {
    {id='blast-door', kind='blast-door', colour='neutral', side='neutral'},   -- set aside until Hidden Passage
    {id='rubble-1', kind='rubble', side='imperial'}, {id='rubble-2', kind='rubble', side='imperial'},
    {id='rubble-3', kind='rubble', side='imperial'}, {id='rubble-4', kind='rubble', side='imperial'},
    {id='rubble-5', kind='rubble', side='imperial'}, {id='rubble-6', kind='rubble', side='imperial'},
    {id='rubble-7', kind='rubble', side='imperial'}, {id='rubble-8', kind='rubble', side='imperial'},
  },

  rules = {
    {id='reveal-terminals', kind='interact', target='terminal', by='hero', test={attributes={'tech', 'insight'}, successes=3, modifier=-1},
      text='A hero may interact with a terminal and pass a 3-success Tech or Insight test to turn it face up; with an Imperial figure within 2 spaces of that hero, the result has 1 success fewer.'},
    {id='rubble-terrain', kind='terrain', tokens='rubble', as='difficult', active=false,
      text='Imperial mission tokens are rubble, which is difficult terrain.'},
    {id='rubble-deployment', kind='terrain', tokens='rubble', as='deployment', where='next to the map edge', active=false,
      text='Rubble next to the outside edge of the map counts as an active deployment point.'},
    {id='blast-door', kind='interact', target='blast-door', by='hero', test={attributes={'strength'}, successes=3}, active=false,
      text='A hero may interact with the blast door and pass a 3-success Strength test to open the passage, which ends the mission.'},
  },

  events = {
    {id='bombardment', when={on='entered', match={area='corridor', side='rebel'}},
      text='The first time a Rebel figure enters the Corridor, rubble starts to fall and the Imperial player bombards the structure.',
      effects=also({{kind='enableRule', rule='rubble-terrain'}, {kind='enableRule', rule='rubble-deployment'}},
        bombard('Bombardment'))},
    {id='shelling', when={on='endOfRound', ['if']={fired='bombardment'}}, repeating=true,
      text='At the end of each round once Bombardment has happened, the Imperial player bombards the structure.',
      effects=bombard('End of round')},
    {id='pursuit', when={on='endOfRound', ['if']={fired='bombardment'}},
      text='At the end of the round in which a Rebel figure first enters the Corridor, the reserved groups deploy.',
      effects={
        -- Where is not printed: an ordinary deployment, at an active deployment point of the Imperial player's choosing
        -- (rubble on the map edge counts as one too).
        {kind='deploy', group='stormtrooperElite', to={points={'green-1', 'green-2', 'red'}, choice='imperial'}},
        {kind='deploy', group='officerElite', to={points={'green-1', 'green-2', 'red'}, choice='imperial'}},
        {kind='deploy', group='officer', to={points={'green-1', 'green-2', 'red'}, choice='imperial'}},
      }},
    {id='schematics', when={on='tokenRevealed', match={kind='terminal', colour='yellow'}, count=1},
      text='When the first yellow terminal is turned face up, the Imperial player bombards the structure.',
      effects=bombard('Schematics')},
    {id='hidden-passage', when={on='tokenRevealed', match={kind='terminal', colour='yellow'}, count=2},
      text='When the second yellow terminal is turned face up, the blast door goes on the red point and the Imperial player bombards the structure.',
      effects=also({{kind='placeToken', token='blast-door', at='6,6'}, {kind='enableRule', rule='blast-door'}, {kind='revealEnding', ending='passage-opened'}},
        bombard('Hidden Passage'))},
  },

  endings = {
    {id='passage-opened', hidden=true, winner='rebel', when={on='interacted', match={target='blast-door', result='pass'}},
      text='A hero opens the blast door: the Rebels win.',
      effects={
        {kind='missionCard', card='Chain of Command'}, {kind='xp', heroes=1},
        -- The additional reward that depends on speed: by the end of round 5, or not.
        {kind='credits', perHero=100, ['if']={roundAtMost=5}},
        {kind='influence', amount=1, ['if']={roundAtLeast=6}},
      }},
    {id='outlasted', winner='imperial', when={any={{on='endOfRound', round=7}, {on='heroesWounded'}}},
      text='Round 7 ends, or every hero is wounded: the Empire wins, and Captured is played next.',
      effects={
        {kind='missionCard', card='The Source'}, {kind='xp', imperial=1}, {kind='forcedMission', mission='captured'},
        {kind='influence', amount=1},   -- the passage was not opened by the end of round 5
      }},
  },

  -- Given whichever side wins. The speed-dependent extra sits in the endings: an ending's id does not count as fired.
  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Fleeing Imperial troops through a forest, the heroes reach a ruined listening post said to hide a way into escape tunnels.',
    rebelWin = 'The heroes force the blast door open and slip into the tunnels as the building comes down, though the schematics are lost.',
    imperialWin = 'Shelled and surrounded, the heroes fight their way outside, only to find an army waiting and no choice but to surrender.',
  },
}
