-- Generous Donations, a grey side mission of the Core campaign, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 18). In our
-- own words: numbers, ids and squares only, no wording from the book. Squares are on the mission's grid,
-- maps/generous-donations.lua.
--
-- A scored mission: nobody wins. The heroes upload a virus, then claim mission tokens from a supply of twelve, one for
-- each terminal still standing at the end of each round. The rewards scale with how many they claimed and how many
-- they left.
IAMissions = IAMissions or {}

local TERMINALS = {'terminal-pool', 'terminal-west', 'terminal-middle'}

local events = {
  {id='clear-the-area', when={on='doorOpened'},
    text='The first time any door opens, the points change over and two reserves arrive in the Command Room.',
    effects={
      {kind='activatePoint', point='red'},
      {kind='deactivatePoint', point='green-west'}, {kind='deactivatePoint', point='green-south'},
      {kind='deploy', group='ewebElite', to={area='command-room'}, text='The reserved elite E-Web Engineer deploys in the Command Room.'},
      {kind='deploy', group='royalGuard', to={area='command-room'}, text='The reserved Royal Guards deploy in the Command Room.'},
    }},
  {id='the-virus', when={on='interacted', match={target=TERMINALS, side='rebel', result='pass'}},
    text='When a Rebel figure uploads the virus at a terminal, the Empire hits back.',
    effects={
      {kind='setFlag', flag='virus'},
      {kind='deploy', group='atst', to={point='yellow'}, text='The reserved AT-ST deploys at the yellow point.'},
      {kind='deploy', group='stormtrooper', to={point='yellow'}, text='The reserved Stormtroopers deploy at the yellow point.'},
      {kind='threat', amount={threatLevel=1}},
      {kind='closeAllDoors', restore=true, text='Every door shuts, including any that were destroyed.'},
      {kind='enableRule', rule='door-no-block'},
      {kind='enableRule', rule='disable-terminal'},
    }},
  -- At the end of each round once the virus is in: one token for each terminal still on the map (three less those
  -- disabled), never more than the twelve in the supply; then threat rises by the threat level.
  {id='claim', repeating=true, when={on='endOfRound', ['if']={flag='virus'}},
    text='The heroes claim one mission token for each terminal still on the map, then threat rises.',
    effects={
      {kind='addCounter', counter='claimed', by={counter='disabled', of=3}},
      {kind='setCounter', counter='claimed', value=12, ['if']={counter='claimed', atLeast=13}},
      {kind='threat', amount={threatLevel=1}},
    }},
}
-- An Imperial figure disabling a terminal, once the virus is in: the terminal is discarded.
for _,id in ipairs(TERMINALS) do
  events[#events+1] = {id='disable-'..id, when={on='interacted', match={target=id, side='imperial'}, ['if']={flag='virus'}},
    text='An Imperial figure disables a terminal with no healthy Rebel figure within 2 spaces; it is discarded.',
    effects={{kind='removeToken', token=id}, {kind='addCounter', counter='disabled', by=1}}}
end

IAMissions['generous-donations'] = {
  id = 'generous-donations', name = 'Generous Donations', campaign = 'core', kind = 'side mission (grey)',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 18 (The User\'s copy), read 12 November 2026',
  scored = true,
  supply = 12,              -- neutral mission tokens set aside for the heroes to claim

  map = {
    grid = 'generous-donations',
    -- The Command Room is tile 23A, the south-west room, as the guide labels it. The pool room and the middle room join
    -- it through open seams; the three terminals are spread over all three.
    areas = {'command-room', 'pool-room', 'middle-room', 'closet'},
    objects = {
      {id='terminal-pool', kind='terminal', at='3,8'},
      {id='terminal-west', kind='terminal', at='2,13'},
      {id='terminal-middle', kind='terminal', at='5,11'},
      {id='pool-door', kind='door', at={'5,7 E', '5,8 E'}, locked='all'},
      {id='closet-door', kind='door', at={'9,11 S', '10,11 S'}, locked='all'},
      {id='crate-1', kind='crate', at='4,7'}, {id='crate-2', kind='crate', at='10,6'},
      {id='crate-3', kind='crate', at='16,10'}, {id='crate-4', kind='crate', at='2,14'},
    },
    points = {
      {id='entrance', kind='entrance', at='7,2'},
      {id='green-west', kind='deployment', colour='green', at='6,7'},
      {id='green-south', kind='deployment', colour='green', at='9,11'},
      {id='yellow', kind='deployment', colour='yellow', at='8,1'},
      {id='red', kind='deployment', colour='red', at='14,5', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- a default for tests; in a campaign the log's current threat level is used
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    initial = {'eweb', 'probeDroid', 'trandoshan'},
    reserved = {'atst', 'ewebElite', 'royalGuard', 'stormtrooper'},
    open = 4,
    positions = {
      eweb = {'7,10'},        -- the guide draws the E-Web over 7,10 and 8,10; it is a one-square figure
      probeDroid = {'12,4'},
      trandoshan = {'15,8', '14,10'},
    },
    special = 'Set twelve neutral mission tokens aside as a supply.',
  },

  counters = {claimed=0, disabled=0},
  flags = {virus=false},

  rules = {
    {id='doors-locked', kind='locked', to='all', doors='all', allow={['pool-door']=false, ['closet-door']=false},
      text='Every door is locked.'},
    {id='attack-doors', kind='attackable', target='door', by='any', health=5, defence={'black'},
      text='Any figure may attack a door: 5 health, one black defence die.'},
    {id='upload-virus', kind='interact', target='terminal', by='rebel', test={attributes={'tech'}, successes=1},
      text='A Rebel figure may interact with a terminal, testing Tech, to upload the virus.'},
    -- Switched on by The Virus.
    {id='door-no-block', kind='doorNoBlock', side='rebel', active=false,
      text='A door next to a Rebel figure does not block that figure\'s movement or line of sight.'},
    {id='disable-terminal', kind='interact', target='terminal', by='imperial', unless='a healthy Rebel figure within 2 spaces', active=false,
      text='While no healthy Rebel figure is within 2 spaces of a terminal, an Imperial figure may interact with it to disable it.'},
  },

  events = events,

  -- One way to end, with no winner: the end of round 8, twelve tokens claimed, every terminal disabled, or every hero
  -- wounded.
  endings = {
    {id='over', winner='none',
      when={any={{on='endOfRound', round=8}, {state={counter='claimed', atLeast=12}}, {state={counter='disabled', atLeast=3}},
        {on='heroesWounded'}}},
      text='Round 8 ends, the supply is claimed, every terminal is disabled, or every hero is wounded: the mission ends with no winner.',
      effects={}},
  },

  -- Given at the end: the usual rewards, then 100 credits a hero for every three tokens claimed (perHero is an
  -- amount, worked out with IAMission.amount), and 1 influence for every three of the twelve left unclaimed.
  rewards = {
    {kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1},
    {kind='credits', perHero={counter='claimed', per=3, times=100}, text='100 credits a hero for every three tokens claimed.'},
    {kind='influence', amount={counter='claimed', per=3, of=12}, text='1 influence for every three tokens left unclaimed.'},
  },

  story = {
    intro = 'The heroes plant a virus in an Imperial post\'s terminals that draws credits off for the Rebellion, then keep the terminals running as long as they can.',
    rebelWin = 'The virus runs, and credits flow quietly to the Rebellion.',
    imperialWin = 'The Empire roots out the virus and the flow of credits dries up.',
  },
}
