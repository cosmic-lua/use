--- Opens another environment, with its own files, keys and windows: `Switch work`. A new name makes a new environment, and `Switch /` opens the first
--- one. `Switch` alone lists them.

local Host = require("lib.host")
local Shape = require("cosmic.shape")
local Table = require("lib.table")
local Win = require("lib.win")

if #arg > 0 then
  assert(Win.write(Win.SCREEN .. "/ctl", "switch " .. table.concat(arg, " ") .. "\n"))
  return
end

local facts: Host.Facts = assert(Shape.record_of("lib.host.Facts"):decode_into(assert(Win.read(Win.SCREEN .. "/info"))))
local names: mut {string} = { table.unpack(facts.names or {}) }
table.sort(names)
table.insert(names, 1, "/")
local rows: mut {{string}} = {}
for i, name in ipairs(names) do
  local here = facts.name == (if name == "/" then "" else name end)
  rows[i] = { if here then "`" .. name .. "`" else "[`" .. name .. "`](<!Switch " .. name .. ">)" end, if here then "open now" else "" end }
end
assert(Win.write(Win.own .. "/ctl", "view"))
print("# Switch\n\n" .. Table.text({ "environment", "" }, rows) .. "\nEach one has its own files, keys and windows. `Switch NAME` makes a new one.")
