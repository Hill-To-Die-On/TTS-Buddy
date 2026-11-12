-- The Imperial Assault 3D table as the agent needs it, on the fake TTS (test/fake-tts.lua): the four objects the agent
-- checks for (Black's hand zone, the games master's fog of war, the Core Set bag, the dice tray), spawnObject for
-- Buddy's own pieces (pawns, blocks, 3D text, its board of buttons), and the mod's tracker functions, which only
-- answer the games master's colour, Black, as the mod's do. opts.bare leaves the mod's objects out.
function FakeTTS.imperialAssault(P, opts)
  opts = opts or {}
  opts.players = opts.players or {{color='Blue', host=true}}
  local W = FakeTTS.new(opts)
  if not opts.bare then
    W.make{guid=P.seats.Black.hand, type='Scripting', name='HandTrigger', pos={x=-28.48, y=3, z=-102.19}}
    W.make{guid=P.gmArea.fog, type='Scripting', name='FogOfWarTrigger', pos={x=35.36, y=3, z=-70.61}}
    W.make{guid=P.campaignBags[1].guid, type='Bag', name='Custom_Model_Bag', pos={x=60, y=1, z=-60}, contents={}}
    W.make{guid=P.pieces.diceTray, type='Tile', name='Custom_Tile', pos={x=40, y=1, z=-40}, locked=true}
  end
  W.mod = {threat=0, round=1, level=2, calls={}}
  W.spawned = {}
  local function decorate(obj)
    obj.setName = function(n) obj.nickname = n; return true end
    obj.setDescription = function(d) obj.description = d; return true end
    obj.setColorTint = function(c) obj.tint = c; return true end
    obj.setLock = function(v) obj.locked = v; return true end
    obj.buttonList = {}
    obj.createButton = function(b) obj.buttonList[#obj.buttonList+1] = b; return true end
    obj.clearButtons = function() obj.buttonList = {}; return true end
    obj.getButtons = function() return obj.buttonList end
    obj.TextTool = {setValue=function(v) obj.text = v; return true end, setFontSize=function(n) obj.fontSize = n; return true end}
    return obj
  end
  function W.installIA()
    W.install()
    spawnObject = function(spec)
      local obj = decorate(W.make{type=spec.type, pos=spec.position, rot=spec.rotation})
      W.spawned[#W.spawned+1] = obj
      return obj
    end
    if not opts.noTrackers then
      local M = W.mod
      local function gm(player, name) M.calls[#M.calls+1] = name..':'..tostring(player and player.color); return player and player.color=='Black' end
      getThreat = function() return M.threat end
      getRound = function() return M.round end
      getThreatLevel = function() return M.level end
      ThreatAdd = function(p) if gm(p, 'ThreatAdd') then M.threat = math.min(20, M.threat+1) end end
      ThreatSub = function(p) if gm(p, 'ThreatSub') then M.threat = math.max(0, M.threat-1) end end
      ThreatLevelAdd = function(p) if gm(p, 'ThreatLevelAdd') then M.level = M.level%6+1; if M.level<2 then M.level = 2 end end end
      EndofRound = function(p) if gm(p, 'EndofRound') then M.round = M.round+1; M.threat = math.min(20, M.threat+M.level) end end
    else
      getThreat, getRound, getThreatLevel, ThreatAdd, ThreatSub, ThreatLevelAdd, EndofRound = nil, nil, nil, nil, nil, nil, nil
    end
  end
  -- Pieces Buddy spawned, by name.
  function W.named(name)
    for _,o in ipairs(W.objects) do if o.nickname==name then return o end end
  end
  return W
end
