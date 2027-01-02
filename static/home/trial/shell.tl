--- cosmic trial/shell.tl OUT [VARIANT]: what the programs of the runs in OUT use. Prints a line for each task, the sum, and then each line of the shell.
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Sqlite = require("cosmic.sqlite")
local out, variant = arg[1]!, arg[2] or "run"

local class Sum
  mut runs: integer
  mut passed: integer
  mut programs: integer
  --- Programs with Window.sh, and those with nothing else.
  mut shell: integer
  mut only: integer
  --- Calls of Window.sh.
  mut lines: integer
  --- Runs without any.
  mut free: integer
  mut cost: number
  mut input: number
  mut read: number
  mut wrote: number
  mut output: number
  mut ms: integer
  mut errors: integer
  function text(self): string
    local n = math.max(self.runs, 1)
    return ("runs %d ok %d | programs %d, with sh %d (%d%%), only sh %d | sh calls %d | runs without sh %d | $%.5f %d ms, in %d read %d wrote %d out %d, errors %d"):format(self.runs, self.passed, self.programs, self.shell, (self.shell * 100) // math.max(self.programs, 1), self.only, self.lines, self.free, self.cost / n, self.ms // n, math.floor(self.input // n), math.floor(self.read // n), math.floor(self.wrote // n), math.floor(self.output // n), self.errors)
  end
end
local function empty(): Sum
  return { runs = 0, passed = 0, programs = 0, shell = 0, only = 0, lines = 0, free = 0, cost = 0, input = 0, read = 0, wrote = 0, output = 0, ms = 0, errors = 0 }
end
local sums: mut {string: Sum} = {}
local whole = empty()
local names: mut {string} = {}
local lines: mut {string} = {}
for _, name in ipairs(assert(Fs.list(out))) do
  local task, n = name:match("^" .. variant .. "%-(%w+)%-(%d+)%.json$")
  if task == nil or n == nil then continue end
  local its = assert(Json.decode_object(assert(Fs.read(out .. "/" .. name))))
  if sums[task] == nil then
    sums[task] = empty()
    names[#names + 1] = task
  end
  local db = assert(Sqlite.open(out .. "/" .. variant .. "-" .. task .. "-" .. n .. ".db"))
  local programs, shell, only, calls = 0, 0, 0, 0
  for _, row in ipairs(assert(db:rows("SELECT input ->> '$.code' FROM outputs WHERE input ->> '$.code' IS NOT NULL"))) do
    local code = row:text(1)
    programs = programs + 1
    local _, count = code:gsub("Window%.sh%s*%(", "")
    if count > 0 then
      shell, calls = shell + 1, calls + count
      if code:gsub("Window%.sh", ""):find("%f[%w](Window%.%w+)") == nil and code:find("%f[%w]Fs%.") == nil and code:find("%f[%w]Shell%.") == nil and code:find("%f[%w]Host%.") == nil and code:find("%f[%w]Win%.") == nil then
        only = only + 1
      end
      for line in code:gmatch("[^\n]*Window%.sh[^\n]*") do
        lines[#lines + 1] = task .. "-" .. n .. ": " .. line:gsub("^%s+", "")
      end
    end
  end
  assert(db:close())
  for _, sum in ipairs({ sums[task]!, whole }) do
    sum.runs, sum.programs, sum.shell, sum.only, sum.lines = sum.runs + 1, sum.programs + programs, sum.shell + shell, sum.only + only, sum.lines + calls
    if its["ok"] == true then sum.passed = sum.passed + 1 end
    if calls == 0 then sum.free = sum.free + 1 end
    sum.input, sum.read = sum.input + (Json.number_of(its["input"]) or 0), sum.read + (Json.number_of(its["read"]) or 0)
    sum.wrote, sum.output = sum.wrote + (Json.number_of(its["wrote"]) or 0), sum.output + (Json.number_of(its["output"]) or 0)
    sum.cost, sum.ms, sum.errors = sum.cost + (Json.number_of(its["cost"]) or 0), sum.ms + (Json.integer_of(its["ms"]) or 0), sum.errors + (Json.integer_of(its["errors"]) or 0)
  end
end
table.sort(names)
for _, name in ipairs(names) do
  print(("%-9s %s"):format(name, sums[name]!:text()))
end
print(("%-9s %s"):format("all", whole:text()))
print("")
for _, line in ipairs(lines) do
  print(line)
end
