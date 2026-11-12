-- High Moon, a red side mission of the Core Set campaign, in Buddy's mission format (missions/FORMAT.md). Drafted on
-- 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 8) and the library's
-- reading notes (mission-reads\high-moon.md). The FAQ has no correction for this mission. In our own words: numbers,
-- ids and squares only, no wording from the book. Squares are on the mission's grid, maps/high-moon.lua.
IAMissions = IAMissions or {}
IAMissions['high-moon'] = {
  id = 'high-moon', name = 'High Moon', campaign = 'core', kind = 'side mission (red, Jyn Odan)',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide page 8 (The User\'s copy), read 12 November 2026; hero and reward checked on the side mission card',

  map = {
    grid = 'high-moon',  -- IAMap.maps['high-moon']; no IAMapPlacement for it yet
    areas = {'bar'},
    objects = {
      {id='bar-door', kind='door', at={'9,7 E', '9,8 E'}, locked='all', leadsTo='bar'},
      {id='crate-1', kind='crate', at='7,2'}, {id='crate-2', kind='crate', at='1,12'},
      {id='crate-3', kind='crate', at='7,11'}, {id='crate-4', kind='crate', at='11,10'},
    },
    points = {
      {id='entrance', kind='entrance', at='1,3'},
      {id='red-1', kind='deployment', colour='red', at='5,1'},
      {id='red-2', kind='deployment', colour='red', at='9,12'},
      {id='green-1', kind='deployment', colour='green', at='7,3'},
      {id='green-2', kind='deployment', colour='green', at='7,14'},
      {id='yellow', kind='deployment', colour='yellow', at='9,7'},
      -- FORMAT GAP: setup has no field for a named hero who starts apart from the party; Jyn's square is a marked
      -- objective on the grid and the jyn-apart rule below says what it is for.
      {id='jyn-start', kind='objective', at='1,7'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- the earliest side-mission slot's; in play the campaign log gives it
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',      -- every hero but Jyn starts nearest the entrance
    requiredHeroes = {'jyn'},
    initial = {'eweb', 'officer', 'nexuElite', 'stormtrooper'},
    reserved = {'trandoshan', 'trandoshanElite'},   -- both come in with the Gunfight
    open = 3,
    positions = {             -- where the mission map shows the initial groups
      stormtrooper = {'1,10', '2,11', '3,11'},
      officer = {'5,13'},
      eweb = {'7,9'},         -- the guide's token spans 6,9 and 7,9; the engineer stands on one square
      nexuElite = {'6,4'},    -- the guide's round token covers 6,4 to 7,5; the Nexu's 2 by 1 base from 6,4
    },
  },

  tokens = {
    {id='comlink', kind='mission', colour='red', side='rebel', at='4,7'},
  },

  figures = {
    {id='szark', name='Szark', unit='trandoshan', side='imperial', mods={health={threatLevel=2}, accuracy=2},
      text='The regular Trandoshan Hunter is Szark: his group is cut to him alone, with extra health of twice the threat level, +2 accuracy on his attacks and a surge for +2 damage.'},
  },

  rules = {
    {id='door-locked', kind='locked', to='all', doors={'bar-door'}, allow={['bar-door']=false},
      text='The Bar door is locked.'},
    {id='jyn-apart', text='Jyn does not deploy with the other heroes: she starts on her marked square, 1,7, on the west edge.'},
    {id='call-out', kind='interact', target='comlink', by='jyn',
      text='The Rebel mission token is a comlink. Jyn, and only Jyn, may interact with it to call Szark out.'},
    {id='szark', kind='modify', figure='szark', mods={health={threatLevel=2}, accuracy=2}, surges={{cost=1, damage=2}},
      text='Szark has extra health of twice the threat level, +2 accuracy on his attacks and a surge for +2 damage.'},
    -- FORMAT GAP: there is no fact for the start of a figure's activation, so the heal when Szark activates is a
    -- spendThreat rule for Buddy to offer, not an event the tracker fires.
    {id='szark-heal-activation', kind='spendThreat', cost=2, ['for']='szark-recovers', heal={threatLevel=1}, active=false,
      text='When Szark activates, the Imperial player may spend 2 threat for him to recover damage equal to the threat level.'},
  },

  events = {
    {id='gunfight', when={on='interacted', match={target='comlink', hero='jyn'}},
      text='Jyn calls Szark out over the comlink: the Gunfight.',
      effects={
        {kind='disableRule', rule='door-locked'},
        {kind='openDoor', door='bar-door', text='The Bar door opens.'},
        {kind='deploy', group='trandoshan', figure='szark', to={point='yellow'},
          text='One figure of the reserved regular Trandoshan Hunters deploys at the yellow point: Szark, his group cut to him alone.'},
        -- FORMAT GAP: a deploy destination of one figure at each of several points has no field of its own; the
        -- points are listed and the text says one figure goes to each.
        {kind='deploy', group='trandoshanElite', to={points={'red-1', 'red-2'}},
          text='The reserved elite Trandoshan Hunters deploy, one figure at each red point.'},
        {kind='test', attributes={'insight'}, who='jyn', text='Jyn tests Insight.',
          pass={{kind='interrupt', figure='jyn', actions={'attack'}, target='szark', text='Jyn interrupts to attack Szark.'}},
          fail={{kind='interrupt', figure='szark', actions={'attack'}, target='jyn', text='Szark interrupts to attack Jyn.'}}},
        {kind='enableRule', rule='szark-heal-activation', text='From now on Szark may be healed when he activates.'},
      }},
    {id='szark-recovers', when={on='startOfRound', ['if']={fired='gunfight'}}, repeating=true,
      text='At the start of each round after the Gunfight, the Imperial player may pay for Szark to recover.',
      effects={
        {kind='choose', by='imperial', options={
          {id='heal', text='Spend 2 threat: Szark recovers damage equal to the threat level.',
            effects={{kind='threat', amount=-2}, {kind='heal', amount={threatLevel=1}, target='szark'}}},
          {id='pass', text='Keep the threat.', effects={}},
        }},
      }},
  },

  endings = {
    {id='szark-defeated', winner='rebel', when={on='defeated', match={named='szark'}},
      text='Szark is defeated: the Rebels win.',
      effects={{kind='rewardCard', card='Peacemaker', hero='jyn'}}},
    {id='heroes-wounded', winner='imperial', when={on='heroesWounded'},
      text='Every hero is wounded: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Jyn has waited all day for Szark, a rival who claims this moon. When he finally strolls out of his cantina to talk with Imperial troops, she breaks cover shooting, and he bolts back inside.',
    rebelWin = 'Wounded, Szark runs and Jyn goes after him alone. Shots ring out, and she comes back holstering her blaster, saying nothing.',
    imperialWin = 'Jyn falls in the crossfire and the heroes carry her back to the ship, with Szark laughing over the comlink.',
  },
}
