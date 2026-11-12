-- Fly Solo, a Core Set campaign story mission, in Buddy's mission format (missions/FORMAT.md).
-- Checked on 12 November 2026 against the mission entry in The User's copy of the Core Campaign Guide (pages 30 and
-- 31). The FAQ has no correction for this mission. In our own words: numbers, ids and squares only, no wording from
-- the book. Squares are on the mission's grid, maps/fly-solo.lua.
--
-- The mission moves on by one of two routes: the heroes open the Back Room door (Strange Patrons), or round 3 ends with
-- it still shut (Daring Escape). Either one deploys Han Solo and then resolves Time to Run. Unlike most missions, no
-- ending for all heroes wounded is printed: only Han's escape or defeat ends it.
IAMissions = IAMissions or {}
IAMissions['fly-solo'] = {
  id = 'fly-solo', name = 'Fly Solo', campaign = 'core', kind = 'story mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide pages 30 and 31 (The User\'s copy), checked 12 November 2026',

  map = {
    grid = 'fly-solo',
    areas = {'back-room', 'storage-closet'},
    objects = {
      {id='back-room-door', kind='door', at={'4,14 E', '4,15 E'}, leadsTo='back-room', locked='all'},
      {id='bar-door', kind='door', at={'5,10 E', '5,11 E'}},
      {id='crate-1', kind='crate', at='6,4'}, {id='crate-2', kind='crate', at='4,9'},
      {id='crate-3', kind='crate', at='8,11'}, {id='crate-4', kind='crate', at='9,15'},
    },
    points = {
      {id='entrance', kind='entrance', at='5,7'},
      {id='green-1', kind='deployment', colour='green', at='2,1'},
      {id='green-2', kind='deployment', colour='green', at='11,1'},
      {id='blue', kind='deployment', colour='blue', at='2,14'},   -- used only by Daring Escape, for Han
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- the default for testing; a campaign reads it from the log
    heroes = 'entrance',
    initial = {'probeDroid', 'stormtrooper', 'stormtrooper', 'trandoshan'},   -- two Stormtrooper groups
    reserved = {'ig88', 'officerElite', 'stormtrooperElite'},
    open = 2,
    allies = {barred={'han'}},   -- the heroes cannot bring Han Solo
    positions = {          -- where the mission map shows the initial groups
      probeDroid = {'9,4'},
      stormtrooper = {{'3,2', '1,3', '3,5'}, {'9,7', '7,9', '8,9'}},   -- west and east threes (which three form a group is not printed)
      trandoshan = {'2,10', '4,11'},
    },
  },

  figures = {
    {id='han', name='Han Solo', unit='han', side='rebel',
      text='Deployed by Strange Patrons or Daring Escape; from Time to Run on, a Rebel ally the heroes control, using his ally Deployment card.'},
  },

  rules = {
    {id='back-room-locked', kind='locked', to='all', doors={'back-room-door'}, allow={['back-room-door']=false},
      text='The door to the Back Room is locked.'},
    {id='open-back-room', kind='interact', target='back-room-door', by='hero', test={attributes={'strength'}, successes=1},
      text='A hero may interact with the Back Room door and pass a Strength test to open it.'},
    {id='han-ally', kind='ally', figure='han', active=false, text='The heroes control Han Solo as an ally.'},
    {id='han-escape', kind='escape', via='entrance', by='han', active=false,
      text='Han Solo may escape through the entrance, which ends the mission.'},
  },

  events = {
    {id='strange-patrons', when={on='doorOpened', door='back-room-door', ['if']={notFired='daring-escape'}},
      text='When a hero opens the Back Room door, the reserved Elite Stormtroopers and Elite Officer deploy in the Back Room and Han Solo in the Storage Closet, all with exhausted cards; then Time to Run.',
      effects={
        {kind='deploy', group='stormtrooperElite', to={area='back-room'}, exhausted=true},
        {kind='deploy', group='officerElite', to={area='back-room'}, exhausted=true},
        {kind='deploy', figure='han', to={area='storage-closet'}, exhausted=true},
        {kind='trigger', event='time-to-run'},
      }},
    {id='daring-escape', when={on='endOfRound', round=3, ['if']={notFired='strange-patrons'}},
      text='At the end of round 3, if the Back Room door is still shut, it opens without Strange Patrons: the Elite Stormtroopers deploy in the Back Room with 2 damage each, Han Solo at the blue point with 4 damage, and the Imperial player gains 4 threat; then Time to Run.',
      effects={
        {kind='openDoor', door='back-room-door'},
        -- The two routes are exclusive; this second deploy of the same reserved group says so with again.
        {kind='deploy', group='stormtrooperElite', to={area='back-room'}, damage=2, again=true},
        {kind='deploy', figure='han', to={point='blue'}, damage=4},
        {kind='threat', amount=4},
        {kind='trigger', event='time-to-run'},
      }},
    {id='time-to-run', when={on='deployed', match={named='han'}},
      text='After Han Solo deploys, IG-88 deploys at the entrance and Han becomes a Rebel ally who may escape at the entrance; the Imperial player then picks one response.',
      effects={
        {kind='deploy', group='ig88', to={entrance=true}},
        {kind='enableRule', rule='han-ally'}, {kind='enableRule', rule='han-escape'},
        {kind='choose', by='imperial', options={
          {id='ig88-moves', text='IG-88 performs a move.', effects={{kind='interrupt', figure='ig88', actions={'move'}}}},
          {id='threat', text='Gain 4 threat.', effects={{kind='threat', amount=4}}},
        }},
        {kind='revealEnding', ending='han-escapes'}, {kind='revealEnding', ending='han-defeated'}}},
  },

  endings = {
    {id='han-escapes', hidden=true, winner='rebel', when={on='escaped', match={named='han'}},
      text='Han Solo escapes through the entrance: the Rebels win.',
      effects={{kind='missionCard', card='Incoming'}, {kind='xp', heroes=1}}},
    {id='han-defeated', hidden=true, winner='imperial', when={on='defeated', match={named='han'}},
      text='Han Solo is defeated: the Empire wins.',
      effects={{kind='missionCard', card='Drawn In'}, {kind='xp', imperial=1}}},
  },

  -- Given whichever side wins; the last two depend on whether Daring Escape happened.
  rewards = {
    {kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1},
    {kind='credits', perHero=100, ['if']={notFired='daring-escape'}},
    {kind='influence', amount=1, ['if']={fired='daring-escape'}},
  },

  story = {
    intro = 'Han Solo has gone quiet while chasing leads on the Imperial weapon, and his trail ends at a cantina crawling with troops.',
    rebelWin = 'The heroes get Han back to his ship, and he hands over everything he found about the weapon.',
    imperialWin = 'Han is cut off and wounded, but he throws the heroes a data cube before they are driven back.',
  },
}
