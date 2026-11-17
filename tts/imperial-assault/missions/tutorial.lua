-- The Tutorial, the Learn to Play's first mission, in Buddy's mission format (missions/FORMAT.md). The Imperial Assault 3D
-- mod keeps its card in the Core story deck beside Aftermath (the mod's Notebook says so; its author made the card by
-- renaming a copy of another). It is not part of the Core campaign log: the campaign lists it as a practice mission
-- (IACampaigns.core.practice), for the mission picker and a guided first game.
--
-- Drafted on 17 November 2026 from The User's copy of the Learn to Play (Tutorial, Tutorial Setup, Ending a Mission and
-- the tutorial notes in Additional Core Rules). The FAQ has no entry for it. In our own words: numbers, ids and squares
-- only, no wording from the book. Squares are on the mission's grid, maps/tutorial.lua (the guide's diagram turned half
-- round, as the mod lays it out).
IAMissions = IAMissions or {}
IAMissions.tutorial = {
  id = 'tutorial', name = 'Tutorial', campaign = 'core', kind = 'practice mission',
  trust = 'drafted', sure = 'high',
  source = 'Learn to Play (The User\'s copy): Tutorial, Tutorial Setup, Ending a Mission and the tutorial notes, read 17 November 2026; no FAQ entry',

  -- How the Tutorial is played, for whoever starts it (IARunner.new, IAMatch.new). FORMAT GAP: the format has no field
  -- for the heroes a mission allows, for one activation token whatever the party, or for leaving out Legendary and
  -- Heroic; `play` is ours, and the caller passes activations and partyRewards on.
  play = {heroes={'fenn', 'diala', 'gaarkhan', 'jyn'}, activations=1, partyRewards=false, practice=true},

  map = {
    grid = 'tutorial', -- IAMap.maps.tutorial
    areas = {'probe-start', 'eweb-start'},
    objects = {
      {id='terminal-1', kind='terminal', at='10,10'},
      {id='terminal-2', kind='terminal', at='3,13'},
      {id='crate', kind='crate', at='7,13'},
      {id='door-west', kind='door', at={'3,5 S', '4,5 S'}},
      {id='door-east', kind='door', at={'9,7 S', '10,7 S'}},
    },
    points = {},
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 0,        -- threat is not used in the Tutorial (and the no-threat rule holds it at nothing)
    heroes = 'marked',      -- each hero starts on its own square (heroStarts); there is no entrance
    heroStarts = {fenn='10,8', gaarkhan='9,9', jyn='4,9', diala='3,8'},
    initial = {'stormtrooper', 'officer'},
    reserved = {'probeDroidElite', 'eweb'}, -- placed at setup only for a bigger party (setup effects)
    open = 0,
    positions = {           -- where the diagram shows them
      stormtrooper = {'6,2', '5,2', '6,1'},
      officer = {'3,2'},
    },
    -- With fewer than three heroes the Empire leaves out the Probe Droid, and with fewer than four the E-Web Engineer.
    effects = {
      {kind='deploy', group='probeDroidElite', to={area='probe-start'}, ['if']={counter='party', atLeast=3},
        text='With three or four heroes, the elite Probe Droid stands at its square.'},
      {kind='deploy', group='eweb', to={area='eweb-start'}, ['if']={counter='party', atLeast=4},
        text='With four heroes, the E-Web Engineer stands at its square.'},
    },
  },

  counters = {party={heroes=1}},  -- the number of heroes playing

  rules = {
    {id='tutorial-heroes',
      text='Each player plays one of Fenn, Diala, Gaarkhan and Jyn (a player alone plays two), with only the weapon from the hero\'s class deck. Each hero has one activation token; there is no Legendary or Heroic.'},
    {id='no-threat', kind='threatCap',
      text='Threat is not used: the Empire gains none and deploys nothing more.'},
    {id='no-conditions', kind='immune', figure='any',
      text='Abilities that give conditions are ignored in the Tutorial.'},
    {id='terminals', kind='interact', target='terminal', by='imperial',
      text='An Imperial figure may interact with a terminal.'},
  },

  events = {},

  endings = {
    {id='imperials-defeated', winner='rebel', when={on='allDefeated', match={side='imperial'}},
      text='Every Imperial figure is defeated: the Rebels win.'},
    {id='terminal-reached', winner='imperial', when={on='interacted', match={kind='terminal', side='imperial'}},
      text='An Imperial figure interacts with a terminal: the Empire wins.'},
    {id='hero-defeated', winner='imperial', when={on='heroWounded'},
      text='A hero is defeated: the Empire wins.'},
  },

  rewards = {},  -- a practice mission: nothing carries over

  story = {
    intro = 'A first taste of the war: the heroes hold two rooms of an outpost while an Imperial patrol comes for the terminals inside.',
    rebelWin = 'The patrol is wiped out to the last trooper, and the outpost stays in Rebel hands.',
    imperialWin = 'The Empire breaks through, and the heroes fall back to learn from it.',
  },
}
