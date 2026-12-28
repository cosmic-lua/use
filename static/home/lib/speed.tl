--- Records how long things take, in the file that `Measure` reads.

local Clock = require("cosmic.clock")
local Json = require("cosmic.json")
local Measure = require("cosmic.measure")

local record Speed
end

--- Records the time from this call until the end of the block, as `name`.
function Speed.span(name: string): Measure.Span
  return Measure.span(name)
end

--- Stores the records of the page and its worker (measure.js), as this program stores its own.
function Speed.store(data: string)
  local all, _ = Json.decode(data)
  for _, value in ipairs(Json.array_of(all) or {}) do
    local one = Json.object_of(value) or {}
    local more: mut {string: string | number | boolean} = {}
    for key, held in pairs(Json.object_of(one["more"]) or {}) do
      if held is string or held is number or held is boolean then more[key] = held end
    end
    Measure.add({ kind = Json.string_of(one["kind"]) or "", name = Json.string_of(one["name"]) or "", ms = Json.number_of(one["ms"]), at = Json.integer_of(one["at"]),
      failed = one["failed"] == true, more = if next(more) ~= nil then more else nil end })
  end
  -- The page can close before anything else is recorded.
  Measure.flush()
end

--- Records that a command took from `began` until now. `name` is its first word, so that all runs of a command are counted together.
function Speed.took(kind: string, line: string, began: integer, failed: boolean)
  -- Skip the variables that are set for it, as their values can be secret.
  local rest = line
  while true do
    local value = rest:match("^%s*[%a_][%w_]*=(.*)$")
    if value == nil then break end
    rest = value
    while true do
      local left = rest:match('^"[^"]*"(.*)$') or rest:match("^'[^']*'(.*)$") or rest:match("^[^%s;|&<>()\"']+(.*)$")
      if left == nil then break end
      rest = left
    end
    rest = rest:gsub("^[%s;|&]+", "")
  end
  Measure.add({ kind = kind, name = rest:match("^%s*([^%s;|&<>()]+)") or "sh", ms = (Clock.monotonic_ns() - began) / 1000000, failed = failed })
end

return Speed
