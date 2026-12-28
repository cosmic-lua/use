--- Reads `_redirects`, which says which file answers an address, as Cloudflare does.

local Array = require("cosmic.array")
local Fs = require("cosmic.fs")

local record Rules
  --- One line of `_redirects`.
  record Rule
    --- A Lua pattern for the whole address, with a capture for each `:name`.
    from: string
    --- The names of these captures, in order.
    names: {string}
    to: string
    status: integer
  end
  --- Where an address leads: 200 with a file, or the status of a redirect.
  record Led
    to: string
    status: integer
  end
end

--- Reads the rules from the file at `path`.
function Rules.read(path: string): {Rules.Rule}
  local out: mut {Rules.Rule} = {}
  for line in assert(Fs.read(path)):gmatch("[^\n]+") do
    local from, to, status = line:match("^(/%S*) (%S+) (%d+)$")
    if from ~= nil and to ~= nil then
      local names: mut {string} = {}
      local pattern = from:gsub("[^%w/:]", "%%%0"):gsub(":(%w+)", function(name: string): string
        names[#names + 1] = name
        return "([^/]+)"
      end)
      out[#out + 1] = { from = "^" .. pattern .. "$", names = names, to = to, status = assert(math.tointeger(tonumber(status))) }
    end
  end
  return out
end

--- Returns where the address `asked` leads by the first of `rules` that fits it.
function Rules.led(rules: {Rules.Rule}, asked: string): Rules.Led
  for _, rule in ipairs(rules) do
    local got = { asked:match(rule.from) }
    if #got > 0 then
      local parts: mut {string: string} = {}
      for n, name in ipairs(rule.names) do
        parts[name] = Array.at(got, n)
      end
      return { to = (rule.to:gsub(":(%w+)", parts)), status = rule.status }
    end
  end
  return { to = asked, status = 200 }
end

return Rules
