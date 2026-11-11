-- The protocol between Buddy's Node host and a table agent: one JSON request in, one JSON response out.
-- Game-independent. A game supplies ops = {op = function(request) -> response table}. Requests that change the
-- table carry a requestId; a repeated requestId returns the first result and does nothing else.
-- Version 1 is the default (Signal Run, Flamme Rouge). An agent on version 2 (docs/multi-seat.md) passes
-- opts = {version=2, anyVersion={hello=true}} so a client on either version can still ask hello what it speaks.
Workshop = Workshop or {}
local P = {}
Workshop.protocol = P
local J = Workshop.json
P.VERSION = 1
P.RECEIPT_LIMIT = 200
P.RECEIPT_OPS = {act=true, control=true}

local function reply(res, callId, version)
  res.protocol = version or P.VERSION
  if res.ok==nil then res.ok = true end
  if callId~=nil then res.callId = callId end
  return J.encode(res)
end

-- receipts = {byId={}, order={}}, kept by the caller so they survive the agent being loaded again.
function P.handle(receipts, ops, requestJson, opts)
  opts = opts or {}
  local version = opts.version or P.VERSION
  local function answer(res, callId) return reply(res, callId, version) end
  local okDecode, req = pcall(J.decode, requestJson)
  if not okDecode or type(req)~='table' then return answer({ok=false, error='The request was not valid JSON.'}) end
  local callId = req.callId
  local anyVersion = opts.anyVersion and type(req.op)=='string' and opts.anyVersion[req.op]
  if req.protocol~=version and not anyVersion then return answer({ok=false, error='This table agent speaks protocol '..version..'.'}, callId) end
  local handler = type(req.op)=='string' and ops[req.op]
  if not handler then return answer({ok=false, error='Unknown request: '..tostring(req.op)}, callId) end
  local id = P.RECEIPT_OPS[req.op] and req.requestId
  if id~=nil then
    if type(id)~='string' and type(id)~='number' then return answer({ok=false, error='requestId must be a string.'}, callId) end
    id = tostring(id)
    local seen = receipts.byId[id]
    if seen then
      local copy = {}
      for k,v in pairs(seen) do copy[k] = v end
      return answer(copy, callId)
    end
  elseif P.RECEIPT_OPS[req.op] then
    return answer({ok=false, error='This request needs a requestId.'}, callId)
  end
  local okRun, res = pcall(handler, req)
  if not okRun then return answer({ok=false, error='The table agent hit a problem: '..tostring(res)}, callId) end
  res = res or {}
  if id~=nil then
    local stored = {}
    for k,v in pairs(res) do stored[k] = v end
    if stored.ok==nil then stored.ok = true end
    receipts.byId[id] = stored
    receipts.order[#receipts.order+1] = id
    while #receipts.order>P.RECEIPT_LIMIT do receipts.byId[table.remove(receipts.order, 1)] = nil end
  end
  return answer(res, callId)
end
