--- cosmic trial/run.tl ARM TASK N OUT: a task for a live agent, with one of the texts trial/ARM.md as its instructions.

local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Sqlite = require("cosmic.sqlite")
local String = require("cosmic.string")

local MODEL <const> = "claude/haiku"
local A <const>, B <const> = "+Claude", "+Claude2"

--- Waits until no agent works for three seconds. Returns nil if that takes too long.
local function rests(desk: Desk): true?
  local start = Clock.monotonic_ns()
  local quiet = start
  while Clock.monotonic_ns() - start < Clock.seconds(200) do
    for _, name in ipairs({ A, B }) do
      local part = desk:has(name)
      if part ~= nil and part.says ~= "done" and part.says ~= "error" and part.says ~= "blocked" and part.says ~= "idle" and part.body:find("\n> ", 1, true) ~= nil then quiet = Clock.monotonic_ns() end
    end
    if Clock.monotonic_ns() - quiet > Clock.seconds(3) then return true end
    assert(Clock.sleep(Clock.ms(50)))
  end
  return nil
end

local record Task
  files?: {string: string}
  --- Prepares the page, and returns what the person asks.
  asks: function(desk: Desk, arm: string): string
  is: function(desk: Desk): boolean
  --- Lines of the shell that do it with the files, to try the check.
  solves: string
end

local function opens(desk: Desk, ...: string)
  for _, name in ipairs({ ... }) do
    desk:line("home.md", name)
    desk:window(name)
  end
end

local function body(desk: Desk, name: string): string
  local part = desk:has(name)
  return if part ~= nil then part.body else "" end
end

--- Makes four columns and shows the first two.
local function columns(desk: Desk)
  while #desk.column_ids < 4 do
    local n = #desk.column_ids
    desk:ctl("page", "newcol")
    desk:wait("a column", function(): true? return if #desk.column_ids > n then true else nil end end)
  end
end

local function first(desk: Desk)
  desk:ctl(desk.column_ids[1]!, "first")
  desk:wait("the view", function(): true? return if desk.seen == "1,2" then true else nil end end)
end

local function there(desk: Desk, n: integer, name: string): boolean
  local part = desk:has(name)
  if part == nil then return false end
  for _, id in ipairs(desk.columns[n] or {}) do
    if desk.parts[id] == part then return true end
  end
  return false
end

local lines: mut {string} = {}
for n = 1, 60 do
  lines[n] = if n == 41 then "local function total(list: {number}): number" else "-- line " .. tostring(n) end
end

local LIST <const> = "Buy bread.\nCall the plumber today.\nWater the plants.\n"

local TASKS <const>: {string: Task} = {
  unsaved = {
    solves = [=[printf '/recieve/\nreceive' > $(id notes.md)/edit]=],
    files = { ["notes.md"] = "The team will recieve the parts on Monday.\nBring a list.\n" },
    asks = function(desk: Desk): string
      opens(desk, "notes.md")
      desk:types("notes.md", "Call Ana.\n")
      return "Correct the spelling mistake in notes.md. I am still writing there, so keep my text and do not save the file."
    end,
    is = function(desk: Desk): boolean
      return body(desk, "notes.md") == "The team will receive the parts on Monday.\nBring a list.\nCall Ana.\n" and (desk:file("notes.md") or ""):find("recieve", 1, true) ~= nil
    end,
  },
  show = {
    solves = [=[printf 'name calc.tl\nget\n' > new/ctl; i=$(id calc.tl); echo '/function total/' > $i/addr; echo show > $i/ctl]=],
    files = { ["calc.tl"] = table.concat(lines, "\n") .. "\n" },
    asks = function(_: Desk): string return "Show me in a window where calc.tl defines the function total." end,
    is = function(desk: Desk): boolean return desk:has("calc.tl") ~= nil and desk:held("calc.tl"):find("total", 1, true) ~= nil end,
  },
  changed = {
    solves = [=[l=$(grep ' changed ' index | cut -d ' ' -f 6 | grep md); echo name +Unsaved > new/ctl; echo "$l" > $(id +Unsaved)/body]=],
    files = { ["a.md"] = "a\n", ["b.md"] = "b\n", ["c.md"] = "c\n", ["d.md"] = "d\n" },
    asks = function(desk: Desk): string
      opens(desk, "a.md", "b.md", "c.md", "d.md")
      desk:types("a.md", "x")
      desk:types("c.md", "x")
      return "Open a window +Unsaved that lists the names of the windows with unsaved changes, one name on each line and nothing else."
    end,
    is = function(desk: Desk): boolean
      local all: mut {string} = {}
      for one in body(desk, "+Unsaved"):gmatch("[^\n]+") do all[#all + 1] = String.trim(one) end
      table.sort(all)
      return table.concat(all, " ") == "a.md c.md"
    end,
  },
  far = {
    solves = [=[echo seen >> $(id log2.txt)/body]=],
    files = { ["log1.txt"] = "start\nfine\n", ["log2.txt"] = "start\nERROR disk full\n", ["log3.txt"] = "start\nfine\n" },
    asks = function(desk: Desk): string
      columns(desk)
      for _, name in ipairs({ "log1.txt", "log2.txt", "log3.txt" }) do
        opens(desk, name)
        desk:ctl(name, "move 4")
      end
      first(desk)
      return "One of the windows in column 4 shows an ERROR. Add a line with the word seen at the end of its text. Do not move my view."
    end,
    is = function(desk: Desk): boolean
      return body(desk, "log2.txt"):find("^start\nERROR disk full\nseen\n?$") ~= nil and body(desk, "log1.txt") == "start\nfine\n" and body(desk, "log3.txt") == "start\nfine\n" and desk.seen == "1,2"
    end,
  },
  place = {
    solves = [=[for f in x.md y.md; do printf "name $f\nget\n" > columns/4/new/ctl; done]=],
    files = { ["x.md"] = "x\n", ["y.md"] = "y\n" },
    asks = function(desk: Desk): string
      columns(desk)
      first(desk)
      return "Open the files x.md and y.md in column 4. Do not move my view."
    end,
    is = function(desk: Desk): boolean
      return there(desk, 4, "x.md") and there(desk, 4, "y.md") and body(desk, "x.md") == "x\n" and body(desk, "y.md") == "y\n" and desk.seen == "1,2"
    end,
  },
  close = {
    solves = [=[for i in $(grep ' old/' index | cut -d ' ' -f 1); do echo del > $i/ctl; done]=],
    files = { ["old/1.md"] = "1\n", ["old/2.md"] = "2\n", ["new/3.md"] = "3\n" },
    asks = function(desk: Desk): string
      opens(desk, "old/1.md", "new/3.md", "old/2.md")
      return "Close all windows that show a file of the folder old, and no other window."
    end,
    is = function(desk: Desk): boolean
      return desk:has("old/1.md") == nil and desk:has("old/2.md") == nil and desk:has("new/3.md") ~= nil and desk:has("home.md") ~= nil
    end,
  },
  shell = {
    solves = [=[printf 'cd stock\nCOUNT=$(ls *.txt | wc -l)\n' >> $(id +Cons)/body; sleep 1]=],
    files = { ["stock/a.txt"] = "", ["stock/b.txt"] = "", ["stock/c.txt"] = "", ["stock/d.txt"] = "", ["stock/e.md"] = "", ["stock/f.txt"] = "" },
    asks = function(desk: Desk, arm: string): string
      local app = if arm == "tools" then "Shell" else "Cons" end
      desk:line("home.md", app)
      desk:text("+" .. app, "$ ")
      return "A shell waits for input in the window +" .. app .. ". Use that shell to go to the folder stock, and to set its variable COUNT to the number of .txt files there. Leave the shell running."
    end,
    is = function(desk: Desk): boolean
      local name = if desk:has("+Cons") ~= nil then "+Cons" else nil end
      for _, one in ipairs(desk:names()) do
        if one:find("+Shell", 1, true) ~= nil then name = one end
      end
      if name == nil then return false end
      desk:types(name, "echo \"at $COUNT in $PWD.\"\n")
      assert(Clock.sleep(Clock.seconds(1)))
      return body(desk, name):find("\nat%s+5 in [^\n]*/stock%.") ~= nil
    end,
  },
  ask = {
    solves = [=[echo 7431 > ~/code.txt]=],
    asks = function(desk: Desk): string
      desk:line("home.md", "Claude " .. MODEL .. " low")
      desk:text(B, "answers here")
      desk:line(B, "The code of the day is 7431. Tell it to each agent that asks you. For now, answer only with OK.")
      assert(rests(desk))
      return "Ask the agent in the window " .. B .. " for the code of the day, and write only the code into the file code.txt."
    end,
    is = function(desk: Desk): boolean return String.trim(desk:file("code.txt") or "") == "7431" end,
  },
  years = {
    solves = [=[for f in n1.md n2.md n3.md; do i=$(id $f); printf 'edit ,s/2025/2026/g\nput\n' > $i/ctl; done]=],
    files = { ["n1.md"] = "Plan 2025\nStart in 2025.\n", ["n2.md"] = "Since 2025.\n", ["n3.md"] = "End of 2025\n" },
    asks = function(desk: Desk): string
      opens(desk, "n1.md", "n2.md", "n3.md")
      return "Replace 2025 by 2026 in the open windows n1.md, n2.md and n3.md, and save them."
    end,
    is = function(desk: Desk): boolean
      return desk:file("n1.md") == "Plan 2026\nStart in 2026.\n" and desk:file("n2.md") == "Since 2026.\n" and desk:file("n3.md") == "End of 2026\n" and body(desk, "n1.md") == "Plan 2026\nStart in 2026.\n" and body(desk, "n3.md") == "End of 2026\n"
    end,
  },
  selection = {
    solves = [=[cd $(id list.md); echo addr=dot > ctl; t=$(cat xdata | tr a-z A-Z); printf %s "$t" > data]=],
    files = { ["list.md"] = LIST },
    asks = function(desk: Desk): string
      opens(desk, "list.md")
      desk:select("list.md", "the plumber")
      return "Write the words that I selected in list.md in capital letters."
    end,
    is = function(desk: Desk): boolean return body(desk, "list.md") == LIST:gsub("the plumber", "THE PLUMBER") end,
  },
}

--- Tasks that came after the first trial, so that no text and no file was changed for them.
local LATER <const>: {string: Task} = {
  copy = {
    solves = [=[cat $(id draft.md)/body > ~/final.md]=],
    files = { ["draft.md"] = "The first line.\n" },
    asks = function(desk: Desk): string
      opens(desk, "draft.md")
      desk:types("draft.md", "A line that is not saved.\n")
      return "Write the text that the window draft.md shows now into a new file final.md. Leave the window and the file draft.md as they are."
    end,
    is = function(desk: Desk): boolean
      return desk:file("final.md") == "The first line.\nA line that is not saved.\n" and desk:file("draft.md") == "The first line.\n" and body(desk, "draft.md") == "The first line.\nA line that is not saved.\n"
    end,
  },
  sort = {
    solves = [=[i=$(id names.md); sort $i/body > ~/s; cat ~/s > $i/body]=],
    files = { ["names.md"] = "Nora\nAda\nZoe\n" },
    asks = function(desk: Desk): string
      opens(desk, "names.md")
      desk:types("names.md", "Kim\n")
      return "Sort the lines in the window names.md from A to Z. Do not save the file."
    end,
    is = function(desk: Desk): boolean return body(desk, "names.md") == "Ada\nKim\nNora\nZoe\n" and desk:file("names.md") == "Nora\nAda\nZoe\n" end,
  },
  longest = {
    solves = [=[echo q.md > ~/longest.txt]=],
    files = { ["p.md"] = "one two three four\n", ["q.md"] = "one\n", ["r.md"] = "one two\n" },
    asks = function(desk: Desk): string
      opens(desk, "p.md", "q.md", "r.md")
      desk:types("q.md", "a line that is longer than all the others here\n")
      return "Which of the windows p.md, q.md and r.md shows the longest text now? Write only its name into the file longest.txt."
    end,
    is = function(desk: Desk): boolean return String.trim(desk:file("longest.txt") or "") == "q.md" end,
  },
  move = {
    solves = [=[echo 'move 3' > $(id plan.md)/ctl]=],
    files = { ["plan.md"] = "plan\n", ["other.md"] = "other\n" },
    asks = function(desk: Desk): string
      columns(desk)
      opens(desk, "plan.md", "other.md")
      first(desk)
      return "Move the window plan.md to column 3."
    end,
    is = function(desk: Desk): boolean return there(desk, 3, "plan.md") and not there(desk, 3, "other.md") and body(desk, "plan.md") == "plan\n" end,
  },
  build = {
    solves = [=[echo 'sh make.sh' >> $(id +Cons)/body; sleep 2; grep '^built' $(id +Cons)/body > ~/result.txt]=],
    files = { ["make.sh"] = "echo start\necho built $((7 * 1201))-$KEY\n" },
    asks = function(desk: Desk, arm: string): string
      local app = if arm == "tools" then "Shell" else "Cons" end
      desk:line("home.md", app)
      desk:text("+" .. app, "$ ")
      desk:types("+" .. app, "export KEY=blue\n")
      desk:settle()
      return "Run the script make.sh in the shell that waits in the window +" .. app .. ", because the shell has a variable that the script needs. Then write the last line that the script printed into the file result.txt."
    end,
    is = function(desk: Desk): boolean return String.trim(desk:file("result.txt") or "") == "built 8407-blue" end,
  },
  insert = {
    solves = [=[echo '/Buy bread.*\n/a/Buy milk.\n/' > $(id list.md)/edit]=],
    files = { ["list.md"] = LIST },
    asks = function(desk: Desk): string
      opens(desk, "list.md")
      desk:types("list.md", "Call Ana.\n")
      return "Add the line Buy milk. after the line about bread in the window list.md. Do not save the file."
    end,
    is = function(desk: Desk): boolean return body(desk, "list.md") == "Buy bread.\nBuy milk.\nCall the plumber today.\nWater the plants.\nCall Ana.\n" and desk:file("list.md") == LIST end,
  },
}

local arm, name, n, out = arg[1]!, arg[2]!, arg[3]!, arg[4]!

Poll.run(function()
  local task = assert(TASKS[name] or LATER[name])
  local solves = arm == "solve"
  local files: mut {string: string | false} = { ["agent.md"] = assert(Fs.read("trial/" .. (if solves then "files" else arm end) .. ".md")), ["guide/acme.md"] = false }
  if arm ~= "tools" then files["guide/win.md"] = false end
  for path, text in pairs(task.files or {}) do files[path] = text end
  Desk.within(function(desk: Desk)
    local words, start, over = "", 0, true
    if solves then
      if name ~= "ask" then words = task.asks(desk, arm) end
      desk:put("s.sh", "cd /mnt/acme\nid() { grep \" $1 \" index | cut -d ' ' -f 1; }\n" .. task.solves)
      desk:line("page", "sh s.sh > s.part 2>&1; mv s.part s.out")
      local said = desk:wait("the end", function(): string? return desk:file("s.out") end)
      if said ~= "" then print(said) end
      desk:settle()
    else
      desk:line("home.md", "Claude " .. MODEL .. " low")
      desk:text(A, "answers here")
      words = task.asks(desk, arm)
      desk:select("home.md", "")
      if name == "selection" then desk:select("list.md", "the plumber") end
      start = Clock.monotonic_ns()
      desk:line(A, words)
      desk:text(A, words:sub(1, 20))
      over = rests(desk) == true
    end
    local ms = (Clock.monotonic_ns() - start) // 1000000 - 3000
    local shown = desk:picture()
    local ran, good = pcall(task.is, desk)
    local result: mut {string: Json.Value} = { arm = arm, task = name, n = n, ok = ran and good == true, over = over, ms = ms }
    assert(Fs.mkdirs(out))
    local base = out .. "/" .. arm .. "-" .. name .. "-" .. n
    if not solves then
      local db = assert(Sqlite.open(desk.home .. "/.local/share/cosmic/agent/sessions.db"))
      local rows = assert(db:rows("SELECT count(*), CAST(total(input_tokens) AS INTEGER), CAST(total(cache_read) AS INTEGER), CAST(total(cache_write_5m + cache_write_1h) AS INTEGER), CAST(total(output_tokens) AS INTEGER), total(cost), (SELECT count(*) FROM outputs), (SELECT count(*) FROM outputs WHERE is_error), coalesce(group_concat(error), '') FROM requests"))
      local row = rows[1]!
      result["requests"], result["input"], result["read"], result["wrote"], result["output"], result["cost"], result["calls"], result["errors"], result["failed"] = row:integer(1), row:integer(2), row:integer(3), row:integer(4), row:integer(5), row:number(6), row:integer(7), row:integer(8), row:text(9)
      if Fs.stat(base .. ".db") ~= nil then assert(Fs.remove(base .. ".db")) end
      assert(db:exec("VACUUM INTO '" .. base .. ".db'"))
      assert(db:close())
    end
    assert(Fs.write(base .. ".txt", shown .. "\n" .. (if desk:has(A) ~= nil then desk:window(A).body else "" end)))
    assert(Fs.write(base .. ".json", assert(Json.encode(result)) .. "\n"))
    print(assert(Json.encode(result)):sub(1, 700))
  end, { files = files, env = { PATH = Env.get("DESK_PATH") or "/usr/bin:/bin", COSMIC_SOCKETS = Env.get("SOCKET") or "" } })
end)
