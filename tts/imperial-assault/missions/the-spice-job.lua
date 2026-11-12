-- The Spice Job, a green side mission of the Core Set campaign, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 14), with the
-- reading notes in the library (TTS Buddy/mission-reads/the-spice-job.md). The FAQ has no correction for this mission;
-- its general ruling that a one-off deployment to a point does not make that point active is applied to the yellow
-- point. In our own words: numbers, ids and squares only, no wording from the book. Squares are on the mission's grid,
-- maps/the-spice-job.lua.
IAMissions = IAMissions or {}
local HIDDEN = {'keycard', 'decoy-1', 'decoy-2'}
local function response(text)
  return {kind='choose', by='imperial', text=text, options={
    {id='threat', text='Gain threat equal to the threat level.', effects={{kind='threat', amount={threatLevel=1}}}},
    {id='attack', text='An Imperial figure interrupts to attack.',
      effects={{kind='interrupt', actions={'attack'}, figure='any Imperial figure'}}},
  }}
end

IAMissions['the-spice-job'] = {
  id = 'the-spice-job', name = 'The Spice Job', campaign = 'core', kind = 'side mission', deck = 'green', page = 14,
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide page 14 (The User\'s copy), read 12 November 2026; FAQ checked (no errata for this mission)',

  map = {
    grid = 'the-spice-job', -- IAMap.maps['the-spice-job']
    areas = {'spice-room'},
    objects = {
      {id='spice-north', kind='door', at={'1,6 S', '2,6 S'}, locked='all', leadsTo='spice-room'},
      {id='spice-east', kind='door', at={'4,9 E', '4,10 E'}, locked='all', leadsTo='spice-room'},
      {id='crate-1', kind='crate', at='5,2'}, {id='crate-2', kind='crate', at='13,5'},
      {id='crate-3', kind='crate', at='3,9'}, {id='crate-4', kind='crate', at='7,11'},
    },
    points = {
      {id='entrance', kind='entrance', at='11,1'},
      {id='green-1', kind='deployment', colour='green', at='4,2'},
      {id='green-2', kind='deployment', colour='green', at='12,2'},
      {id='green-3', kind='deployment', colour='green', at='8,11'},
      {id='yellow', kind='deployment', colour='yellow', at='1,9', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,        -- the first side mission slot's; Buddy passes the campaign's own (IAMission.new opts.threatLevel)
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    initial = {'nexuElite', 'probeDroid', 'trandoshanElite'},
    reserved = {'eweb'},
    open = 3,
    positions = {           -- where the mission map shows the initial groups
      nexuElite = {'8,3'},  -- the anchor square; the map's round portrait covers 8,3 to 9,4
      probeDroid = {'7,5'},
      trandoshanElite = {'5,7', '7,10'},
    },
  },

  flags = {heroesWounded=false, chewbaccaDefeated=false},

  tokens = {
    -- Neutral tokens the Imperial player hides under figures at setup: the keycard and two decoys. Not on the map.
    {id='keycard', kind='hidden', colour='yellow', side='neutral', facedown=true},
    {id='decoy-1', kind='hidden', colour='red', side='neutral', facedown=true},
    {id='decoy-2', kind='hidden', colour='red', side='neutral', facedown=true},
    -- Imperial mission tokens: the spice barrels
    {id='spice-red-1', kind='spice', colour='red', side='imperial', at='2,4'},
    {id='spice-red-2', kind='spice', colour='red', side='imperial', at='1,5'},
    {id='spice-yellow-1', kind='spice', colour='yellow', side='imperial', at='3,7'},
    {id='spice-yellow-2', kind='spice', colour='yellow', side='imperial', at='4,8'},
    {id='spice-blue-1', kind='spice', colour='blue', side='imperial', at='2,10'},
    {id='spice-blue-2', kind='spice', colour='blue', side='imperial', at='3,10'},
  },

  figures = {
    -- FORMAT GAP: a mission figure has no starting square in the format; `at` is ours, read from the map, unchecked.
    {id='chewbacca', name='Chewbacca', unit='chewbacca', side='rebel', at='10,1',
      text='Chewbacca (Loyal Wookiee) starts beside the entrance and fights for the heroes as a free ally.'},
  },

  rules = {
    {id='chewbacca-ally', kind='ally', figure='chewbacca', cost=0,
      text='The heroes control Chewbacca as an ally and pay no threat for him.'},
    -- FORMAT GAP: tokens that start under figures, placed in secret by the Imperial player at setup, have no field in
    -- the format (no holder for a token, no setup choice). `holders` is ours and unchecked; Buddy settles it at setup.
    {id='hidden-tokens', kind='carry', tokens=HIDDEN, by='imperial', holders={'trandoshanElite', 'trandoshanElite', 'probeDroid'},
      dropOnDefeat=true, facedown=true,
      text='The keycard and two decoys start in secret under both Trandoshan Hunters and the Probe Droid, one each. When one of them is defeated, its token goes face down in its square.'},
    {id='retrieve-tokens', kind='interact', target=HIDDEN, by='rebel', reveal=true,
      text='A Rebel figure may interact with a dropped token to turn it over and take it.'},
    -- FORMAT GAP: `locked.except` names a figure; it cannot say "whichever Rebel figure carries the keycard".
    -- `exceptCarrier` is ours and unchecked; Buddy lifts the lock for the keycard's carrier.
    {id='doors-locked', kind='locked', to='all', doors='all', exceptCarrier='keycard',
      allow={['spice-north']=false, ['spice-east']=false},
      text='Both doors are locked. A Rebel figure carrying the keycard may open them.'},
    {id='claim-spice', kind='interact', target='spice', by={'healthy hero', 'chewbacca'},
      test={attributes={'strength'}, successes=1},
      text='A healthy hero, or Chewbacca, may interact with a spice barrel and test Strength to claim it. Wounded heroes may not.'},
  },

  events = {
    {id='defend-the-spice', when={on='tokenTaken', match={token='keycard'}},
      text='The first time a Rebel figure takes the keycard, it is shown and the Imperial player picks a response.',
      effects={{kind='revealToken', token='keycard'}, response('The Imperial player picks one.')}},
    {id='the-back-room', when={any={{on='doorOpened', door='spice-north'}, {on='doorOpened', door='spice-east'}}},
      text='The first time a door to the Spice Room opens, the E-Web Engineer deploys at the yellow point and the Imperial player picks a response.',
      effects={
        -- FAQ: a mission deploying to a point does not make it active, so the yellow point stays closed.
        {kind='deploy', group='eweb', to={point='yellow'}, text='The reserved E-Web Engineer deploys at the yellow point.'},
        response('The Imperial player picks one.'),
      }},
    {id='heroes-down', when={on='heroesWounded'},
      text='Every hero is wounded; the Empire still needs Chewbacca defeated.',
      effects={{kind='setFlag', flag='heroesWounded'}}},
    {id='chewbacca-down', when={on='defeated', match={named='chewbacca'}},
      text='Chewbacca is defeated; the Empire still needs every hero wounded.',
      effects={{kind='setFlag', flag='chewbaccaDefeated'}}},
  },

  endings = {
    {id='spice-claimed', winner='rebel', when={on='tokenTaken', match={kind='spice'}, count=6},
      text='All six spice barrels are claimed: the Rebels win.',
      effects={{kind='ally', ally='chewbacca', text='The heroes gain Chewbacca (Loyal Wookiee) as an ally.'}}},
    {id='held', winner='imperial',
      when={any={{on='endOfRound', round=5}, {state={all={{flag='heroesWounded'}, {flag='chewbaccaDefeated'}}}}}},
      text='Round 5 ends, or every hero is wounded and Chewbacca is defeated: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  -- Given whichever side wins.
  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'The heroes join Chewbacca to steal a Hutt\'s spice from a guarded storehouse. Chewbacca deals with the guard at the door in his own way and leads them in; the barrels lie behind locked doors.',
    rebelWin = 'The heroes haul out every barrel. Chewbacca is grateful and promises to come when they need him.',
    imperialWin = 'The guards hold too well, and the heroes leave with little. The Hutt will be wary for a while, but not for long.',
  },
}
