--- cosmic trial/dump.tl OUT: prints one line of JSON for each run in OUT: its result, its answer, and each program of the agent with what it returned.
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Sqlite = require("cosmic.sqlite")
local out = arg[1]!

for _, name in ipairs(assert(Fs.list(out))) do
  local base = name:match("^(.*)%.json$")
  if base == nil then continue end
  local db = assert(Sqlite.open(out .. "/" .. base .. ".db"))
  local calls: mut {Json.Value} = {}
  for _, row in ipairs(assert(db:rows("SELECT input, substr(text, 1, 1500), is_error FROM outputs ORDER BY number"))) do
    local input, _ = Json.decode_object(row:text(1))
    calls[#calls + 1] = { input = input or {}, text = row:text(2), is_error = row:integer(3) == 1 }
  end
  assert(db:close())
  local run, _ = Json.decode_object(assert(Fs.read(out .. "/" .. name)))
  print(assert(Json.encode({ run = run or {}, answer = assert(Fs.read(out .. "/" .. base .. ".md")), calls = Json.array(calls) })))
end
