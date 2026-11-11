-- Survey-only agent: TTSBuddySurvey.page(requestJson) returns one page of the table survey as JSON. It defines no
-- event handlers, UI or other globals, so a Workshop mod's own scripts carry on untouched, and it is not
-- TTSBuddy, so Buddy's table recogniser never takes it for a game agent. Request: {"cursor":1, "maxBytes":48000,
-- "contents":false, "text":false, "callId":...}. Never raises.
TTSBuddySurvey = TTSBuddySurvey or {}

function TTSBuddySurvey.page(requestJson)
  local okRun, out = pcall(function()
    local req = Workshop.json.decode(requestJson)
    if type(req)~='table' then error('The request was not a JSON object.') end
    local page = Workshop.survey.page(Workshop.tts(), req)
    page.ok, page.callId = true, req.callId
    return Workshop.json.encode(page)
  end)
  if okRun then return out end
  local message = string.gsub(tostring(out), '[%c"\\]', ' ')
  return '{"ok":false,"error":"'..message..'"}'
end
