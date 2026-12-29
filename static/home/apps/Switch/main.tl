--- Opens another environment, with its own files, keys and windows: `Switch work`. A new name makes a new environment, and `Switch /` opens the first
--- one. `Switch` alone lists them.

local Host = require("lib.host")
local Link = require("lib.link")
local Shape = require("cosmic.shape")
local Table = require("lib.table")

if #arg > 0 then
  Link.does("page", "switch " .. table.concat(arg, " "))
  return
end

local facts: Host.Facts = assert(Shape.record_of("lib.host.Facts"):decode_into(assert(Link.read("page/info"))))
local names: mut {string} = { table.unpack(facts.names or {}) }
table.sort(names)
table.insert(names, 1, "/")
local rows: mut {{string}} = {}
for i, name in ipairs(names) do
  local here = facts.name == (if name == "/" then "" else name end)
  rows[i] = { if here then "`" .. name .. "`" else "[`" .. name .. "`](<!Switch " .. name .. ">)" end, if here then "open now" else "" end }
end
assert(Link.write(Link.own .. "/ctl", "view"))
print("# Switch\n\n" .. Table.text({ "environment", "" }, rows) .. "\nEach one has its own files, keys and windows. `Switch NAME` makes a new one.")
