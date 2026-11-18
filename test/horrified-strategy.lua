-- Checks on Horrified's strategy adapter (tts/horrified/strategy.lua), phase S10 of docs/strategy.md: the objective
-- graph, the Monster deck's threat, the clock, observed intent and the plan's words. The floor's side (steering the
-- rules-based Buddy) is tested in test/horrified-strategy.test.js.
-- src/run-lua.js passes the files to load as arguments, in order; run by hand, it loads them itself.
local files = {...}
if #files==0 then
  files = {'tts/workshop/json.lua', 'tts/horrified/data.lua', 'tts/strategy/core.lua', 'tts/strategy/explain.lua', 'tts/horrified/strategy.lua'}
end
for _,file in ipairs(files) do dofile(file) end
local HS = HorrifiedStrategy
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function near(a, b, label) assert(math.abs(a-b)<1e-9, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end

local function digest(extra)
  local d = {
    round=1, terror=0, terrorMax=7, cardsLeft=30, discard={}, frenzy='dracula', turn='Red',
    heroes={
      {seat='Red', hero='mayor', space='Theatre', items={}},
      {seat='Blue', hero='scientist', space='Institute', items={}},
    },
    monsters={{name='dracula', space='Crypt'}, {name='mummy', space='Museum'}},
    villagers={}, itemsAt={}, coffins={'Crypt', 'Dungeon', 'Graveyard', 'Cave'},
    tablet={['1']={n=4, up=true}, ['2']={n=5, up=true}, ['3']={n=6, up=true}, ['4']={n=1, up=true}, ['5']={n=2, up=true}, ['6']={n=3, up=true}},
    boat=1, cureSpots={false, false, false, false, false, false}, evidence={}, humanity={},
  }
  for k,v in pairs(extra or {}) do d[k] = v end
  return d
end

-- The objective graph: each Monster's task enables its defeat, which needs it; the win needs every defeat and is lifted
-- by each one (nobody works it); the Villagers. ---------------------------------------------------------------------------------------
do
  local A = HS.adapter()
  local sit = StrategyCore.situation(A, digest({coffins={'Graveyard', 'Cave'}, villagers={{name='Maria', space='Barn'}}}))
  local ids = {}
  for _,o in ipairs(sit.objectives) do ids[#ids+1] = o.id end
  eq(table.concat(ids, ','), 'dracula-task,dracula-defeat,mummy-task,mummy-defeat,win,villagers', 'objectives in Frenzy order')
  eq(table.concat(sit.objective.win.needs, ','), 'dracula-defeat,mummy-defeat', 'the win needs every defeat')
  eq(sit.objective['dracula-task'].progress, 0.5, 'two coffins of four smashed')
  eq(sit.objective['dracula-defeat'].needs[1], 'dracula-task', 'the defeat needs the task')
  eq(sit.objective['dracula-task'].enables[1].objective, 'dracula-defeat', 'and the task enables it')
  eq(sit.objective['dracula-task'].value, 0, 'a task scores nothing on its own')
  eq(sit.objective['dracula-defeat'].value, HS.DEFAULTS.defeatValue, 'a defeat is worth defeatValue')
  eq(sit.objective['dracula-defeat'].enables[1].objective, 'win', 'each defeat lifts the win')
  local A0 = HS.adapter()
  eq(A0.rate({actions=4, space='Barn', items={}}, sit.objective.win, sit), 0, 'nobody is sent to work on the win itself')
  -- A template per Monster: the win, with that Monster first and the Villagers along the way.
  local tpls = A.templates(sit)
  eq(#tpls, 2, 'one plan shape per Monster'); eq(tpls[1].goal, 'win'); eq(tpls[2].steps[2], 'mummy-defeat', 'the Mummy first')
  eq(tpls[1].steps[1], 'villagers', 'the Villagers are a step of every plan while any are out')
  -- Frankenstein and the Bride are one Monster for the plan.
  sit = StrategyCore.situation(A, digest({monsters={{name='frankenstein', space='Graveyard'}, {name='bride', space='Dungeon'}}}))
  eq(#sit.objectives, 4, 'Frankenstein and the Bride: one task and one defeat (then the win and the Villagers)')
  eq(sit.objective.villagers.progress, 1, 'with nobody out, the Villagers objective is done (and stays listed)')
end

-- Task pieces read as the work left. -------------------------------------------------------------------------------
do
  eq(HS.tabletMoves(digest().tablet), 14, 'a fresh tablet: six scarabs off their spots')
  local solved = {}
  for k=1,6 do solved[tostring(k)] = {n=k, up=true} end
  eq(HS.tabletMoves(solved), 0, 'a solved tablet needs nothing')
  solved['3'].up = false
  eq(HS.tabletMoves(solved), 1, 'a scarab turned face down needs a move')
  local n = HS.boatItems(1)
  assert(n>=5 and n<=12, 'the boat needs several Items from the start: '..n)
  eq(HS.boatItems(#HorrifiedData.boatPath), 0, 'none at the lair')
end

-- The Monster deck's threat: each Monster's strikes from the cards not yet drawn, and the Terror expected. ----------
do
  local d = digest()
  local strikes = HS.strikes(d)
  local p = 0
  for _,e in ipairs(strikes.dracula) do p = p+e.p end
  -- Dracula strikes on his own cards and, while Frenzied, on every Fire symbol not passed on by a Frenzy card.
  local own, fire = 0, 0
  for _,card in pairs(HorrifiedData.monsterCards) do
    for _,who in ipairs(card.strike) do
      if who=='dracula' then own = own+1 elseif who=='frenzy' and card.event~='frenzy-and-walk' then fire = fire+1 end
    end
  end
  near(p, (own+fire)/30, 'Dracula strikes on his cards and the Fire symbols')
  -- Every card drawn: nothing left to strike.
  local all = {}
  for id in pairs(HorrifiedData.monsterCards) do all[#all+1] = id end
  eq(next(HS.strikes(digest({discard=all}))), nil, 'an empty deck strikes nobody')
  -- Nobody within reach: no Terror. A Villager next to the Mummy: some. A Hero holding three Items there instead: less.
  eq(HS.threat(d).total, 0, 'nobody within reach of a Monster')
  local villager = HS.threat(digest({villagers={{name='Prof. Pearson', space='South Junction'}}}))
  assert(villager.perMonster.mummy>0.05, 'a Villager next to the Mummy is in danger: '..villager.perMonster.mummy)
  local guarded = HS.threat(digest({heroes={{seat='Red', hero='mayor', space='South Junction', items={{colour='red', strength=1}, {colour='red', strength=1}, {colour='red', strength=1}}}},
    villagers={{name='Prof. Pearson', space='Church'}}}))
  assert(guarded.perMonster.mummy<villager.perMonster.mummy, 'a Hero with three Items in the way is hit instead, and blocks')
  near(HS.binomialAbove(2, 0, 0.5), 0.75, 'two dice, at least one hit'); near(HS.binomialAbove(3, 2, 0.5), 0.125, 'three hits of three')
end

-- The clock: the Monster cards over the Heroes, or fewer rounds when the Terror rate would reach the skull first. ---
do
  local A = HS.adapter()
  local c = A.clock(digest({cardsLeft=30}))
  -- No threat yet: the prior rate, 0.3 Terror a card, two Heroes: 7 over 0.6 a round.
  near(c.left, 7/(2*HS.DEFAULTS.terrorPerCard), 'Terror at the prior rate runs out before the cards')
  c = A.clock(digest({cardsLeft=4, terror=0}))
  eq(c.left, 3, 'four cards over two Heroes, plus the last Hero Phase')
end

-- The team plan through the planner, the words, and a person seen working on a Monster. ----------------------------
do
  local planner = HS.planner()
  local d = digest({heroes={
    {seat='Red', hero='mayor', space='Cave', items={{colour='red', strength=3}, {colour='red', strength=3}}},
    {seat='Blue', hero='scientist', space='Museum', items={{colour='yellow', strength=3}, {colour='yellow', strength=4},
      {colour='yellow', strength=4}, {colour='red', strength=5}, {colour='red', strength=4}}},
  }})
  local r = HS.update(planner, d)
  assert(r.plan, 'a plan')
  eq(r.intents.Red.monster, 'dracula', 'Red, at a coffin with red worth 6, takes Dracula')
  eq(r.intents.Blue.monster, 'mummy', 'Blue, at the Museum with the yellows and reds he needs, takes the Mummy')
  eq(r.intents.Red.colours[1], 'red', 'Red gathers red first')
  eq(r.line, 'I take Dracula; Blue takes the Mummy.', 'the plan in words from Red')
  eq(HS.line(r.plan, 'Blue', d), 'I take the Mummy; Red takes Dracula.', 'and from Blue')
  assert(r.ms<2000, 'planning took '..r.ms..' ms')
  -- Blue is a person who walks towards Dracula's coffins on two turns: Buddy takes that as Blue's task.
  local function turn(seat, blue, round)
    local x = digest({turn=seat, round=round, heroes={
      {seat='Red', hero='mayor', space='Cave', items={{colour='red', strength=3}, {colour='red', strength=3}}},
      {seat='Blue', hero='scientist', space=blue, person=true, items={{colour='yellow', strength=3}, {colour='yellow', strength=4}}},
    }})
    return HS.update(planner, x)
  end
  planner = HS.planner()
  turn('Blue', 'Museum', 1); turn('Red', 'Church', 1)
  r = turn('Blue', 'Church', 2)
  eq(r.intents.Blue.monster, 'mummy', 'one turn walking is not yet an intent')
  r = turn('Red', 'Graveyard', 2)
  eq(r.intents.Blue.monster, 'dracula', 'two turns walking towards the coffins: Blue is working on Dracula')
  eq(r.intents.Blue.because, 'fixed')
  eq(r.intents.Blue.target, 'dracula-task', 'the coffins, while any are left')
  -- A stated intent overrides what was seen.
  r = HS.update(planner, digest({turn='Red', round=2, heroes={
    {seat='Red', hero='mayor', space='Cave', items={}}, {seat='Blue', hero='scientist', space='Graveyard', person=true, items={}}}}),
    {Blue={monster='mummy'}})
  eq(r.intents.Blue.monster, 'mummy', 'what a person says wins over what Buddy saw')
end

-- The JSON entry point the Node side calls. -----------------------------------------------------------------------
do
  local J = Workshop.json
  local out = J.decode(HS.request(J.encode({match='m1', digest=digest()})))
  assert(out.ok, 'the request answers')
  assert(out.intents.Red and out.intents.Blue, 'an intent for each Hero')
  assert(out.threat.strikes.dracula, 'the strike table crosses over')
end

print('Horrified strategy tests passed')
