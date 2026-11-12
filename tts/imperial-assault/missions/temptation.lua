-- Temptation, a red side mission of the Core Set campaign (Diala Passil), in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 7), the side
-- mission card, and the official FAQ, which corrects Hatred: Vader falls once he has suffered twice the threat level in
-- damage in all, not in a single hit. In our own words: numbers, ids and squares only, no wording from the book. Squares
-- are on the mission's grid, maps/temptation.lua.
--
-- Diala's inner strength is a counter: pool is the Rebel mission tokens left in her play area (8 at the start),
-- claimed those Allure of Power has her claim.
-- OPEN POINT: whether a claimed token counts as discarded for the Empire's win. Here the Empire wins when the pool is
-- empty, however the tokens left it, since both choices of Allure of Power cost one token; the stricter reading (only
-- discarded tokens count, so one claimed token would rule that win out) would be {all={{counter='pool', atMost=0},
-- {counter='claimed', equals=0}}}. Settle it before trusting the ending.
IAMissions = IAMissions or {}
IAMissions.temptation = {
  id = 'temptation', name = 'Temptation', campaign = 'core', kind = 'side mission (red)',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 7 (The User\'s copy), the Temptation side mission card, and the FAQ\'s correction to Hatred, read 12 November 2026',

  map = {
    grid = 'temptation',     -- IAMap.maps.temptation
    areas = {'holocron-chamber'},
    objects = {
      {id='chamber-door', kind='door', at={'3,6 E', '3,7 E'}, leadsTo='holocron-chamber'},
      {id='crate-1', kind='crate', at='11,1'}, {id='crate-2', kind='crate', at='4,3'},
      {id='crate-3', kind='crate', at='6,4'}, {id='crate-4', kind='crate', at='9,11'},
    },
    points = {
      {id='entrance', kind='entrance', at='12,10'},
      {id='red', kind='deployment', colour='red', at='1,6', active=false},  -- Vader's, opened by Hatred
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- the campaign log's; 2 at the first side mission stage. Pass the real one to IAMission.new.
    threatGain = {threatLevel=2}, optionalDeployment = true,  -- deployed anywhere, by the deploy-anywhere rule
    requiredHeroes = {'diala'},
    heroes = 'entrance',   -- each hero starts on the free square nearest the entrance
    initial = {'nexuElite', 'royalGuard', 'stormtrooper'},
    reserved = {'vader'},  -- Darth Vader (Lord of the Sith), elite
    open = 3,
    positions = {          -- where the mission map shows the initial groups
      nexuElite = {'5,10'},  -- its north-west square; the map's token covers 5,10 to 6,11
      royalGuard = {'4,5', '4,8'},
      stormtrooper = {'10,3', '11,4', '10,5'},
    },
  },

  -- heroActivations: the activation tokens each hero has, 1, or 2 in a two-hero party. FORMAT GAP: a mission cannot
  -- read the party size, so Buddy sets ms.counters.heroActivations after IAMission.new.
  counters = {pool=8, claimed=0, heroActivations=1},

  rules = {
    {id='inner-strength',
      text='Eight Rebel mission tokens in Diala\'s play area stand for her inner strength. Each status phase she discards one, then tests Insight and discards one more if she fails.'},
    -- FORMAT GAP: s.allow names sides, not figures, so the tactics state can only refuse Imperial figures; Buddy must
    -- also refuse every hero but Diala.
    {id='chamber-door-locked', kind='locked', to='all', doors={'chamber-door'}, except='diala',
      allow={['chamber-door']={imperial=false}},
      text='The Holocron Chamber door is locked to every figure except Diala.'},
    {id='wounds-drain',
      text='When any hero is wounded, Diala discards one token for each activation token that hero has.'},
    {id='deploy-anywhere', kind='deployAnywhere', side='imperial',
      text='Imperial figures may deploy and reinforce in any empty space.'},
    {id='vader-threshold', active=false,
      text='Once Darth Vader has suffered damage equal to twice the threat level in all, he is defeated and the mission ends (FAQ). Report each hit on him as a damaged fact with target vader.'},
  },

  events = {
    {id='status', repeating=true, when={on='endOfRound'},
      text='Status phase: Diala\'s inner strength wavers.',
      effects={
        {kind='addCounter', counter='pool', by=-1, text='Diala discards a Rebel mission token.'},
        {kind='test', attributes={'insight'}, who='diala', target='inner-strength',
          text='Diala tests Insight; report the result as a tested fact with target inner-strength.'},
      }},
    {id='faltered', repeating=true,
      when={on='tested', match={hero='diala', attribute='insight', result='fail', target='inner-strength'}},
      text='Diala fails the test and discards another token.',
      effects={{kind='addCounter', counter='pool', by=-1}}},
    {id='wounds', repeating=true, when={on='heroWounded'},
      text='A hero is wounded and Diala\'s resolve slips.',
      effects={{kind='addCounter', counter='pool', by={counter='heroActivations', times=-1},
        text='Diala discards one token for each activation token the wounded hero has.'}}},
    {id='allure', repeating=true, limit=3, when={on='endOfRound', rounds={1, 3, 5}},
      text='Allure of Power: Diala must pick one.',
      effects={
        {kind='choose', by='rebel', text='Diala\'s player picks one.', options={
          {id='strike', text='Diala discards a token, moves up to 2 spaces, then attacks twice.',
            effects={
              {kind='addCounter', counter='pool', by=-1},
              {kind='interrupt', figure='diala', actions={'move2', 'attack', 'attack'},
                text='Diala moves up to 2 spaces, then performs 2 attacks.'},
            }},
          {id='claim', text='Diala claims a token; each other hero within 3 spaces of her recovers 2 damage and 2 strain; then an Imperial figure of the Imperial player\'s choosing moves and attacks.',
            effects={
              {kind='addCounter', counter='pool', by=-1},
              {kind='addCounter', counter='claimed', by=1},
              {kind='heal', amount=2, strain=2, target='each other hero', near='diala', within=3},
              {kind='interrupt', by='imperial', figure='an Imperial figure of the Imperial player\'s choosing', actions={'move', 'attack'}},
            }},
        }},
      }},
    {id='hatred', when={on='doorOpened', door='chamber-door'},
      text='The chamber door opens and Darth Vader appears.',
      effects={
        {kind='activatePoint', point='red'},
        {kind='deploy', group='vader', to={point='red'}, text='The reserved Darth Vader deploys at the red point.'},
        {kind='enableRule', rule='vader-threshold'},
      }},
  },

  endings = {
    {id='vader-falls', winner='rebel',
      when={any={{on='damaged', match={target='vader'}, total={threatLevel=2}}, {on='defeated', match={unit='vader'}}}},
      text='Darth Vader has suffered twice the threat level in damage: the Rebels win.',
      effects={{kind='rewardCard', card='Shu Yen\'s Lightsaber', hero='diala'}}},
    {id='lost-to-darkness', winner='imperial',
      when={any={{on='heroWithdrawn', match={hero='diala'}}, {state={counter='pool', atMost=0}}}},
      text='Diala withdraws, or her inner strength is spent: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  -- Given whichever side wins.
  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Diala brings the heroes back to the place where her master fell. A mist rises, and with it phantoms of old enemies that come at them out of the trees.',
    rebelWin = 'Diala makes her peace with the vision of her master. The phantom fades, and a relic of his is left behind.',
    imperialWin = 'The heroes wake on the forest floor hours later, unhurt but uneasy, sure that something was lost there.',
  },
}
