--- Serves the views in ~/views to the program of the windows: each line that comes is JSON with the `name` of a view and the `text` of a block, and gets a line back.
--- The program that calls this is made by the windows, with a `require` for each view there is.

local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Parts = require("lib.parts")
local Stream = require("cosmic.stream")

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
  for line in Stream.lines(Stream.from_fd(0), 64 << 20):each() do
    local call, _ = Json.decode_object(line)
    local name, text = Json.string_of((call or {})["name"]) or "", Json.string_of((call or {})["text"]) or ""
    local view = all[name]
    local out: {string: Json.Value} = { error = "no view " .. name }
    if view ~= nil then
      local fine, fault = pcall(function() out = drawn(view, text) end)
      if not fine then out = { error = tostring(fault) } end
    end
    assert(Fs.stdout:write(assert(Json.encode(out)) .. "\n"))
  end
end

return Views
