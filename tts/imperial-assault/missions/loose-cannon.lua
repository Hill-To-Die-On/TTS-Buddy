-- Loose Cannon, a red side mission of the Core Set campaign, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 10) and the
-- red side mission card (hero and reward card). The official FAQ (version 2.1.1) has no errata for this mission. In our
-- own words: numbers, ids and squares only, no wording from the book. Squares are on the mission's grid,
-- maps/loose-cannon.lua.
--
-- Settled doubt, "all Imperial figures defeated" and reserved groups: by the Rules Reference, a reserved group is a
-- face-down card kept off the map that cannot be deployed until the mission says so, and a defeated figure is removed
-- from the map. Only figures count, so the Rebels win the moment no Imperial figure is on the map, whatever cards are
-- still in reserve or in the Imperial hand (before the end of round 1 that includes the face-down E-Web Engineer).
-- The AT-ST is a Rebel figure in this mission, so it never counts. Sure: medium (a reading of the rules; neither the
-- guide nor the FAQ says it in so many words).
--
-- The User's ruling (12 November 2026): Mak takes no damage while he drives the walker, so he is not wounded and
-- "every hero wounded" cannot hold while he is aboard. Once the walker falls he suffers its 10 damage; if that wounds
-- him, he counts like any other hero. The makOut flag keeps the Empire's ending shut until then.
IAMissions = IAMissions or {}
IAMissions['loose-cannon'] = {
  id = 'loose-cannon', name = 'Loose Cannon', campaign = 'core', kind = 'side mission (red)',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide page 10 (The User\'s copy) and the red side mission card, read 12 November 2026; no FAQ errata',

  map = {
    grid = 'loose-cannon',   -- IAMap.maps['loose-cannon']
    placement = nil,         -- no placement on the mod's table read yet
    areas = {'hangar', 'testing-grounds'},
    objects = {
      {id='crate-1', kind='crate', at='6,1'}, {id='crate-2', kind='crate', at='5,9'},
      {id='crate-3', kind='crate', at='11,8'}, {id='crate-4', kind='crate', at='12,10'},
    },
    points = {
      {id='entrance', kind='entrance', at='1,6'},
      {id='green-nw', kind='deployment', colour='green', at='2,1'},
      {id='green-south', kind='deployment', colour='green', at='5,10'},
      {id='green-se', kind='deployment', colour='green', at='13,9'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- the earliest side-mission slot's; the campaign log gives the real one (IAMission.new opts.threatLevel)
    threatGain = {threatLevel=2}, optionalDeployment = true,
    requiredHeroes = {'mak'},
    heroes = 'entrance',      -- every hero but Mak, who starts in the walker (rule mak-drives)
    initial = {'atst', 'royalGuardChampion', 'officerElite', 'royalGuard', 'stormtrooperElite'},
    reserved = {'eweb'},
    open = 3, openExclude = {'hunter'},
    positions = {             -- where the mission map shows the initial groups
      atst = {'2,3'},         -- the mission figure walker; the guide's base covers 2,3 to 3,5, units.lua makes it 2 by 2
      royalGuardChampion = {'10,4'},
      officerElite = {'7,6'},
      royalGuard = {'9,3', '11,6'},
      stormtrooperElite = {'11,1', '12,2', '13,3'},
    },
  },

  flags = {makOut=false},     -- Mak is inside the walker until it falls

  -- The initial AT-ST group, under Mak's control on the Rebel side.
  figures = {
    {id='walker', name='AT-ST', unit='atst', side='rebel', mods={health={threatLevel=1}},
      text='The AT-ST from the initial groups, driven by Mak\'s player for the Rebels, with extra health equal to the threat level.'},
  },

  rules = {
    {id='mak-drives', text='Mak\'s figure is not deployed and never activates. Each time Mak would activate, his player readies the AT-ST and activates it instead.'},
    {id='walker-health', kind='modify', figure='walker', mods={health={threatLevel=1}},
      text='The AT-ST has extra health equal to the threat level.'},
    -- FORMAT GAP: maps do not mark interior spaces, so this exemption from the Massive keyword is text only.
    {id='walker-in-hangar', text='The AT-ST may enter and stand in the Hangar\'s spaces, although it is Massive and they are interior.'},
    -- FORMAT GAP: no rule kind or map field for a printed wall that blocks nothing; the grid leaves it out instead.
    {id='wall-ignored', text='The wall between the Hangar and the Testing Grounds blocks neither movement nor line of sight. The grid leaves it out.'},
    {id='no-threat-gain', kind='threatCap', active=false,
      text='After Strategic Withdrawal, threat does not rise for the rest of the mission.'},
  },

  events = {
    -- FORMAT GAP: setup has no effects list, so the walker's change of side is handed back at the start of round 1,
    -- before anyone activates.
    {id='mak-takes-the-walker', when={on='startOfRound', round=1},
      text='Before the first activation the AT-ST joins the Rebels under Mak\'s control.',
      effects={{kind='switchSide', to='rebel', group='atst', controller='mak', text='The AT-ST is a Rebel figure, activated by Mak\'s player.'}}},
    {id='chaos', when={on='endOfRound', round=1},
      text='At the end of round 1 the reserved E-Web Engineer arrives.',
      effects={{kind='deploy', group='eweb', to={points={'green-nw', 'green-south', 'green-se'}, choice='imperial'},
        text='The E-Web Engineer deploys at a green point of the Imperial player\'s choosing.'}}},
    {id='strategic-withdrawal', when={on='endOfRound', round=3},
      text='At the end of round 3 the Empire stops gaining threat.',
      effects={{kind='stopThreatGain', text='Threat no longer rises this mission.'}, {kind='enableRule', rule='no-threat-gain'}}},
    {id='press-the-advantage', when={on='defeated', match={named='walker'}},
      text='When the AT-ST falls, Mak climbs out hurt and the Imperial player picks one answer.',
      effects={
        {kind='place', figure='mak', to={near='walker'}, text='Place Mak in one of the squares the AT-ST stood on.'},
        {kind='damage', amount=10, target='mak', text='Mak suffers 10 damage.'},
        {kind='setFlag', flag='makOut', text='Mak is out of the walker and now counts towards every hero wounded.'},
        {kind='choose', by='imperial', options={
          {id='champion-strikes', text='The Royal Guard Champion may move once and attack once.',
            effects={{kind='interrupt', figure='royalGuardChampion', actions={'move', 'attack'}}}},
          {id='champion-recovers', text='The Royal Guard Champion recovers damage equal to 1 plus the threat level.',
            effects={{kind='heal', target='royalGuardChampion', amount={threatLevel=1, plus=1}}}},
          {id='imperial-surge', text='Every Imperial figure gains 2 movement points.',
            effects={{kind='move', side='imperial', points=2, text='Each Imperial figure gains 2 movement points.'}}},
        }},
      }},
  },

  endings = {
    -- FORMAT GAP: there is no fact for "every Imperial figure is defeated" (as heroesWounded is for the heroes). Buddy
    -- reports the defeat of the last Imperial figure on the map with group='all'; a dedicated fact would be cleaner.
    {id='facility-cleared', winner='rebel', when={on='defeated', match={side='imperial', group='all'}},
      text='No Imperial figure is left on the map: the Rebels win.',
      effects={{kind='rewardCard', card='Shadow Suit', hero='mak'}}},
    {id='mak-dragged-off', winner='imperial',
      when={any={{on='endOfRound', round=7}, {on='heroesWounded', ['if']={flag='makOut'}}}},
      text='Round 7 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Mak is set on wrecking an Imperial weapons facility and will not say why. In its hangar he finds an empty scout walker and climbs aboard.',
    rebelWin = 'Mak strips the facility of prototype parts, sets his charges, and the heroes watch it go up from a safe distance.',
    imperialWin = 'The heroes haul a furious Mak away before the facility falls, and he sulks the whole trip home.',
  },
}
