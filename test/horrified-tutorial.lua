-- Horrified lessons for the shared tutorial runner (tts/horrified/tutorial.lua): every lesson can be finished, the
-- text is short and in Buddy's own words, and each practice step is checked by the real rules logic.
dofile('tts/horrified/data.lua')
dofile('tts/horrified/rules.lua')
dofile('tts/horrified/actions.lua')
dofile('tts/tutorial.lua')
dofile('tts/horrified/tutorial.lua')
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local HT = HorrifiedTutorial
local EM_DASH = string.char(226, 128, 148)

local function pick(t, pred, what)
  for n,c in ipairs(HT.choices(t)) do if pred(c) then return n, c end end
  error('no choice for '..what..' in step '..Tutorial.view(t).id)
end
local function try(t, pred, what) local n = pick(t, pred, what); assert(HT.attempt(t, n), what..' is offered and tried') end
local function has(text, part) return type(text)=='string' and string.find(text, part, 1, true)~=nil end

local t = Tutorial.start('horrified', 'tutorial-1')
assert(t, 'Horrified has lessons')
local seen, practice, ids = {}, 0, {}
while Tutorial.view(t).status~='complete' do
  local v = Tutorial.view(t)
  ids[#ids+1] = v.id
  assert(#v.title>0 and #v.text>0, v.id..' has a title and text')
  assert(#v.text<=400, v.id..' is under 400 characters ('..#v.text..')')
  assert(not has(v.text, EM_DASH) and not has(v.title, EM_DASH), v.id..' has no em dash')
  if v.step==1 then assert(has(v.text, 'drafted') and has(v.text, 'rulebook'), 'the first lesson says the rules are drafted and the rulebook is the authority') end
  if v.needsPractice then
    practice = practice+1
    assert(v.hint and #v.hint>0, v.id..' has a hint')
    assert(#HT.choices(t)>=2, v.id..' offers a real choice')
    assert(not Tutorial.next(t), 'practise before moving on')
  else
    eq(#HT.choices(t), 0, v.id..' offers no choices')
  end
  local p = t.practice
  if v.id=='villagers' then
    try(t, function(c) return c.action.type=='move' and not c.action.with end, 'a move without Renfield')
    eq(Tutorial.view(t).practiceDone, false); eq(t.practice.villagers.Renfield, 'Church', 'the position resets after a wrong move')
    assert(has(Tutorial.view(t).feedback, 'Renfield'), 'the feedback says why')
    try(t, function(c) return c.action.type=='guide' and c.action.villager=='Renfield' and c.action.to=='Hospital' end, 'guiding Renfield home')
    eq(Tutorial.view(t).practiceDone, true); eq(t.practice.villagers.Renfield, nil, 'Renfield is safe, by the rules')
    eq(#t.practice.heroes[1].perks, 2, 'and the Mayor drew a Perk')
  elseif v.id=='dracula' then
    try(t, function(c) return c.action.type=='move' end, 'walking away')
    eq(Tutorial.view(t).practiceDone, false); eq(t.practice.smashed, 0)
    for _,c in ipairs(HT.choices(t)) do if c.action.type=='advance' then for _,id in ipairs(c.action.items) do eq(t.practice.items[id].colour, 'red', 'only red Items are offered for a coffin') end end end
    try(t, function(c) return c.action.type=='advance' end, 'smashing the coffin')
    eq(Tutorial.view(t).practiceDone, true); eq(t.practice.smashed, 1, 'the rules smashed it'); eq(t.practice.coffins.Cave, nil)
  elseif v.id=='creature' then
    try(t, function(c) return c.action.type=='advance' and t.practice.items[c.action.items[1]].colour=='red' end, 'the red Item')
    eq(Tutorial.view(t).practiceDone, false); eq(t.practice.boat, 1, 'the boat is back at the start')
    assert(has(Tutorial.view(t).feedback, 'blue'), 'the feedback points at blue')
    try(t, function(c) return c.action.type=='advance' and t.practice.items[c.action.items[1]].colour=='blue' end, 'the blue Item')
    eq(Tutorial.view(t).practiceDone, true); eq(t.practice.boat, 4, 'the rules moved the boat to the first blue cross')
  elseif v.id=='hits' then
    local start = t.practice.terror
    try(t, function(c) return c.action=='yield' end, 'being defeated')
    eq(Tutorial.view(t).practiceDone, false); eq(t.practice.terror, start, 'the position resets'); eq(#t.practice.heroes[1].items, 2)
    assert(has(Tutorial.view(t).feedback, 'Terror'), 'the feedback mentions Terror')
    try(t, function(c) return c.action=='block' end, 'blocking')
    eq(Tutorial.view(t).practiceDone, true); eq(t.practice.terror, start, 'Terror did not rise')
    eq(#t.practice.heroes[1].items, 1, 'one Item was discarded'); eq(t.practice.heroes[1].space, 'Crypt', 'the Mayor is still on the board')
  end
  seen[v.id] = true
  assert(Tutorial.next(t), 'moving on from '..v.id)
end
eq(#ids, 12, 'twelve lessons'); eq(practice, 4, 'four practice steps')
for _,id in ipairs({'drafted', 'goal', 'turn', 'villagers', 'items', 'dracula', 'creature', 'monsters', 'hits', 'terror', 'perks', 'ready'}) do assert(seen[id], 'a lesson on '..id) end
assert(not HT.attempt(t, 1), 'nothing to practise once complete')
-- A second run starts afresh: practice positions are rebuilt, not shared.
local again = Tutorial.start('horrified', 'tutorial-2')
for _=1,3 do Tutorial.next(again) end
eq(Tutorial.view(again).id, 'villagers'); eq(again.practice.villagers.Renfield, 'Church')
print('Horrified tutorial tests passed')
