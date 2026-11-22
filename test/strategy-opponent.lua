-- Checks on the shared opponent model (tts/strategy/opponent.lua), phase S6 of docs/strategy.md (section 5): reads of
-- the current position kept only from what a game calls public, tendencies given from memory and checked, and a
-- tendency moving an estimate by no more than its stated bound. All on a toy game written here; no game's files.
-- src/run-lua.js passes the files in tts/strategy/files.json as arguments, in order; run by hand, it loads them.
local files = {...}
if #files==0 then files = {'tts/strategy/core.lua', 'tts/strategy/explain.lua', 'tts/strategy/opponent.lua'} end
for _,file in ipairs(files) do dofile(file) end
local O = StrategyOpponent
local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end
local function render(v)
  if type(v)=='number' then return string.format('%.6g', v) end
  if type(v)~='table' then return tostring(v) end
  local ks = {}
  for k in pairs(v) do ks[#ks+1] = k end
  table.sort(ks, function(a, b) return tostring(a)<tostring(b) end)
  local out = {}
  for _,k in ipairs(ks) do out[#out+1] = tostring(k)..'='..render(v[k]) end
  return '{'..table.concat(out, ',')..'}'
end

-- A toy game half: a line of squares, each side's pieces at a square, and goals at squares. A view holds the round,
-- the pieces and, for its own side, a hand nobody else may see. The public part is the round and the pieces.
local function toy()
  local g = {id='toy', tendencies={'rush', 'careful'}}
  function g.public(view)
    if type(view)~='table' then return nil, 'no view' end
    local out = {round=view.round, pieces={}, goals={}}
    for i,p in ipairs(view.pieces or {}) do out.pieces[i] = {id=p.id, side=p.side, at=p.at} end
    for i,x in ipairs(view.goals or {}) do out.goals[i] = x end
    return out
  end
  function g.snapshot(model, pub)
    local at = {}
    for _,p in ipairs(pub.pieces) do at[p.id] = p.at end
    return {round=pub.round, at=at}
  end
  -- what the other side goes for: the goal its pieces walked towards since the oldest snapshot kept
  function g.read(model, pub)
    local before = model.history[1]
    local score = {}
    for _,p in ipairs(pub.pieces) do
      if p.side~=model.side and before and before.at[p.id] then
        for _,x in ipairs(pub.goals) do
          local d = math.abs(before.at[p.id]-x)-math.abs(p.at-x)
          if d>0 then score[x] = (score[x] or 0)+d end
        end
      end
    end
    local best, top = 0, nil
    for _,x in ipairs(pub.goals) do if (score[x] or 0)>best then best, top = score[x], x end end
    return {top=top, rush=O.adjust(model, 'rush', 0.5)}
  end
  function g.facts(model, before, now)
    if not before then return {} end
    local out = {}
    for id,x in pairs(now.at) do
      if before.at[id] and before.at[id]~=x then out[#out+1] = {kind='moved', side='other', round=now.round, figure=id} end
    end
    table.sort(out, function(a, b) return a.figure<b.figure end)
    return out
  end
  return g
end

local function view(round, hand, atA, atB)
  return {round=round, hand=hand, goals={0, 10}, pieces={{id='a', side='me', at=atA}, {id='b', side='other', at=atB}}}
end

do -- settings: merged and checked like the core's
  local set = assert(O.settings())
  eq(set.bound, 0.2, 'the default bound is a fifth')
  eq(set.minSeen, 5)
  yes(not O.settings({bound=0.9}), 'a bound above the most any tendency may move an estimate is refused')
  yes(not O.settings({nonsense=1}), 'an unknown setting is refused')
  yes(not O.settings({bound=-1}), 'a negative bound is refused')
end

do -- the pure rule: an estimate moves by at most bound times its size, whatever the lean says
  for _,lean in ipairs({-1e9, -1, -0.5, 0, 0.3, 1, 7, 1e9, 0/0, math.huge, -math.huge}) do
    for _,bound in ipairs({0, 0.05, 0.2, 0.5, 3, -1, 0/0}) do
      for _,estimate in ipairs({0, 0.5, 1, 12, -4, 1000}) do
        local moved = O.move(estimate, lean, bound)
        yes(moved==moved, 'a number back')
        local cap = math.min(math.max(bound==bound and bound or 0, 0), O.MAX_BOUND)
        yes(math.abs(moved-estimate)<=cap*math.abs(estimate)+1e-12,
          'lean '..tostring(lean)..', bound '..tostring(bound)..': '..estimate..' moved to '..moved)
      end
    end
  end
  eq(O.move(0.5, 1, 0.2), 0.6, 'a full lean moves by the whole bound')
  eq(O.move(0.5, -1, 0.2), 0.4)
  eq(O.move('x', 1, 0.2), 'x', 'something that is not a number is left alone')
end

do -- reads come from the public part of a view only, and the model keeps history and facts
  local m = O.new(toy(), 'me')
  O.update(m, view(1, {'secret card'}, 5, 5))
  local r = O.update(m, view(1, {'another secret'}, 5, 8))
  eq(r.top, 10, 'the other side walked towards 10')
  eq(#m.history, 2, 'one public snapshot a call')
  local facts = O.facts(m)
  eq(#facts, 1); eq(facts[1].kind, 'moved'); eq(facts[1].figure, 'b')
  eq(#O.facts(m, true), 1, 'taken')
  eq(#O.facts(m), 0, 'and gone once taken')
  -- the same public sequence with other hands gives the same model
  local m2 = O.new(toy(), 'me')
  O.update(m2, view(1, {'nothing like it'}, 5, 5))
  O.update(m2, view(1, nil, 5, 8))
  eq(render({m2.reads, m2.history}), render({m.reads, m.history}), 'hidden hands change nothing')
  -- the history is bounded
  for i=1,20 do O.update(m, view(1, nil, 5, 8)) end
  eq(#m.history, O.DEFAULTS.keep, 'only the last few snapshots are kept')
  -- reads are handed out as copies
  local copy = O.reads(m)
  copy.top = 'changed'
  yes(O.reads(m).top~='changed', 'a copy, not the model\'s own')
end

do -- tendencies: only the seat's own side's, checked, used once seen often enough, and bounded
  local m = O.new(toy(), 'me')
  local ok, why = O.tendencies(m, {schema=1, game='toy', side='other', tendencies={rush={lean=1, seen=50, bound=0.2}}})
  yes(not ok and why:find('side'), 'a seat never takes the other side\'s tendencies: '..tostring(why))
  yes(not O.tendencies(m, {schema=1, game='chess', side='me', tendencies={}}), 'nor another game\'s')
  yes(not O.tendencies(m, {schema=1, game='toy', side='me', tendencies={hand={lean=1, seen=9, bound=0.2}}}), 'nor a name the game does not know')
  yes(not O.tendencies(m, {schema=1, game='toy', side='me', tendencies={rush={lean='high', seen=9, bound=0.2}}}), 'nor a lean that is not a number')
  -- too few observations: drafted, not used
  assert(O.tendencies(m, {schema=1, game='toy', side='me', tendencies={rush={lean=1, seen=4, bound=0.2}}}))
  eq(O.adjust(m, 'rush', 0.5), 0.5, 'a tendency seen 4 times moves nothing')
  eq(O.lean(m, 'rush'), 0)
  -- enough: it moves the estimate, never beyond its bound or the model's
  assert(O.tendencies(m, {schema=1, game='toy', side='me', tendencies={rush={lean=1, seen=12, bound=0.2}, careful={lean=-1, seen=12, bound=0.9}}}))
  eq(O.adjust(m, 'rush', 0.5), 0.6, 'a full lean moves the estimate by its bound')
  local c = O.adjust(m, 'careful', 0.5)
  yes(math.abs(c-0.5)<=0.2*0.5+1e-12, 'a stated bound above the model\'s is held to the model\'s: '..c)
  eq(O.adjust(m, 'unknown', 0.5), 0.5, 'an unknown name moves nothing')
  -- the reads use them through adjust
  O.update(m, view(1, nil, 5, 5))
  eq(O.update(m, view(1, nil, 5, 8)).rush, 0.6, 'a read moved by a tendency')
end

do -- the weight and bias of an objective in the reads, for the evaluation
  local m = O.new(toy(), 'me')
  m.reads = {goingFor={{objective='door', weight=0.75}, {objective='terminal', weight=0.25}}}
  eq(O.weight(m, 'door'), 0.75); eq(O.weight(m, 'nowhere'), 0)
  eq(O.bias(m, 'door'), 1+0.2*0.75, 'a bias of at most the bound')
  eq(O.bias(m, 'nowhere'), 1)
  m.reads = nil
  eq(O.bias(m, 'door'), 1, 'no reads, no bias')
end

do -- a game whose public call refuses a view: no read, no snapshot
  local g = toy()
  g.public = function(v) return nil, 'not public' end
  local m = O.new(g, 'me')
  local r, why = O.update(m, view(1, nil, 5, 5))
  eq(r, nil); eq(why, 'not public'); eq(#m.history, 0)
end

print('Strategy opponent model tests passed')
