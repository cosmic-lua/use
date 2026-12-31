--- What the number of a column and the letter of a window show.

local Host = require("lib.host")
local Lines = require("lib.lines")

local record Signs
  record Window
    id: string
    name: string
    --- The state that its program reports (lib/state.tl), or "".
    state: string
  end
  record Column
    id: string
    windows: {Window}
  end
end

--- The states that a sign shows, the most urgent first. A person does not have to know about a program that is `idle`.
local URGENT <const>: {string} = { "blocked", "error", "working", "done" }
local WORDS <const>: {string: string} = { blocked = " waits for you", error = " failed", working = " works", done = " is done" }

--- Returns the sign of each column and of each window by its id. A column has the most urgent state of its windows, in view or not.
function Signs.of(columns: {Signs.Column}): {string: Host.Sign}
  local out: mut {string: Host.Sign} = {}
  for i, column in ipairs(columns) do
    local has: mut {string: boolean} = {}
    local all: mut {string} = {}
    for n, one in ipairs(column.windows) do
      has[one.state] = true
      all[n] = (if one.name ~= "" then one.name else "a window without a name" end) .. (WORDS[one.state] or "")
      out[one.id] = { state = if WORDS[one.state] ~= nil then one.state else nil end, about = Lines.letter(n) .. ": " .. all[n]! }
    end
    local first: string? = nil
    for _, state in ipairs(URGENT) do
      if first == nil and has[state] == true then first = state end
    end
    out[column.id] = { state = first, about = tostring(i) .. ": " .. (if #all > 0 then table.concat(all, ", ") else "empty" end) }
  end
  return out
end

return Signs
