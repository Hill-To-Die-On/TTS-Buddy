-- Imperial Assault campaign tests: a small made-up card set in the shape of campaign/cards.lua, so the campaign
-- rules are checked apart from the real card data. Sets the globals CARDS, GREEN and SETS.
CARDS = {
  items = {
    {id='pistol', name='Pistol', tier=1, cost=200, kind='ranged'}, {id='vest', name='Vest', tier=1, cost=250, kind='armour'},
    {id='knife', name='Knife', tier=1, cost=100, kind='melee'}, {id='scope', name='Scope', tier=1, cost=150, kind='modification'},
    {id='kit', name='Kit', tier=1, cost=50, kind='equipment', count=2}, {id='belt', name='Belt', tier=1, cost=300, kind='equipment'},
    {id='rifle', name='Rifle', tier=2, cost=600, kind='ranged'}, {id='plate', name='Plate', tier=2, cost=500, kind='armour'},
    {id='cannon', name='Cannon', tier=3, cost=1100, kind='ranged'},
  },
  supply = {{id='stim', name='Stim', count=2}},
  rewards = {
    {id='legend', name='Legend', kind='ability', start='legendary'}, {id='hero', name='Hero', kind='ability', start='heroic'},
    {id='prize', name='Prize', kind='item'},
  },
  heroClasses = {
    fenn = {{id='fennGun', name='Gun', cost=0, item='ranged'}, {id='fennBasic', name='Basic', cost=0}, {id='fennOne', name='One', cost=1}, {id='fennTwo', name='Two', cost=2}},
    gaarkhan = {{id='gaarAxe', name='Axe', cost=0, item='melee'}, {id='gaarOne', name='One', cost=1}, {id='gaarThree', name='Three', cost=3}},
    diala = {{id='dialaStaff', name='Staff', cost=0, item='melee'}, {id='dialaOne', name='One', cost=1}},
    jyn = {{id='jynGun', name='Gun', cost=0, item='ranged'}, {id='jynOne', name='One', cost=1, extraItemDraw=1}},
  },
  imperialClasses = {
    militaryMight = {name='Military Might', cards={{id='mmBasic', name='Basic', cost=0}, {id='mmOne', name='One', cost=1}, {id='mmTwo', name='Two', cost=2}}},
    subversiveTactics = {name='Subversive Tactics', cards={{id='stBasic', name='Basic', cost=0}, {id='stOne', name='One', cost=1}}},
  },
  agendaSets = {},
  sideMissions = {
    {mission='brushfire', deck='red', hero='fenn'}, {mission='temptation', deck='red', hero='diala'},
    {mission='high-moon', deck='red', hero='gaarkhan'}, {mission='indebted', deck='red', hero='jyn'},
    {mission='loose-cannon', deck='red', hero='gideon'}, {mission='friends-of-old', deck='red', hero='mak'},
    {mission='sorry-about-the-mess', deck='green', ally='hanSolo'}, {mission='homecoming', deck='green', ally='lukeSkywalker'},
    {mission='the-spice-job', deck='green', ally='chewbacca'}, {mission='target-of-opportunity', deck='green', ally='rebelSaboteur'},
    {mission='vipers-den', deck='grey'}, {mission='a-simple-task', deck='grey'}, {mission='generous-donations', deck='grey'},
    {mission='luxury-cruise', deck='grey'},
  },
}
local sets = {
  {id='industry', name='Imperial Industry', mission='means-of-production'}, {id='retaliation', name='Retaliation', mission='breaking-point'},
  {id='agents', name='Agents of the Empire', mission='impounded'}, {id='price', name='For the Right Price', mission='wanted'},
  {id='five', name='Five'}, {id='six', name='Six'}, {id='seven', name='Seven', timePeriod={1, 2}},
}
for _,s in ipairs(sets) do
  local cards = {{id=s.id..'A', name=s.name..' A', cost=1, type='ongoing'}, {id=s.id..'B', name=s.name..' B', cost=1, type='secret'},
    {id=s.id..'C', name=s.name..' C', cost=2, type=s.mission and 'side' or 'forced', mission=s.mission or 'captured'}}
  CARDS.agendaSets[#CARDS.agendaSets+1] = {id=s.id, name=s.name, timePeriod=s.timePeriod, cards=cards}
end
GREEN = {'sorry-about-the-mess', 'homecoming', 'the-spice-job', 'target-of-opportunity'}
SETS = {'industry', 'retaliation', 'agents', 'price', 'five', 'six'}
