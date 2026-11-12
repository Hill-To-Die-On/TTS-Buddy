-- Under Siege, the Core campaign's first story mission after an Imperial win in Aftermath, in Buddy's mission format
-- (missions/FORMAT.md). Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign
-- Guide (pages 26 and 27), with the FAQ's correction and ruling applied (noted where they fall). In our own words:
-- numbers, ids and squares only, no wording from the book. Squares are on the mission's grid, maps/under-siege.lua.
IAMissions = IAMissions or {}

local DOORS = {'north-door', 'west-door', 'east-door', 'south-door'}
-- The Assault option that removes a door: the Imperial player picks the door, then rolls one red die for the damage.
local function removeOptions()
  local out = {}
  for _,door in ipairs(DOORS) do
    out[#out+1] = {id=door, text='Remove the '..door:gsub('%-door', '')..' door.', effects={
      {kind='removeDoor', door=door},
      -- FAQ correction: every Rebel figure within 3 spaces, not only heroes. Format gap: no amount for "the damage a
      -- roll shows", so the damage is an instruction inside the roll.
      {kind='roll', dice={'red'}, effects={{kind='instruction',
        text='Each Rebel figure (heroes and allies) within 3 spaces of the removed door suffers damage equal to the damage rolled.'}}},
    }}
  end
  return out
end

IAMissions['under-siege'] = {
  id = 'under-siege', name = 'Under Siege', campaign = 'core', kind = 'story mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide pages 26 and 27 (The User\'s copy), read 12 November 2026; FAQ (Campaign Guide errata and the Under Siege ruling)',

  map = {
    grid = 'under-siege',
    areas = {'nw-room', 'junction', 'east-room', 'west-corridor', 'south-room'},
    objects = {
      {id='north-door', kind='door', at={'6,7 S', '7,7 S'}},
      {id='west-door', kind='door', at={'4,9 E', '4,10 E'}},
      {id='east-door', kind='door', at={'10,9 E', '10,10 E'}},
      {id='south-door', kind='door', at={'6,15 S', '7,15 S'}},
      {id='crate-1', kind='crate', at='1,8'}, {id='crate-2', kind='crate', at='6,15'},
      {id='crate-3', kind='crate', at='9,15'}, {id='crate-4', kind='crate', at='2,17'},
    },
    points = {
      {id='green', kind='deployment', colour='green', at='14,4'},
      -- FAQ: a mission effect that deploys to a point does not make it active; only green starts active.
      {id='yellow-nw', kind='deployment', colour='yellow', at='4,1', active=false},
      {id='yellow-east', kind='deployment', colour='yellow', at='18,10', active=false},
      {id='red', kind='deployment', colour='red', at='5,13', active=false},
    },
  },

  setup = {
    threat = 0, round = 1, threatLevel = 2, -- the campaign log gives 3 for a story mission; 2 is the default for testing
    heroes = 'interior',   -- the Rebels deploy in any interior space; there is no entrance
    initial = {'eweb', 'officer', 'stormtrooper'},
    reserved = {'atst', 'vader', 'royalGuard', 'stormtrooperElite'},
    open = 2,
    positions = {          -- all by the green point in the north-east jungle
      stormtrooper = {'13,3', '13,5', '15,5'},
      officer = {'14,5'},
      eweb = {'13,4'},     -- its long token covers 12,4 and 13,4
    },
  },

  counters = {secured = 0},

  -- The five capture sites, each on its own tile (the grid's areas name the tiles).
  tokens = {
    {id='site-nw', kind='capture', colour='red', side='rebel', at='2,10', area='nw-room'},
    {id='site-junction', kind='capture', colour='blue', side='rebel', at='6,10', area='junction'},
    {id='site-east', kind='capture', colour='yellow', side='rebel', at='10,13', area='east-room'},
    {id='site-west', kind='capture', colour='green', side='rebel', at='2,14', area='west-corridor'},
    {id='site-south', kind='capture', colour='red', side='rebel', at='7,18', area='south-room'},
  },

  rules = {
    {id='capture', kind='control', target='capture', side='imperial', how='tile',
      text='At the end of each round, an Imperial figure on a capture site\'s tile with no healthy Rebel figure on that tile secures the site, and the Imperial player claims its token.'},
    {id='doors-locked', kind='locked', doors='all', to='all',
      allow={['north-door']=false, ['west-door']=false, ['east-door']=false, ['south-door']=false},
      text='Doors are locked.'},
    {id='attack-doors', kind='attackable', target='door', by='imperial', health=6, defence={'black'},
      text='An Imperial figure may attack a door: 6 health, one black defence die.'},
    {id='doors-open-to-rebels', kind='doorNoBlock', side='rebel',
      text='A door next to a Rebel figure does not block that figure\'s movement or line of sight.'},
    {id='deploy-interior', kind='deployAnywhere', side='rebel', interior=true,
      text='The Rebels deploy their figures in any interior space.'},
  },

  events = {
    {id='site-secured', when={on='secured', match={kind='capture'}}, repeating=true,
      text='A capture site is secured and its token claimed.',
      effects={{kind='addCounter', counter='secured', by=1}}},
    -- The waves name no point: reserved groups deploy at an active deployment point, and only green is active.
    {id='wave-1', when={on='endOfRound', round=2},
      text='At the end of round 2 the Royal Guard arrive.',
      effects={{kind='deploy', group='royalGuard', to={point='green'}}, {kind='threat', amount=5}}},
    {id='assault', when={on='endOfRound', round=3},
      text='At the end of round 3 the Imperial player either blows a door or gains threat.',
      effects={{kind='choose', by='imperial', options={
        {id='breach', text='Remove a door and roll one red die: each Rebel figure within 3 spaces of it suffers the damage rolled.',
          effects={{kind='choose', by='imperial', options=removeOptions()}}},
        {id='threat', text='The Imperial player gains 3 threat.', effects={{kind='threat', amount=3}}},
      }}}},
    {id='wave-2', when={on='endOfRound', round=4},
      text='At the end of round 4 the elite Stormtroopers arrive.',
      effects={{kind='deploy', group='stormtrooperElite', to={point='green'}}, {kind='threat', amount=3}}},
    {id='specialists', when={on='endOfRound', round=5},
      text='At the end of round 5 the Imperial player brings in a walker or a fast strike group.',
      effects={{kind='choose', by='imperial', options={
        {id='walker', text='The reserved AT-ST deploys at either yellow point.',
          effects={{kind='deploy', group='atst', to={points={'yellow-nw', 'yellow-east'}, choice='imperial'}}}},
        {id='strike', text='An optional deployment of one group, without reinforcements, at the red point; that group may activate before the heroes next round.',
          effects={{kind='optionalDeployment', at='red', groups=1, reinforce=false},
            {kind='instruction', text='The group just deployed at the red point may activate before the heroes in the next round.'}}},
      }}}},
    {id='wave-3', when={on='endOfRound', round=6},
      text='At the end of round 6 Darth Vader arrives.',
      effects={{kind='deploy', group='vader', to={point='green'}}, {kind='threat', amount=3}}},
  },

  -- FAQ ruling: if the fourth site is secured at the end of round 8, both endings hold and the Imperial player
  -- chooses. Sites are secured at the end of a round, so the Empire's site ending is checked on the end-of-round fact,
  -- which Buddy reports after that round's secured facts; at round 8 both endings then hold at once (a tie).
  tieBreak = 'imperial',
  endings = {
    {id='held-out', winner='rebel', when={on='endOfRound', round=8},
      text='Round 8 ends: the heroes held long enough and the Rebels win.',
      effects={{kind='missionCard', card='Imperial Hospitality'}, {kind='xp', heroes=1}, {kind='credits', perHero=100}}},
    {id='overrun', winner='imperial',
      when={any={{on='endOfRound', ['if']={counter='secured', atLeast=4}}, {on='heroesWithdrawn'}}},
      text='Four capture sites secured, or every hero withdrawn: the Empire wins.',
      effects={
        -- Four sites secured before the end of round 6 (so at the end of round 5 at the latest): Fly Solo.
        {kind='missionCard', card='Fly Solo', ['if']={all={{counter='secured', atLeast=4}, {roundAtMost=5}}}},
        {kind='xp', imperial=1, ['if']={all={{counter='secured', atLeast=4}, {roundAtMost=5}}}},
        {kind='influence', amount=1, ['if']={all={{counter='secured', atLeast=4}, {roundAtMost=5}}}},
        -- Otherwise (later, or the heroes withdrew first): Imperial Hospitality.
        {kind='missionCard', card='Imperial Hospitality', ['if']={['not']={all={{counter='secured', atLeast=4}, {roundAtMost=5}}}}},
        {kind='xp', each=1, ['if']={['not']={all={{counter='secured', atLeast=4}, {roundAtMost=5}}}}},
      }},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'The heroes hold an Imperial compound they have just taken, making noise to cover another team\'s raid.',
    rebelWin = 'The heroes hold on past the call to withdraw, buying the other team a clean escape.',
    imperialWin = 'The Imperials storm the compound and the heroes break away, hoping they bought enough time.',
  },
}
