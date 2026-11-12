-- Imperial Assault: the Core campaign's structure (missions/core-campaign.lua): the stages of the campaign log, the
-- story missions and which one follows which, the side, agenda and forced missions, and the finales.
dofile('tts/imperial-assault/missions/campaign.lua')
dofile('tts/imperial-assault/missions/core-campaign.lua')
local C, K = IACampaign, IACampaigns.core
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function list(t) return table.concat(t or {}, ' ') end

do -- the checker finds nothing wrong, and catches a broken copy
  eq(C.validate(K), nil, 'the Core campaign is sound')
  local function copy(t) if type(t)~='table' then return t end local o = {} for k,v in pairs(t) do o[k] = copy(v) end return o end
  local b = copy(K); b.missions['a-new-threat'].next.rebel = 'nowhere'
  yes(C.validate(b), 'a story mission leading to a mission that does not exist')
  b = copy(K); b.missions['captured'] = nil
  yes(C.validate(b), 'a forced mission named by an outcome must exist')
  b = copy(K); b.missions['fly-solo'].page = 4
  yes(C.validate(b), 'two missions on one page')
end

do -- the campaign log: eleven stages, threat rising from 2 to 6
  eq(#K.stages, 11)
  local kinds, threat = {}, {}
  for i,s in ipairs(K.stages) do kinds[i] = s.kind..(s.number or ''); threat[i] = s.threatLevel end
  eq(list(kinds), 'introduction side story1 side story2 side side story3 side story4 finale')
  eq(list(threat), '2 2 3 3 4 4 4 5 5 6 6')
  eq(K.stages[1].mission, 'aftermath'); eq(list(K.stages[4].itemTiers), '1 2'); eq(list(K.stages[7].itemTiers), '2 3')
  eq(K.stages[11].itemTiers, nil, 'no upgrade stage after the finale')
  eq(K.forcedThreat, 'previous', 'a forced mission takes the threat level of the mission before it')
  eq(K.timePeriod, 3)
  yes(K.logNote and K.logNote:find('one more side mission'), 'the second log sheet\'s extra side mission is noted, not guessed')
end

do -- the story: every path from Aftermath runs through four story missions to one of the two finales
  local paths = C.storyPaths(K)
  eq(#paths, 32, 'two ways on at each of five steps')
  local finales = {}
  for _,p in ipairs(paths) do
    eq(#p, 6, 'introduction, four story missions and a finale: '..list(p))
    eq(p[1], 'aftermath'); finales[p[6]] = true
    eq(K.missions[p[6]].kind, 'finale')
    for i=2,5 do eq(K.missions[p[i]].kind, 'story', p[i]) end
  end
  yes(finales['last-stand'] and finales['desperate-hour'], 'both finales can be reached')
  eq(C.next(K, 'aftermath', 'rebel'), 'a-new-threat'); eq(C.next(K, 'aftermath', 'imperial'), 'under-siege')
  eq(C.next(K, 'a-new-threat', 'imperial'), 'fly-solo')
  eq(C.next(K, 'under-siege', 'imperial', {earlyCapture=true}), 'fly-solo', 'four capture points before the end of round 6')
  eq(C.next(K, 'under-siege', 'imperial', {}), 'imperial-hospitality', 'otherwise Imperial Hospitality all the same')
  eq(C.next(K, 'chain-of-command', 'rebel'), 'last-stand'); eq(C.next(K, 'the-source', 'imperial'), 'desperate-hour')
  local _, forced = C.next(K, 'incoming', 'imperial'); eq(forced, 'captured', 'losing Incoming forces Captured')
  _, forced = C.next(K, 'drawn-in', 'imperial'); eq(forced, 'captured', 'so does losing Drawn In')
  _, forced = C.next(K, 'incoming', 'rebel'); eq(forced, nil)
end

do -- every one of the guide's thirty missions, each once, on its own page
  local count, kinds = 0, {}
  for id,m in pairs(K.missions) do count = count+1; kinds[m.kind] = (kinds[m.kind] or 0)+1; yes(m.name and m.page, id..' has a name and a page') end
  eq(count, 30)
  eq(kinds.introduction, 1); eq(kinds.story, 8); eq(kinds.finale, 2); eq(kinds.side, 18); eq(kinds.forced, 1)
  local colours = {}
  for _,m in pairs(K.missions) do if m.kind=='side' then colours[m.deck] = (colours[m.deck] or 0)+1 end end
  eq(colours.red, 6, 'one red side mission for each Core hero'); eq(colours.green, 4); eq(colours.grey, 4); eq(colours.agenda, 4)
  eq(K.missions['means-of-production'].agendaSet, 'Imperial Industry')
  eq(K.sideDeck.green, 4); eq(K.sideDeck.grey, 4); eq(K.sideDeck.activeAfterIntroduction, 2)
end

print('Imperial Assault campaign tests passed')
