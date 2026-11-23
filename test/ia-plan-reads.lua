-- Imperial Assault: the opponent model wired into both team plans (strategy S6, docs/strategy.md section 5, "Wired into
-- the plans"). With IAMatch.new{reads=true}, each side's planner keeps an opponent model (IAReads.forPlanner, fed
-- IAReads.publicView) beside IARebelPlan.update, and the reads move its plan by bounded factors
-- (StrategyOpponent.bias): the Empire guards harder what the Rebels are read as going for and hunts the read runner;
-- the Rebels count a step the Empire is read as guarding as slower, and a hunt on figures read low or alone as faster.
-- Off by default. Pure Lua, offline.
local IDS = {'aftermath', 'target-of-opportunity'}
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile('tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel', 'match'}) do dofile('tts/imperial-assault/player/'..f..'.lua') end
for _,f in ipairs({'tts/strategy/core.lua', 'tts/strategy/explain.lua', 'tts/strategy/opponent.lua',
  'tts/imperial-assault/strategy/roles.lua', 'tts/imperial-assault/strategy/situation.lua',
  'tts/imperial-assault/strategy/rebel-plan.lua', 'tts/imperial-assault/strategy/imperial-plan.lua',
  'tts/imperial-assault/strategy/reads.lua'}) do dofile(f) end
local T, M, C, O, R, RP, IP = IATactics, IAMatch, StrategyCore, StrategyOpponent, IAReads, IARebelPlan, IAImperialPlan

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end
local function near(a, b, what) if math.abs(a-b)>1e-9 then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end

local function match(id, heroes, extra)
  local o = {mission=IAMissions[id], heroes=heroes, seed=1}
  for k,v in pairs(extra or {}) do o[k] = v end
  return M.new(o)
end
local function place(m, at)
  for id in pairs(at) do m.s.figures[id].x, m.s.figures[id].y = -9, -9 end
  for id,xy in pairs(at) do m.s.figures[id].x, m.s.figures[id].y = xy[1], xy[2] end
end
local function with(base, extra)
  local out = {}
  for k,v in pairs(base) do out[k] = v end
  for k,v in pairs(extra) do out[k] = v end
  return out
end
-- Target of Opportunity's Imperial figures where they start (as test/ia-reads.lua's table of positions)
local TOO_IMPERIAL = {['stormtrooper-1']={8,1}, ['stormtrooper-2']={7,5}, ['stormtrooper-3']={10,5}, ['officer-1']={14,7},
  ['probeDroid-1']={14,10}}
-- A model for side, fed the public view before and after the figures move.
local function readModel(m, side, before, after)
  local model = R.model(side)
  place(m, before); R.update(model, R.publicView(m))
  place(m, after); R.update(model, R.publicView(m))
  return model
end

do -- off by default: no opponent model on either planner, and the plans are as S4 and S5 made them
  local m = match('aftermath', {'fenn', 'gaarkhan'}, {plan=true, imperialPlan=true})
  eq(m.reads, false, 'reads off unless asked')
  for _=1,6 do M.step(m) end
  eq(m.plans.rebel.opponent, nil, 'no Rebel opponent model')
  eq(m.plans.imperial.opponent, nil, 'no Imperial opponent model')
  -- reads=true: each planner keeps its own model, fed beside each update
  local m2 = match('aftermath', {'fenn', 'gaarkhan'}, {plan=true, imperialPlan=true, reads=true})
  eq(m2.reads, true)
  for _=1,6 do M.step(m2) end
  local rm, im = m2.plans.rebel.opponent, m2.plans.imperial.opponent
  yes(rm and im and rm~=im, 'each planner has a model of its own')
  eq(rm.side, 'rebel'); eq(im.side, 'imperial')
  yes(#rm.history>0 and #im.history>0, 'both models have read')
  yes(#m2.plans.rebel.readTimes>0 and #m2.plans.imperial.readTimes>0, 'the reads are timed')
  -- reads for one side: only that side's planner gets a model
  local m4 = match('aftermath', {'fenn', 'gaarkhan'}, {plan=true, imperialPlan=true, reads='imperial'})
  for _=1,6 do M.step(m4) end
  yes(m4.plans.imperial.opponent and not m4.plans.rebel.opponent, 'reads=\'imperial\': the Empire\'s planner only')
  yes(not pcall(match, 'aftermath', {'fenn'}, {reads='both'}), 'an unknown reads value is refused')
  -- reads without a planner reads nothing
  local m3 = match('aftermath', {'fenn', 'gaarkhan'}, {reads=true})
  for _=1,3 do M.step(m3) end
  eq(m3.plans.rebel, nil)
end

do -- the Empire: a guard on what the Rebels are read as going for is worth more, and raises the hold more
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'}, {imperialPlan=true})
  local model = readModel(m, 'imperial', with(TOO_IMPERIAL, {jyn={8,4}, gaarkhan={7,4}}),
    with(TOO_IMPERIAL, {jyn={12,8}, gaarkhan={11,7}}))
  eq(model.reads.top, 'interact:terminal', 'the heroes are read as going for the terminal')
  eq(model.reads.runner, 'jyn', 'Jyn leads')
  local b = O.bias(model, 'interact:terminal')
  yes(b>1 and b<=1+O.DEFAULTS.bound+1e-12, 'a bounded bias above 1, got '..tostring(b))
  local bare, read = IP.new(), IP.new()
  read.opponent = model
  local cb = bare.adapter.read(M.planView(m, 'imperial'))
  local cr = read.adapter.read(M.planView(m, 'imperial'))
  local gb, gr = cb.obj['protect:interact:terminal'], cr.obj['protect:interact:terminal']
  yes(gb and gr, 'a guard on the terminal either way')
  near(gr.value, gb.value*b, 'the guard on the read objective is worth bias times more')
  local fb, fr = gb.enables[1].factor, gr.enables[1].factor
  near(fr, 1+(fb-1)*b, 'and raises the hold by bias times more')
  -- a guard on what the Rebels are not read as going for is unchanged
  for id,o in pairs(cb.obj) do
    if o.kind=='protect' and id~='protect:interact:terminal' and O.weight(model, o.of)==0 then
      near(cr.obj[id].value, o.value, id..' unchanged')
    end
  end
  -- the read runner is the priority target, when nobody carries a token
  local h = cr.obj['hunt:runner']
  yes(h, 'a runner hunted')
  eq(h.runner, 'jyn', 'the read runner')
  eq(h.runnerWhy, 'read', 'because the board shows her leading')
  near(h.value, cb.obj['hunt:runner'].value*b, 'worth the bias of what she leads on')
  -- the planner plans with it, and its plan's focus is the read runner
  RP.update(read, M.planView(m, 'imperial'))
  eq(IP.team(read).focus, 'jyn')
  eq(IP.team(read).focusWhy, 'read')
end

do -- the Rebels: a step the Empire is read as guarding is counted slower, by the bias at most
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'}, {plan=true})
  local model = readModel(m, 'rebel', with(TOO_IMPERIAL, {jyn={8,3}, gaarkhan={7,3}}),
    with(TOO_IMPERIAL, {jyn={8,3}, gaarkhan={7,3}, ['stormtrooper-1']={12,8}, ['stormtrooper-2']={12,7}, ['stormtrooper-3']={13,9}}))
  eq(model.reads.top, 'protect:interact:terminal', 'the Stormtroopers are read as guarding the terminal')
  local b = O.bias(model, 'protect:interact:terminal')
  yes(b>1 and b<=1+O.DEFAULTS.bound+1e-12, 'a bounded bias, got '..tostring(b))
  local bare, read = RP.new(), RP.new()
  read.opponent = model
  local view = M.planView(m, 'rebel')
  local cb, cr = bare.adapter.read(view), read.adapter.read(view)
  local terminal, cell = cb.obj['interact:terminal'], cb.obj['open:cell-door']
  yes(terminal and cell, 'the terminal and the Cell door')
  local piece = cb.pieces[1]
  local rb = bare.adapter.rate(piece, terminal, nil, nil)
  local rr = read.adapter.rate(cr.pieces[1], cr.obj['interact:terminal'], nil, nil)
  yes(rb>0, 'Jyn can work the terminal')
  near(rr, rb/b, 'slower by the bias on the guarded terminal')
  -- an unguarded step is unchanged
  near(read.adapter.rate(cr.pieces[1], cr.obj['open:cell-door'], nil, nil), bare.adapter.rate(piece, cell, nil, nil), 'the Cell door unchanged')
  -- travel and risk are the adapter's own
  local _, tb, kb = bare.adapter.rate(piece, terminal, nil, nil)
  local _, tr, kr = read.adapter.rate(cr.pieces[1], cr.obj['interact:terminal'], nil, nil)
  near(tr, tb, 'travel unchanged'); near(kr, kb, 'risk unchanged')
end

do -- the Rebels: a hunt on Imperial figures the reads mark low or alone is counted faster, by the bound at most
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'}, {plan=true})
  -- the officer one hit from defeat
  local officer = m.s.figures['officer-1']
  officer.damage = T.stat(officer, 'health')-1
  local model = readModel(m, 'rebel', with(TOO_IMPERIAL, {jyn={8,3}, gaarkhan={7,3}}), with(TOO_IMPERIAL, {jyn={8,3}, gaarkhan={7,3}}))
  local read = RP.new()
  read.opponent = model
  local view = M.planView(m, 'rebel')
  local ctx = read.adapter.read(view)
  -- a hunt of the officer, and one of two Stormtroopers
  local alone = {id='hunt:test-officer', kind='hunt', figures={'officer-1'}, place=T.squaresOf(officer), progress=0}
  local pair = {id='hunt:test-pair', kind='hunt', figures={'stormtrooper-2', 'stormtrooper-3'},
    place=T.squaresOf(m.s.figures['stormtrooper-2']), progress=0}
  yes(model.reads.figures['officer-1'].low, 'the officer is read as low')
  local base = RP.readFactor(model, alone)
  near(base, 1+O.DEFAULTS.bound, 'every figure of the hunt alone or low: the whole bound')
  local share = 0
  for _,fid in ipairs(pair.figures) do local f = model.reads.figures[fid] if f.low or f.isolated then share = share+1 end end
  near(RP.readFactor(model, pair), 1+O.DEFAULTS.bound*share/2, 'a share of them: that share of the bound')
  eq(RP.readFactor(model, ctx.obj['interact:terminal']), 1, 'a step that is not a hunt: no factor')
  eq(RP.readFactor(nil, alone), 1, 'no model: no factor')
end

do -- a changed read re-plans; the same read keeps the plan
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'}, {imperialPlan=true})
  local p = IP.new()
  place(m, with(TOO_IMPERIAL, {jyn={8,4}, gaarkhan={7,4}}))
  R.forPlanner(p, R.publicView(m))
  RP.update(p, M.planView(m, 'imperial'))
  local made = p.made
  R.forPlanner(p, R.publicView(m))
  RP.update(p, M.planView(m, 'imperial'))
  eq(p.made, made, 'the same board and the same read: no new plan')
  place(m, with(TOO_IMPERIAL, {jyn={12,8}, gaarkhan={11,7}}))
  R.forPlanner(p, R.publicView(m))
  eq(p.opponent.reads.top, 'interact:terminal')
  RP.update(p, M.planView(m, 'imperial'))
  eq(p.made, made+1, 'a new read: a new plan')
end

print('Imperial Assault plans with reads tests passed')
