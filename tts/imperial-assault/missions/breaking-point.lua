-- Breaking Point, an agenda mission of the Core campaign (agenda set Retaliation), in Buddy's mission format
-- (missions/FORMAT.md). Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign
-- Guide (page 21) and the agenda card in the Workshop mod's deck. In our own words: numbers, ids and squares only, no
-- wording from the book or the card. Squares are on the mission's grid, maps/breaking-point.lua.
--
-- A defence mission: the Rebels hold a base and win by lasting to the end of round 5. There is no entrance; Rebel
-- figures start on any empty squares.
IAMissions = IAMissions or {}

IAMissions['breaking-point'] = {
  id = 'breaking-point', name = 'Breaking Point', campaign = 'core', kind = 'agenda mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 21 (The User\'s copy), read 12 November 2026; agenda card from the mod\'s deck',

  -- The agenda card that brings this mission in. The Imperial player buys it during the agenda step; the campaign
  -- session owns buying it. It joins the active side missions; if the heroes play another side mission instead, the
  -- card is discarded and the Empire takes its reward anyway.
  agenda = {set='Retaliation', influence=3, play='side', reward='Supply Deficit',
    text='Bought for 3 influence. It sits among the active side missions; if the heroes resolve another side mission first, the Empire takes the Supply Deficit reward card regardless.'},

  map = {
    grid = 'breaking-point',
    objects = {
      {id='west-door', kind='door', at={'4,3 E', '4,4 E'}, locked='all'},
      {id='east-door', kind='door', at={'8,3 E', '8,4 E'}, locked='all'},
      {id='south-west-door', kind='door', at={'3,6 S', '4,6 S'}, locked='all'},
      {id='south-east-door', kind='door', at={'11,6 S', '12,6 S'}, locked='all'},
      {id='crate-1', kind='crate', at='2,2'}, {id='crate-2', kind='crate', at='10,7'},
    },
    -- No entrance: the grid's entrance point at 7,7 only anchors the map format's reachability check (a format gap).
    points = {
      {id='green-south-west', kind='deployment', colour='green', at='3,10'},
      {id='green-south-east', kind='deployment', colour='green', at='11,9'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- a default for tests; in a campaign the log's current threat level is used
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'anywhere',      -- no entrance: heroes and their allies start on any empty squares
    initial = {},
    reserved = {'royalGuard', 'royalGuardChampion'},
    open = 2,
    special = 'The reserved Royal Guards deploy during setup (event royal-guard-arrives). The heroes control the Rebel Troopers as an ally at no cost.',
  },

  -- The caches' ring colours carry no rules of their own.
  tokens = {
    {id='cache-yellow-1', kind='cache', colour='yellow', side='rebel', at='1,1'},
    {id='cache-yellow-2', kind='cache', colour='yellow', side='rebel', at='6,2'},
    {id='cache-green-1', kind='cache', colour='green', side='rebel', at='4,1'},
    {id='cache-green-2', kind='cache', colour='green', side='rebel', at='10,3'},
    {id='cache-red-1', kind='cache', colour='red', side='rebel', at='1,3'},
    {id='cache-red-2', kind='cache', colour='red', side='rebel', at='8,2'},
    {id='cache-blue-1', kind='cache', colour='blue', side='rebel', at='8,4'},
    {id='cache-blue-2', kind='cache', colour='blue', side='rebel', at='12,5'},
    {id='barricade-1', kind='barricade', colour='neutral', side='neutral', at='5,6'},
    {id='barricade-2', kind='barricade', colour='neutral', side='neutral', at='6,6'},
    {id='barricade-3', kind='barricade', colour='neutral', side='neutral', at='7,6'},
    {id='barricade-4', kind='barricade', colour='neutral', side='neutral', at='8,6'},
  },

  rules = {
    {id='attack-caches', kind='attackable', target='cache', by='imperial', health={threatLevel=2}, defence={'black'},
      defencePer='adjacent rebel figure',
      text='The Rebel mission tokens are supply caches. An Imperial figure may attack one: health twice the threat level, and one black defence die for each Rebel figure next to it.'},
    {id='barricades', kind='terrain', tokens={'barricade-1', 'barricade-2', 'barricade-3', 'barricade-4'}, as='impassable',
      text='The neutral mission tokens are barricades: impassable terrain.'},
    {id='doors-locked', kind='locked', to='all', doors='all',
      allow={['west-door']=false, ['east-door']=false, ['south-west-door']=false, ['south-east-door']=false},
      text='Every door is locked.'},
    {id='attack-doors', kind='attackable', target='door', by='imperial', health=5, defence={'black'},
      text='An Imperial figure may attack a door: 5 health, one black defence die.'},
    {id='door-no-block', kind='doorNoBlock', side='rebel',
      text='A door next to a Rebel figure does not block that figure\'s movement or line of sight.'},
    {id='imperial-first', kind='firstActivation', side='imperial', text='The Imperial player activates first each round.'},
    {id='troopers', kind='ally', figure='rebelTrooper', cost=0, text='The heroes control the Rebel Troopers as an ally at no cost.'},
    {id='rebels-anywhere', kind='deployAnywhere', side='rebel', text='Rebel figures deploy on any empty squares.'},
    {id='champion', kind='actsAfter', figure='royalGuardChampion', after='hero', active=false,
      text='The Royal Guard Champion does not activate as usual: he takes one action after each hero\'s activation.'},
  },

  flags = {['artillery-used']=false},

  events = {
    {id='royal-guard-arrives', when={on='startOfRound', round=1},
      text='During setup the reserved Royal Guards deploy.',
      effects={{kind='deploy', group='royalGuard', to={points={'green-south-west', 'green-south-east'}, choice='imperial'},
        text='The Royal Guards deploy at a green point of the Imperial player\'s choosing.'}}},
    {id='leave-no-survivors', when={on='endOfRound', round=1},
      text='At the end of round 1 the Royal Guard Champion arrives.',
      effects={
        {kind='deploy', group='royalGuardChampion', to={points={'green-south-west', 'green-south-east'}, choice='imperial'},
          text='The Royal Guard Champion deploys at a green point of the Imperial player\'s choosing.'},
        {kind='enableRule', rule='champion'},
      }},
    -- Once, at the end of round 2, 3 or 4, in the round the Imperial player picks: offered each of those rounds until used.
    {id='artillery-support', repeating=true, limit=3, when={on='endOfRound', fromRound=2, toRound=4, ['if']={notFlag='artillery-used'}},
      text='Once, at the end of round 2, 3 or 4, the Imperial player may call in artillery on a square.',
      effects={{kind='choose', by='imperial', options={
        {id='hold', text='Not this round.', effects={}},
        {id='shell', text='Roll one red die: every figure within 3 spaces of a chosen square suffers that much damage.',
          effects={{kind='roll', dice={'red'}, within=3, effects={
              {kind='instruction', text='Each figure within 3 spaces of the chosen square suffers damage equal to the damage rolled.'}}},
            {kind='setFlag', flag='artillery-used'}}},
        {id='gas', text='Every figure within 3 spaces of a chosen square tests Strength and is stunned on a failure.',
          effects={{kind='test', attributes={'strength'}, successes=1, who='every figure within 3 spaces of the chosen square',
              pass={}, fail={{kind='condition', condition='stunned', target='that figure'}}},
            {kind='setFlag', flag='artillery-used'}}},
      }}}},
  },

  endings = {
    {id='held-out', winner='rebel', when={on='endOfRound', round=5},
      text='Round 5 ends with the base still standing: the Rebels win.',
      effects={{kind='credits', perHero=100}}},
    {id='supplies-gone', winner='imperial', when={any={{on='destroyed', match={kind='cache'}, count=5}, {on='heroesWounded'}}},
      text='Five supply caches are destroyed, or every hero is wounded: the Empire wins.',
      effects={{kind='rewardCard', card='Supply Deficit', to='imperial'}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Imperial raiders strike at a Rebel base to wreck its supply caches. The heroes and the base\'s troopers must hold until the raid is over.',
    rebelWin = 'The raiders fall back with the base\'s supplies still intact.',
    imperialWin = 'Enough caches burn that the base will go short for a long while.',
  },
}
