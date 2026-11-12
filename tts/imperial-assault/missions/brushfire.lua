-- Brushfire, a red side mission of the Core Set campaign (Fenn Signis), in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 6) and the
-- side mission card. The FAQ has no correction for it. In our own words: numbers, ids and squares only, no wording from
-- the book. Squares are on the mission's grid, maps/brushfire.lua.
--
-- How the explosives are tracked: the tracker counts them rather than following each token, because an effect cannot
-- name the token a fact was about. armed counts explosives still armed on the map (six, plus one if Last Stand places
-- another), disarmed counts disarms, carried counts explosives heroes hold, onAtst counts those on the AT-ST's card.
IAMissions = IAMissions or {}

-- At the end of each round every explosive on the AT-ST's card goes off for 5 damage. One damage effect per explosive,
-- each kept only if that many are on the card, then the card is cleared (at most seven explosives exist).
local detonations = {}
for k=1,7 do
  detonations[k] = {kind='damage', amount=5, target='atst', ['if']={counter='onAtst', atLeast=k},
    text='An explosive on the AT-ST\'s card goes off: the AT-ST suffers 5 damage.'}
end
detonations[#detonations+1] = {kind='setCounter', counter='onAtst', value=0, text='The explosives on the AT-ST\'s card are discarded.'}

IAMissions.brushfire = {
  id = 'brushfire', name = 'Brushfire', campaign = 'core', kind = 'side mission (red)',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 6 (The User\'s copy) and the Brushfire side mission card, read 12 November 2026; no FAQ entry',

  map = {
    grid = 'brushfire',      -- IAMap.maps.brushfire
    areas = {},
    objects = {
      {id='crate-1', kind='crate', at='12,2'}, {id='crate-2', kind='crate', at='9,5'},
      {id='crate-3', kind='crate', at='5,9'}, {id='crate-4', kind='crate', at='6,11'},
    },
    points = {
      {id='entrance', kind='entrance', at='1,8'},
      {id='green-1', kind='deployment', colour='green', at='7,2'},
      {id='green-2', kind='deployment', colour='green', at='15,9'},
      {id='green-3', kind='deployment', colour='green', at='8,11'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- the campaign log's; 2 at the first side mission stage. Pass the real one to IAMission.new.
    threatGain = {threatLevel=2}, optionalDeployment = true,
    requiredHeroes = {'fenn'},
    heroes = 'entrance',   -- each hero starts on the free square nearest the entrance
    initial = {'atst', 'eweb', 'officer', 'probeDroid'},   -- the AT-ST is elite (the only AT-ST card)
    reserved = {'trandoshan'},
    open = 3,
    positions = {          -- where the mission map shows the initial groups
      atst = {'8,6'},      -- its north-west square: it stands on 8,6 to 9,7
      eweb = {'14,4'},     -- the map shows its two-square token on 14,4 and 15,4
      officer = {'12,9'},
      probeDroid = {'3,3'},
    },
  },

  counters = {armed=6, disarmed=0, carried=0, onAtst=0},

  -- The six explosives (Imperial mission tokens), where the map shows them.
  tokens = {
    {id='explosive-yellow-1', kind='explosive', colour='yellow', side='imperial', at='5,1'},
    {id='explosive-yellow-2', kind='explosive', colour='yellow', side='imperial', at='2,6'},
    {id='explosive-red-1', kind='explosive', colour='red', side='imperial', at='9,4'},
    {id='explosive-red-2', kind='explosive', colour='red', side='imperial', at='11,7'},
    {id='explosive-blue-1', kind='explosive', colour='blue', side='imperial', at='15,2'},
    {id='explosive-blue-2', kind='explosive', colour='blue', side='imperial', at='9,10'},
  },

  rules = {
    {id='disarm-test', kind='interact', target='explosive', by='hero', test={attributes={'tech'}, successes=1},
      text='A hero may interact with an explosive and test Tech: on a pass it is disarmed and discarded. Report the result as an interacted fact with kind explosive.'},
    -- keepIf reads the table (IAMission.attach): the hero disarming is Fenn or within 3 spaces of him. Report
    -- tokenTaken (kind explosive) when a hero keeps one; tokenDropped when a carrier drops one.
    {id='carry-explosives', kind='carry', tokens={'explosive'}, by='rebel', dropOnDefeat=true,
      keepIf={any={{figures={self=true, figure='fenn'}}, {figures={self=true, near={target='fenn', spaces=3}}}}},
      text='If the hero disarming is Fenn, or is within 3 spaces of Fenn, the hero keeps the explosive instead of discarding it. A dropped explosive goes down Rebel side up, stays disarmed, and any Rebel figure may pick it up.'},
    {id='plant-on-atst', kind='interact', target='atst', by='hero',
      text='A hero carrying an explosive may interact with the AT-ST to put one explosive on the AT-ST\'s deployment card. Report it as tokenDelivered to atst.'},
    {id='detonation',
      text='At the end of each round every explosive on the AT-ST\'s card is discarded and the AT-ST suffers 5 damage for each.'},
  },

  events = {
    {id='disarm', repeating=true, limit=7, when={on='interacted', match={kind='explosive', result='pass'}},
      text='An explosive is disarmed.',
      effects={
        {kind='addCounter', counter='disarmed', by=1},
        {kind='addCounter', counter='armed', by=-1},
      }},
    {id='retrieve', repeating=true, when={on='tokenTaken', match={kind='explosive'}},
      text='A Rebel figure carries an explosive.',
      effects={{kind='addCounter', counter='carried', by=1}}},
    {id='drop', repeating=true, when={on='tokenDropped', match={kind='explosive'}},
      text='A carried explosive is dropped, Rebel side up; it stays disarmed.',
      effects={{kind='addCounter', counter='carried', by=-1}}},
    {id='plant', repeating=true, when={on='tokenDelivered', match={kind='explosive', to='atst'}},
      text='An explosive goes on the AT-ST\'s deployment card.',
      effects={{kind='addCounter', counter='carried', by=-1}, {kind='addCounter', counter='onAtst', by=1}}},
    {id='detonate', repeating=true, when={on='endOfRound', ['if']={counter='onAtst', atLeast=1}},
      text='The explosives on the AT-ST\'s card go off.',
      effects=detonations},
    {id='small-victory', when={on='defeated', match={unit='atst'}},
      text='When the AT-ST falls it explodes, and the reserves come in.',
      effects={
        {kind='roll', dice={'red', 'red'}, text='Roll two red dice.',
          effects={{kind='damage', amount={rolled='damage'}, within=2, of='atst', target='each figure',
            text='Each figure within 2 spaces of where the AT-ST fell suffers damage equal to the damage rolled.'}}},
        {kind='setCounter', counter='onAtst', value=0, text='Explosives left on the AT-ST\'s card are discarded with it.'},
        {kind='deploy', group='trandoshan', to={points={'green-1', 'green-2', 'green-3'}, choice='imperial'},
          text='The reserved Trandoshan Hunters deploy at a green point of the Imperial player\'s choosing.'},
      }},
    {id='last-stand', when={state={counter='disarmed', atLeast=4}},
      text='Once four explosives are disarmed, the Empire hits back.',
      effects={
        {kind='threat', amount={threatLevel=1}, text='Threat rises by the threat level.'},
        {kind='optionalDeployment', text='The Imperial player may make an optional deployment.'},
        {kind='choose', by='imperial', text='The Imperial player picks one, if it can be done.', options={
          {id='blow-carried', text='One explosive a hero carries is discarded and that hero suffers 4 damage.',
            effects={
              {kind='damage', amount=4, target='hero carrying an explosive', ['if']={counter='carried', atLeast=1}},
              {kind='addCounter', counter='carried', by=-1, ['if']={counter='carried', atLeast=1}},
            }},
          {id='new-explosive', text='A new armed explosive goes in a space next to a supply crate of the Imperial player\'s choosing.',
            effects={
              {kind='place', what='explosive', to={nextTo='crate', choice='imperial'}, text='Place an explosive next to a crate.'},
              {kind='addCounter', counter='armed', by=1},
            }},
        }},
      }},
  },

  endings = {
    {id='all-disarmed', winner='rebel', when={state={counter='armed', atMost=0}},
      text='Every explosive is disarmed: the Rebels win.',
      effects={{kind='rewardCard', card='Veteran Prowess', hero='fenn'}}},
    {id='burned-out', winner='imperial', when={any={{on='endOfRound', round=5}, {on='heroesWounded'}}},
      text='Round 5 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  -- Given whichever side wins.
  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Fenn leads the heroes into a forest the Empire has rigged with explosives, watched over by an AT-ST. The charges must be made safe before the woods go up.',
    rebelWin = 'With the charges made safe, the Imperial hold on the forest breaks and the survivors scatter.',
    imperialWin = 'The charges detonate and the forest catches fire. The heroes have to pull back, and the ground Fenn fought for is lost.',
  },
}
