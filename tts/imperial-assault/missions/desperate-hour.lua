-- Desperate Hour, the Core Set campaign's finale after an Imperial win, in Buddy's mission format (missions/FORMAT.md).
-- Checked on 12 November 2026 against the mission entry in The User's copy of the Core Campaign Guide (pages 42 and
-- 43); the FAQ prints no correction for it. In our own words: numbers, ids and squares only, no wording from the book.
-- Squares are on the mission's grid, maps/desperate-hour.lua.
--
-- General Weiss is defeated twice: the first defeat brings Respite (the AT-ST changes sides), and Weiss comes back at
-- The Bitter End with 10 more health; the second defeat wins the campaign for the Rebels.
IAMissions = IAMissions or {}
local LOCKED = {['warehouse-west']=false, ['warehouse-inner']=false, ['hangar-west']=false, ['hangar-south']=false}
local HANGAR_DOORS = {'hangar-west', 'hangar-south'}

local hangarOpens = {}
for _,door in ipairs(HANGAR_DOORS) do -- opened (after Respite, say) or destroyed by attacks
  hangarOpens[#hangarOpens+1] = {on='doorOpened', door=door}
  hangarOpens[#hangarOpens+1] = {on='destroyed', match={object=door}}
end

IAMissions['desperate-hour'] = {
  id = 'desperate-hour', name = 'Desperate Hour', campaign = 'core', kind = 'finale',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide pages 42 and 43 (The User\'s copy), read 12 November 2026; no FAQ entry',

  map = {
    grid = 'desperate-hour',
    areas = {'canyon', 'clearing', 'warehouse', 'hangar'},
    objects = {
      {id='warehouse-west', kind='door', at={'9,10 E', '9,11 E'}, locked='all', leadsTo='warehouse'},
      {id='warehouse-inner', kind='door', at={'13,6 E', '13,7 E'}, locked='all'},
      {id='hangar-west', kind='door', at={'11,12 E', '11,13 E'}, locked='all', leadsTo='hangar'},
      {id='hangar-south', kind='door', at={'14,15 S', '15,15 S'}, locked='all', leadsTo='hangar'},
      {id='crate-1', kind='crate', at='2,9'}, {id='crate-2', kind='crate', at='6,5'},
      {id='crate-3', kind='crate', at='12,9'}, {id='crate-4', kind='crate', at='14,19'},
    },
    points = {
      {id='entrance', kind='entrance', at='9,17'},
      {id='green-1', kind='deployment', colour='green', at='9,12'},
      {id='green-2', kind='deployment', colour='green', at='16,19'},
      {id='yellow', kind='deployment', colour='yellow', at='17,12', active=false}, -- used once each for Weiss and the AT-ST
      {id='red-1', kind='deployment', colour='red', at='1,8', active=false},
      {id='red-2', kind='deployment', colour='red', at='8,4', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- the default for testing; in play it comes from the campaign log
    heroes = 'entrance',
    initial = {'royalGuard', 'stormtrooperElite'},
    reserved = {'atst', 'ewebElite', 'weiss', 'officerElite', 'royalGuardElite', 'stormtrooper', 'trandoshanElite'},
    open = 4,
    positions = {
      royalGuard = {'10,13', '11,13'},
      stormtrooperElite = {'15,16', '13,17', '15,18'},
    },
  },

  rules = {
    {id='doors-locked', kind='locked', to='all', doors='all', allow=LOCKED,
      text='Every door is locked.'},
    {id='attack-hangar-doors', kind='attackable', target=HANGAR_DOORS, by='rebel', health=6, defence={},
      text='A Rebel figure may attack either door to the Hangar: 6 health, no defence dice.'},
    {id='massive-indoors',
      text='A Massive figure may move through and occupy interior spaces.'},
    -- The AT-ST, from Respite on.
    {id='atst-ally', kind='ally', figure='atst', cost=0, active=false,
      text='The AT-ST is a Rebel figure; the heroes control it as an ally.'},
    {id='atst-arsenal', kind='modify', figure='atst', active=false, abilities={{id='epic-arsenal', from='weiss'}},
      text='The AT-ST gains General Weiss\'s Epic Arsenal ability.'},
    {id='atst-acts-after-heroes', kind='actsAfter', figure='atst', after='hero', actions=1, active=false,
      text='The AT-ST does not activate as normal: it performs 1 action after each hero\'s activation.'},
    -- From The Bitter End on.
    {id='attack-doors', kind='attackable', target='door', by='any', health=10, defence={'black', 'black'}, active=false,
      text='Any figure may attack a door: 10 health, two black defence dice.'},
    {id='weiss-health', kind='modify', figure='weiss', mods={health=10}, active=false,
      text='General Weiss has 10 more health.'},
    {id='weiss-acts-after-imperials', kind='actsAfter', figure='weiss', after='imperial-group', actions=1, active=false,
      text='General Weiss does not activate as normal: he performs 1 action after each Imperial group\'s activation.'},
  },

  events = {
    {id='not-so-fast', when={any=hangarOpens},
      text='The first time a door to the Hangar opens: General Weiss takes the field in his walker, and the mission now moves on when he is defeated.',
      effects={
        {kind='deploy', group='weiss', to={point='yellow'}, text='General Weiss deploys at the yellow point.'},
      }},
    {id='respite', when={on='defeated', match={unit='weiss'}, count=1, ['if']={fired='not-so-fast'}},
      text='General Weiss is defeated: the heroes take over a second walker, every door opens and Imperial reserves arrive.',
      effects={
        {kind='deploy', group='atst', to={point='yellow'}, text='The reserved AT-ST deploys at the yellow point.'},
        {kind='openAllDoors'},
        {kind='deploy', group='officerElite', to={points={'green-1', 'green-2'}, choice='imperial'},
          text='The reserved Elite Imperial Officer deploys at an active deployment point.'},
        {kind='deploy', group='stormtrooper', to={points={'green-1', 'green-2'}, choice='imperial'},
          text='The reserved Stormtroopers deploy at an active deployment point.'},
        {kind='deploy', group='royalGuardElite', to={points={'green-1', 'green-2'}, choice='imperial'},
          text='The reserved Elite Royal Guards deploy at an active deployment point.'},
        {kind='switchSide', to='rebel', group='atst', controller='heroes', text='The AT-ST becomes a Rebel figure the heroes control.'},
        {kind='enableRule', rule='atst-ally'}, {kind='enableRule', rule='atst-arsenal'},
        {kind='enableRule', rule='atst-acts-after-heroes'},
      }},
    {id='bitter-end', when={on='entered', match={area='clearing', side='rebel'}, ['if']={fired='respite'}},
      text='The first time a Rebel figure enters the Clearing: Weiss returns in a heavier walker, every door shuts again, and the mission now ends when he is defeated a second time.',
      effects={
        {kind='deploy', group='weiss', again=true, to={area='canyon'}, text='General Weiss deploys again, in the Canyon.'},
        {kind='deploy', group='ewebElite', to={points={'red-1', 'red-2'}, choice='imperial'},
          text='The reserved Elite E-Web Engineer deploys at a red point.'},
        {kind='deploy', group='trandoshanElite', to={points={'red-1', 'red-2'}, choice='imperial'},
          text='The reserved Elite Trandoshan Hunter deploys at a red point.'},
        {kind='closeAllDoors', locked='all', restore=true, text='Every door closes and locks, destroyed doors included.'},
        {kind='disableRule', rule='attack-hangar-doors'}, {kind='enableRule', rule='attack-doors'},
        {kind='enableRule', rule='weiss-health'}, {kind='enableRule', rule='weiss-acts-after-imperials'},
        {kind='activatePoint', point='red-1'}, {kind='activatePoint', point='red-2'},
        {kind='revealEnding', ending='weiss-defeated-twice'}}},
  },

  endings = {
    {id='weiss-defeated-twice', hidden=true, winner='rebel', when={on='defeated', match={unit='weiss'}, count=2, ['if']={fired='bitter-end'}},
      text='General Weiss is defeated a second time: the Rebels win the campaign.',
      effects={{kind='winCampaign', side='rebel'}}},
    {id='outlasted', winner='imperial', when={any={{on='endOfRound', round=8}, {on='heroesWounded'}}},
      text='Round 8 ends, or every hero is wounded: the Empire wins the campaign.',
      effects={{kind='winCampaign', side='imperial'}}},
  },

  rewards = {}, -- the finale prints none: the campaign is over

  story = {
    intro = 'Weiss\'s weapon project turns out to be a lure: the Rebel fleet is flying into an ambush unless the heroes get a warning out.',
    rebelWin = 'The heroes pull Weiss from his walker and warn the fleet just in time for it to escape.',
    imperialWin = 'The fleet is torn apart in the ambush, and Weiss lets the beaten heroes go, offering them work at his side.',
  },
}
