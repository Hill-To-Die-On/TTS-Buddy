-- Imperial Assault: the campaign record (campaign/record.lua) and the stage between missions (campaign/upgrades.lua),
-- tested on a small made-up card set so the rules are checked apart from the real card data.
dofile('tts/imperial-assault/missions/campaign.lua')
dofile('tts/imperial-assault/missions/core-campaign.lua')
dofile('tts/imperial-assault/missions/aftermath.lua')
dofile('tts/imperial-assault/campaign/record.lua')
dofile('tts/imperial-assault/campaign/upgrades.lua')
local C, K = IACampaign, IACampaigns.core
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function has(list, v) for _,x in ipairs(list or {}) do if x==v then return true end end return false end
local function find(choices, pred) for _,ch in ipairs(choices) do if pred(ch) then return ch end end end
local function ok(r, label) local why = C.checkRecord(K, CARDS, r); if why then error((label or 'record')..': '..why, 2) end end

dofile('test/ia-campaign-fixture.lua')
local function start(o)
  o = o or {}
  return C.start(K, CARDS, {heroes=o.heroes or {'fenn', 'gaarkhan', 'diala'}, imperialClass=o.imperialClass or 'militaryMight',
    green=o.green or GREEN, agendaSets=o.agendaSets or SETS, seed=o.seed or 7})
end

do -- starting a campaign: heroes with their free class cards and starting item, the Imperial class, the decks
  local r = assert(start())
  ok(r, 'a new campaign')
  eq(r.schema, 1); eq(r.campaign, 'core'); eq(r.stage, 1); eq(r.step, 'mission')
  eq(#r.heroes, 3); eq(r.heroes[1].id, 'fenn'); eq(r.heroes[1].xp, 0)
  yes(has(r.heroes[1].items, 'fennGun'), 'the starting weapon is an item'); yes(has(r.heroes[1].classCards, 'fennBasic'))
  yes(not has(r.heroes[1].classCards, 'fennOne'), 'cards with a cost are bought later')
  eq(r.heroes[1].rewards[1], 'hero', 'in a three-hero game each hero claims the Heroic reward')
  eq(r.credits, 0); eq(r.influence, 0)
  eq(r.imperial.class, 'militaryMight'); yes(has(r.imperial.classCards, 'mmBasic')); eq(#r.imperial.classCards, 1)
  eq(#r.imperial.agendaDeck, 18, 'six sets of three'); eq(#r.imperial.agendaHand, 0)
  -- the side mission deck: red for each hero in play, four green, four grey
  eq(#r.sideDeck, 3+4+4)
  for _,m in ipairs({'brushfire', 'high-moon', 'temptation', 'vipers-den', 'luxury-cruise'}) do yes(has(r.sideDeck, m), m..' is in the deck') end
  yes(not has(r.sideDeck, 'indebted'), 'no red mission for a hero not in play')
  eq(#r.activeSide, 0, 'nothing is active before the introduction')
  eq(#r.itemDecks[1], 7, 'tier 1, counting copies'); eq(#r.itemDecks[2], 2); eq(#r.itemDecks[3], 1)
  local legal = C.missionChoices(K, r)
  eq(#legal, 1); eq(legal[1].mission, 'aftermath'); eq(legal[1].threatLevel, 2)
  -- two heroes take the Legendary reward instead
  local two = assert(start({heroes={'fenn', 'jyn'}}))
  eq(two.heroes[2].rewards[1], 'legend'); eq(#two.sideDeck, 2+4+4)
  local four = assert(start({heroes={'fenn', 'jyn', 'diala', 'gaarkhan'}}))
  eq(#four.heroes[1].rewards, 0, 'four heroes start with no reward')
  -- the same seed builds the same campaign; another seed shuffles differently
  eq(table.concat(start().sideDeck, ','), table.concat(start().sideDeck, ','))
  yes(table.concat(start({seed=8}).sideDeck, ',')~=table.concat(start().sideDeck, ','), 'another seed, another order')
end

do -- what start refuses
  local function refuses(o, label) local r, why = start(o); yes(r==nil and why, label) end
  refuses({heroes={'fenn'}}, 'one hero')
  refuses({heroes={'fenn', 'fenn'}}, 'the same hero twice')
  refuses({heroes={'fenn', 'han'}}, 'a hero with no class deck')
  refuses({imperialClass='nope'}, 'an unknown Imperial class')
  refuses({green={'homecoming', 'the-spice-job', 'sorry-about-the-mess'}}, 'three green missions')
  refuses({green={'homecoming', 'the-spice-job', 'sorry-about-the-mess', 'vipers-den'}}, 'a grey mission among the green')
  refuses({agendaSets={'industry', 'retaliation', 'agents', 'price', 'five'}}, 'five agenda sets')
  refuses({agendaSets={'industry', 'retaliation', 'agents', 'price', 'five', 'seven'}}, 'a set outside the campaign time period')
  CARDS.sideMissions[8].ally = 'hanSolo'
  refuses({}, 'two green missions rewarding the same ally')
  CARDS.sideMissions[8].ally = 'lukeSkywalker'
end

do -- Aftermath: choose it, apply its result from the mission's own ending and rewards, then the upgrade stages
  local r = assert(start())
  assert(C.choose(K, CARDS, r, 'mission:aftermath'))
  eq(r.step, 'playing'); eq(r.current.mission, 'aftermath'); ok(r, 'playing Aftermath')
  local A = IAMissions.aftermath
  local effects = {}
  for _,e in ipairs(A.endings[1].effects) do effects[#effects+1] = e end
  for _,e in ipairs(A.rewards) do effects[#effects+1] = e end
  local why = select(2, C.applyResult(K, CARDS, r, {mission='under-siege', winner='rebel'}))
  yes(why, 'a result for a mission not being played is refused')
  assert(C.applyResult(K, CARDS, r, {mission='aftermath', winner='rebel', effects=effects, crates=2}))
  ok(r, 'after Aftermath')
  eq(r.played[1].mission, 'aftermath'); eq(r.played[1].winner, 'rebel'); eq(r.played[1].threatLevel, 2)
  eq(r.credits, 3*100 + 3*100 + 2*50, 'the ending and the rewards per hero, and 50 a crate')
  eq(r.heroes[2].xp, 1); eq(r.imperial.xp, 1, 'each player gains the XP'); eq(r.influence, 1)
  eq(r.story, 'a-new-threat', 'the Rebels won, so A New Threat is next')
  eq(#r.activeSide, 2, 'two side missions are drawn after the introduction'); eq(#r.sideDeck, 9)
  eq(r.step, 'rebelUpgrade')
  -- the Rebel upgrade stage: class cards first
  local legal = C.choices(K, CARDS, r)
  yes(find(legal, function(c) return c.kind=='classCard' and c.hero=='fenn' and c.card=='fennOne' end), 'Fenn can buy a 1 XP card')
  yes(not find(legal, function(c) return c.card=='fennTwo' end), 'not a 2 XP card with 1 XP')
  yes(not find(legal, function(c) return c.kind=='buy' end), 'no items before the class cards are done')
  assert(C.choose(K, CARDS, r, 'class:fenn:fennOne'))
  eq(r.heroes[1].xp, 0); yes(has(r.heroes[1].classCards, 'fennOne')); ok(r)
  yes(not C.choose(K, CARDS, r, 'class:fenn:fennOne'), 'a choice no longer legal is refused')
  assert(C.choose(K, CARDS, r, 'done'))
  -- then items: six drawn from the tier the log lists, selling before buying
  eq(r.upgrade.phase, 'items'); eq(#r.upgrade.drawn, 6, 'six from tier 1'); eq(#r.itemDecks[1], 1); ok(r)
  legal = C.choices(K, CARDS, r)
  local sell = find(legal, function(c) return c.kind=='sell' and c.card=='gaarAxe' end)
  yes(sell, 'a starting item can be sold'); eq(sell.credits, 50, 'an item without a cost sells for 50')
  yes(not find(legal, function(c) return c.kind=='sell' and c.card=='hero' end), 'reward cards are never sold')
  assert(C.choose(K, CARDS, r, sell.id)); eq(r.credits, 750); yes(not has(r.heroes[2].items, 'gaarAxe'))
  local buy = find(C.choices(K, CARDS, r), function(c) return c.kind=='buy' and c.hero=='gaarkhan' end)
  assert(C.choose(K, CARDS, r, buy.id)); eq(r.credits, 750-buy.cost); yes(has(r.heroes[2].items, buy.card)); ok(r)
  yes(not find(C.choices(K, CARDS, r), function(c) return c.kind=='sell' end), 'no selling once buying has begun')
  assert(C.choose(K, CARDS, r, 'done'))
  eq(#r.itemDecks[1], 6, 'unbought cards go back into the deck'); eq(r.step, 'imperialUpgrade'); ok(r)
  -- the Imperial upgrade stage: class cards, then four agenda cards drawn in secret
  legal = C.choices(K, CARDS, r)
  yes(find(legal, function(c) return c.id=='class:imperial:mmOne' end))
  assert(C.choose(K, CARDS, r, 'class:imperial:mmOne')); eq(r.imperial.xp, 0)
  assert(C.choose(K, CARDS, r, 'done'))
  eq(r.upgrade.phase, 'agenda'); eq(#r.upgrade.drawn, 4); eq(#r.imperial.agendaDeck, 14); ok(r)
  local view = C.rebelView(r)
  eq(view.imperial.agendaDeck, nil, 'the Rebels never see the agenda deck'); eq(view.upgrade.drawn, nil, 'nor the cards drawn')
  eq(view.sideDeck, nil, 'nor the side mission deck'); eq(view.sideDeckCount, 9); eq(view.rng, nil)
  local agenda = find(C.choices(K, CARDS, r), function(c) return c.kind=='agenda' end)
  yes(agenda, 'an agenda card can be bought with the influence'); assert(C.choose(K, CARDS, r, agenda.id))
  eq(r.influence, 1-agenda.cost); ok(r)
  assert(C.choose(K, CARDS, r, 'done'))
  eq(#r.imperial.agendaDeck, 17, 'the unbought three go back'); eq(r.stage, 2); eq(r.step, 'mission'); ok(r)
  -- stage 2 is a side mission: any active one
  legal = C.missionChoices(K, r)
  eq(#legal, #r.activeSide); eq(legal[1].threatLevel, 2)
end

-- Plays a campaign by always taking the first legal choice ('done' at once in each upgrade stage).
local function quick(r, result)
  while r.step~='finished' do
    if r.step=='playing' then
      assert(C.applyResult(K, CARDS, r, result(r.current.mission)))
    else
      local legal = C.choices(K, CARDS, r)
      local pick = find(legal, function(c) return c.id=='done' end) or legal[1]
      assert(C.choose(K, CARDS, r, pick.id))
    end
    ok(r)
    if r.stage>#K.stages then error('ran past the log') end
  end
end

do -- forced missions: losing Incoming forces Captured straight away, before the upgrade stages
  local r = assert(start())
  local sawCaptured
  local function result(m)
    if m=='captured' then
      sawCaptured = true
      eq(r.played[#r.played].mission, 'incoming', 'Captured comes straight after Incoming')
      eq(r.current.threatLevel, r.played[#r.played].threatLevel, 'at the threat level of the mission before')
      return {mission=m, winner='rebel'}
    end
    if m=='aftermath' then return {mission=m, winner='rebel'} end
    if m=='a-new-threat' then return {mission=m, winner='rebel'} end
    if m=='imperial-hospitality' then return {mission=m, winner='rebel'} end
    return {mission=m, winner='imperial'}
  end
  quick(r, result)
  yes(sawCaptured, 'Captured was played')
  local order = {}
  for i,p in ipairs(r.played) do order[i] = p.mission end
  local list = table.concat(order, ' ')
  yes(list:find('incoming captured', 1, true), list)
  eq(r.winner, 'imperial'); eq(r.played[#r.played].mission, 'desperate-hour')
  eq(#r.played, 12, 'eleven stages and one forced mission')
end

do -- an agenda side mission bought by the Empire joins the active side missions; an agenda forced mission is played
  local r = assert(start({agendaSets={'industry', 'retaliation', 'agents', 'price', 'five', 'six'}}))
  r.imperial.agendaDeck = {'industryC', 'fiveC', 'industryA', 'industryB'}  -- known order for the test
  r.influence = 5
  assert(C.choose(K, CARDS, r, 'mission:aftermath'))
  assert(C.applyResult(K, CARDS, r, {mission='aftermath', winner='imperial'}))
  eq(r.story, 'under-siege')
  assert(C.choose(K, CARDS, r, 'done')); assert(C.choose(K, CARDS, r, 'done'))
  assert(C.choose(K, CARDS, r, 'done'))
  r.upgrade.drawn = {'industryC', 'fiveC', 'industryA', 'industryB'}
  r.imperial.agendaDeck = {}
  assert(C.choose(K, CARDS, r, 'agenda:industryC'))
  yes(has(r.activeSide, 'means-of-production'), 'the agenda mission is now active')
  assert(C.choose(K, CARDS, r, 'agenda:fiveC'))
  assert(C.choose(K, CARDS, r, 'agenda:industryA')); yes(has(r.imperial.agendaInPlay, 'industryA'), 'an ongoing card stays in play')
  eq(r.influence, 0)
  yes(not find(C.choices(K, CARDS, r), function(c) return c.card=='industryB' end), 'no influence left')
  assert(C.choose(K, CARDS, r, 'done'))
  eq(r.step, 'mission'); eq(r.stage, 1, 'the forced mission comes before the next stage')
  local legal = C.missionChoices(K, r)
  eq(#legal, 1); eq(legal[1].mission, 'captured'); eq(legal[1].forced, true)
  assert(C.choose(K, CARDS, r, legal[1].id))
  assert(C.applyResult(K, CARDS, r, {mission='captured', winner='rebel'}))
  eq(r.stage, 2); eq(r.step, 'mission'); ok(r)
  -- the side stage: the agenda mission is among the choices; playing it draws no new side mission
  yes(find(C.missionChoices(K, r), function(c) return c.mission=='means-of-production' end))
  local before = #r.sideDeck
  assert(C.choose(K, CARDS, r, 'mission:means-of-production'))
  assert(C.applyResult(K, CARDS, r, {mission='means-of-production', winner='imperial'}))
  eq(#r.sideDeck, before, 'no draw after an agenda mission'); yes(not has(r.activeSide, 'means-of-production'))
  -- a non-agenda side mission draws one more
  r.stage, r.part, r.step = 2, 'mission', 'mission'
  local side = r.activeSide[1]
  assert(C.choose(K, CARDS, r, 'mission:'..side))
  local count = #r.activeSide
  assert(C.applyResult(K, CARDS, r, {mission=side, winner='rebel', effects={{kind='reward', card='prize', hero='diala'}, {kind='ally', unit='hanSolo'}}}))
  eq(#r.activeSide, count, 'one played, one drawn'); eq(#r.sideDeck, before-1)
  yes(has(r.heroes[3].rewards, 'prize')); yes(has(r.allies, 'hanSolo')); ok(r)
  -- a secret agenda card is played later and discarded
  r.imperial.agendaHand = {'industryB'}
  yes(C.playAgenda(r, 'industryB')); eq(#r.imperial.agendaHand, 0); yes(not C.playAgenda(r, 'industryB'))
end

do -- a class card that draws one more Item card (Smuggler's Luck): automatic from one deck, chosen from two
  local r = assert(start({heroes={'fenn', 'jyn', 'diala'}}))
  r.heroes[2].classCards[#r.heroes[2].classCards+1] = 'jynOne'
  r.step, r.part, r.upgrade = 'rebelUpgrade', 'rebelUpgrade', {side='rebel', phase='class'}
  assert(C.choose(K, CARDS, r, 'done'))
  eq(#r.upgrade.drawn, 7, 'six and one more from the only deck listed'); ok(r)
  -- stage 4 lists tiers 1 and 2: the extra card's deck is chosen after the draw, from a deck with cards left
  r = assert(start({heroes={'fenn', 'jyn', 'diala'}}))
  r.heroes[2].classCards[#r.heroes[2].classCards+1] = 'jynOne'
  r.stage, r.step, r.part, r.upgrade = 4, 'rebelUpgrade', 'rebelUpgrade', {side='rebel', phase='class'}
  assert(C.choose(K, CARDS, r, 'done'))
  eq(#r.upgrade.drawn, 6+2, 'six from tier 1, both tier 2 cards')
  local legal = C.choices(K, CARDS, r)
  yes(find(legal, function(c) return c.id=='luck:1' end), 'the extra card from tier 1')
  yes(not find(legal, function(c) return c.id=='luck:2' end), 'not from an empty deck')
  assert(C.choose(K, CARDS, r, 'luck:1'))
  eq(#r.upgrade.drawn, 9); eq(#r.itemDecks[1], 0); ok(r)
  yes(not find(C.choices(K, CARDS, r), function(c) return c.kind=='luck' end), 'only once')
  assert(C.choose(K, CARDS, r, 'done')); eq(#r.itemDecks[1], 7); eq(#r.itemDecks[2], 2)
end

do -- result effects the record refuses, and the mission card agreeing with the story
  local r = assert(start())
  assert(C.choose(K, CARDS, r, 'mission:aftermath'))
  local bad = select(2, C.applyResult(K, CARDS, r, {mission='aftermath', winner='rebel', effects={{kind='teleport'}}}))
  yes(bad, 'an unknown effect')
  bad = select(2, C.applyResult(K, CARDS, r, {mission='aftermath', winner='rebel', effects={{kind='missionCard', card='Under Siege'}}}))
  yes(bad and bad:find('Under Siege'), 'a mission card that disagrees with the story is a contradiction to raise')
  bad = select(2, C.applyResult(K, CARDS, r, {mission='aftermath', winner='nobody'}))
  yes(bad, 'a winner must be a side')
  eq(r.step, 'playing', 'a refused result changes nothing'); eq(r.credits, 0)
end

do -- plain data: only strings, numbers, booleans, arrays and string-keyed maps, so it saves as JSON
  local r = assert(start())
  quick(r, function(m) return {mission=m, winner='rebel', facts={earlyCapture=false, roundsPlayed=6}, crates=1} end)
  eq(r.winner, 'rebel'); eq(r.played[#r.played].mission, 'last-stand')
  local json = C.toJSON(r)
  yes(json:find('"winner":"rebel"', 1, true), 'encoded')
  yes(C.isPlain(r))
  yes(not C.isPlain({1, 2, nil, 4}), 'a sparse list is not plain'); yes(not C.isPlain({[1]='a', b='c'}), 'nor a mixed table')
  yes(not C.isPlain({f=print}), 'nor a function')
end

print('Imperial Assault campaign record tests passed')
