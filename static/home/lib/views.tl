--- Serves the views in /use/views to apps/windows/main.tl. Each input line is JSON with the `name` of a view, the `text` of a block and the time `zone` of
--- the person, and gets one line in return. The first line of all says that the views are compiled.
--- apps/windows/main.tl generates the program that calls this function, with a `require` for each view.

local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Parts = require("lib.parts")
local Shown = require("lib.shown")
local Stream = require("cosmic.stream")
local Time = require("cosmic.time")

local record Views end

local function drawn(view: Parts.View, text: string): {string: Json.Value}
  local node = view(text)
  local values: mut {string: Json.Value} = {}
  for name, value in pairs(Parts.values(node)) do
    values[name] = value
  end
  local fields: mut {Json.Value} = {}
  for i, one in ipairs(Parts.fields(node)) do
    fields[i] = { name = one.name, from = one.from, was = one.was }
  end
  return { html = Parts.html(node), values = values, fields = Json.array(fields) }
end

function Views.serve(all: {string: Parts.View})
  assert(Fs.stdout:write('{"ready":true}\n'))
  for line in Stream.lines(Stream.from_fd(0), 64 << 20):each() do
    local call, _ = Json.decode_object(line)
    local name, text = Json.string_of((call or {})["name"]) or "", Json.string_of((call or {})["text"]) or ""
    local zone, _ = Time.zone(Json.string_of((call or {})["zone"]) or "UTC")
    Shown.zone = zone or Time.UTC
    local view = all[name]
    local out: {string: Json.Value} = { error = "there is no view " .. name }
    if view ~= nil then
      local fine, fault = pcall(function() out = drawn(view, text) end)
      if not fine then out = { error = tostring(fault) } end
    end
    assert(Fs.stdout:write(assert(Json.encode(out)) .. "\n"))
  end
end

return Views
