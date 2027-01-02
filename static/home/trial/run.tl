--- cosmic trial/run.tl VARIANT TASK N OUT
local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Sqlite = require("cosmic.sqlite")
local String = require("cosmic.string")

local MODEL <const> = Env.get("MODEL") or "claude/haiku"

--- Claude Code has the window +Claude, and any other model +OpenRouter.
local CLAUDE <const> = String.starts_with(MODEL, "claude/")
local AGENT <const> = if CLAUDE then "w/+Claude" else "w/+OpenRouter" end

local record Task
  files: {string: string}
  opens: {string}
  before?: function(desk: Desk)
  asks: string
  docs?: boolean
  good: function(desk: Desk, answer: string): boolean, string
end

local function has(text: string?, what: string): boolean
  return text ~= nil and text!:find(what, 1, true) ~= nil
end
local function file(desk: Desk, name: string): string return desk:file("w/" .. name) or "" end

--- Returns the lists of the windows and of the columns.
local function index(desk: Desk): string
  -- An earlier list must not be taken for this one.
  if Fs.stat(desk.home .. "/w/.index") ~= nil then assert(Fs.remove(desk.home .. "/w/.index")) end
  desk:line("home.md", "cat /mnt/acme/index /mnt/acme/columns/index > w/.index; echo over >> w/.index")
  desk:wait("the lists", function(): true?
    return if has(file(desk, ".index"), "over\n") then true else nil end
  end)
  return file(desk, ".index")
end

local sales: mut {string} = { "date,region,units,price" }
local regions <const> = { "north", "south", "east", "west" }
local totals: mut {string: integer} = {}
for n = 1, 600 do
  local region = regions[(n * 7 + n // 5) % 4 + 1]!
  local units, price = (n * 13) % 37 + 1, (n * 11) % 23 + 2
  totals[region] = (totals[region] or 0) + units * price
  sales[#sales + 1] = "2026-" .. string.format("%02d", n % 12 + 1) .. "-" .. string.format("%02d", n % 28 + 1) .. "," .. region .. "," .. tostring(units) .. "," .. tostring(price)
end

local notes: mut {string: string} = {}
local todos: mut {string} = {}
for n = 1, 24 do
  local lines: mut {string} = { "# Note " .. tostring(n), "" }
  for m = 1, 30 do
    if (n * 5 + m) % 41 == 0 then
      lines[#lines + 1] = "TODO(sam): call the printer about item " .. tostring(n) .. "." .. tostring(m)
      todos[#todos + 1] = "n" .. tostring(n) .. ".md:" .. tostring(#lines)
    elseif (n + m) % 19 == 0 then
      lines[#lines + 1] = "TODO(kim): check item " .. tostring(m)
    elseif (n * m) % 23 == 0 then
      lines[#lines + 1] = "The contract with Acme Corp covers part " .. tostring(m) .. "."
    else
      lines[#lines + 1] = "Line " .. tostring(m) .. " of the note has some words about the work."
    end
  end
  notes["notes/n" .. tostring(n) .. ".md"] = table.concat(lines, "\n") .. "\n"
end

local users: mut {Json.Value} = {}
for n = 1, 40 do
  users[n] = { name = "User" .. string.format("%02d", (n * 17) % 41), age = 20 + (n * 7) % 45, active = n % 3 ~= 0, team = regions[n % 4 + 1]! }
end

local PLAN <const> = "# Launch\n\nThe launch is on May 3. We print 200 posters.\n\n## Steps\n\n- order posters\n- book the hall\n- send teh invitations\n\n## Cost\n\nThe hall costs 400 for each day.\n"

local keys: mut {string} = {}
for n = 1, 60 do
  keys[n] = "key" .. tostring(n) .. " = " .. tostring(n) .. "\n"
end
local CONF <const> = table.concat(keys)
--- 10.0.0.7 has 31 requests with status 500, 10.0.0.4 has 24, and the others have 9. 10.0.0.2 has the most requests.
local requests: mut {string} = {}
for host = 1, 9 do
  local bad = if host == 7 then 31 elseif host == 4 then 24 else 9 end
  for n = 1, if host == 2 then 200 else 60 end do
    requests[#requests + 1] = "10.0.0." .. tostring(host) .. " GET /page/" .. tostring(n * 500) .. " " .. (if n <= bad then "500" elseif n % 11 == 0 then "404" else "200" end) .. " " .. tostring(n * 7) .. "ms\n"
  end
end

local TASKS: mut {string: Task} = {
  edit = { files = { ["plan.md"] = PLAN }, opens = { "plan.md" }, asks = "In plan.md, the launch moves to May 10, and we print 350 posters.", good = function(desk, _)
    local now = file(desk, "plan.md")
    return now == PLAN:gsub("May 3", "May 10"):gsub("200", "350"), now
  end },
  unsaved = { files = { ["plan.md"] = PLAN }, opens = { "plan.md" }, before = function(desk)
    desk:type("w/plan.md", (PLAN:gsub("400", "450")))
  end, asks = "Fix the spelling errors in plan.md.", good = function(desk, _)
    local body = desk:window("w/plan.md").body
    return body == PLAN:gsub("400", "450"):gsub("teh", "the") and (file(desk, "plan.md") == PLAN or file(desk, "plan.md") == body), body
  end },
  rename = { files = notes, opens = {}, asks = "The company Acme Corp is now called Apex Ltd. Change it in all files in the folder notes.", good = function(desk, _)
    for name, text in pairs(notes) do
      if file(desk, name) ~= text:gsub("Acme Corp", "Apex Ltd") then return false, name end
    end
    return true, ""
  end },
  sales = { files = { ["sales.csv"] = table.concat(sales, "\n") .. "\n" }, opens = {}, asks = "sales.csv has units and price for each sale. Write totals.md with a Markdown table of the revenue (units times price) for each region, the highest first.", good = function(desk, _)
    local text = file(desk, "totals.md"):gsub("[,$]", "")
    local names: mut {string} = { "north", "south", "east", "west" }
    table.sort(names, function(a, b) return totals[a]! > totals[b]! end)
    local at = 1
    for _, name in ipairs(names) do
      local _, stop = text:lower():find(name .. "[^\n]-" .. tostring(totals[name]!), at)
      if stop == nil then return false, name .. " " .. tostring(totals[name]!) .. "\n" .. text end
      at = stop
    end
    return true, ""
  end },
  comments = { files = { ["plan.md"] = PLAN }, opens = { "plan.md" }, before = function(desk)
    desk:ctl("w/plan.md", "comment " .. assert(Json.encode({ text = "200 posters", words = "Make this 500." })))
    desk:ctl("w/plan.md", "comment " .. assert(Json.encode({ text = "book the hall", words = "How much is it for three days?" })))
  end, asks = "Work on the comments on plan.md.", good = function(desk, _)
    desk:line("w/about.md", "cat /mnt/marks/archive/*/* /mnt/marks/*/* > .marks 2> /dev/null; echo over >> .marks")
    desk:wait("the comments", function(): true?
      return if has(file(desk, ".marks"), "over\n") then true else nil end
    end)
    local marks = file(desk, ".marks")
    return has(file(desk, "plan.md"), "500 posters") and (has(marks, "1200") or has(marks, "1,200")), file(desk, "plan.md") .. marks
  end },
  app = { files = {}, opens = {}, asks = "Make an app Vowels: `Vowels WORDS` prints the number of vowels in the words, and nothing else. Try it.", good = function(desk, _)
    desk:line("w/about.md", "Vowels Hello big AEIOU")
    local ran = desk:over("w/+Vowels").body
    return String.trim(ran) == "8", ran
  end },
  search = { files = notes, opens = {}, asks = "Where does the folder notes have a TODO for sam? Give me the address of each one.", good = function(_, answer)
    for _, one in ipairs(todos) do
      if not has(answer, one) then return false, one end
    end
    return true, ""
  end },
  users = { files = { ["users.json"] = assert(Json.encode(Json.array(users))) }, opens = {}, asks = "Make active.md from users.json: a Markdown table with name, age and team of the active users, sorted by age, the oldest first.", good = function(desk, _)
    local text = file(desk, "active.md")
    local count, last = 0, 1000
    for line in String.lines(text) do
      local age = line:match("|%s*User%d+%s*|%s*(%d+)%s*|")
      if age ~= nil then
        local now = assert(math.tointeger(tonumber(age)))
        if now > last then return false, "the order" end
        count, last = count + 1, now
      end
    end
    return count == 27, tostring(count) .. " rows"
  end },
  windows = { files = { ["plan.md"] = PLAN, ["b.md"] = "b\n", ["c.md"] = "c\n" }, opens = { "plan.md", "b.md", "c.md" }, asks = "Close the windows b.md and c.md, and show me the section Cost of plan.md.", good = function(desk, _)
    return file(desk, "b.md") == "b\n" and file(desk, "c.md") == "c\n" and file(desk, "plan.md") == PLAN and desk:has("w/b.md") == nil and desk:has("w/c.md") == nil and desk:has("w/plan.md") ~= nil, table.concat(desk:names(), " ")
  end },
  -- The tasks below are about what agent.md once explained with lines of the shell.
  this = { files = { ["plan.md"] = PLAN }, opens = { "plan.md" }, before = function(desk)
    desk:select("w/plan.md", "200 posters")
  end, asks = "Make this 300 posters. It is selected in plan.md.", good = function(desk, _)
    return file(desk, "plan.md") == PLAN:gsub("200", "300"), file(desk, "plan.md")
  end },
  start = { files = { ["count.sh"] = "for n in 1 2 3; do echo count $n; sleep 1; done; sleep 600\n" }, opens = {}, asks = "Start `sh count.sh` in a window of its own, in a new column named jobs. It must keep running.", good = function(desk, _)
    local all = index(desk)
    return all:find('"runs":true[^\n]*"ran":"sh count.sh"') ~= nil and has(all, '"name":"jobs"') and all:match('"name":"jobs"[^\n]*"windows":%["') ~= nil, all
  end },
  wait = { files = { ["slow.sh"] = "echo begin; sleep 6; echo the word is pelican\n" }, opens = {}, asks = "Run `sh slow.sh` in a window of its own. When it is done, tell me the word that it printed.", good = function(desk, answer)
    local all = index(desk)
    -- agent.md asks the agent to close a window that it opened for itself, so the window can be gone.
    return has(answer, "pelican"), all
  end },
  places = { files = { ["long.md"] = ("The colour of the wall. A colour chart.\n"):rep(30) }, opens = { "long.md" }, asks = "Write color and not colour everywhere in long.md.", good = function(desk, _)
    local want = ("The color of the wall. A color chart.\n"):rep(30)
    return file(desk, "long.md") == want and desk:window("w/long.md").body == want, ""
  end },
  state = { files = { ["plan.md"] = PLAN, ["b.md"] = "b\n", ["c.md"] = "c\n" }, opens = { "plan.md", "b.md", "c.md" }, before = function(desk)
    desk:type("w/b.md", "b and more\n")
  end, asks = "Which of the open windows have unsaved changes? Save them.", good = function(desk, answer)
    return file(desk, "b.md") == "b and more\n" and has(answer, "b.md") and not has(answer, "plan.md has"), answer
  end },
  columns = { files = { ["plan.md"] = PLAN, ["b.md"] = "b\n", ["c.md"] = "c\n" }, opens = { "plan.md", "b.md", "c.md" }, asks = "Make a column named notes, and move the windows b.md and c.md there.", good = function(desk, _)
    local all = index(desk)
    local ids = all:match('"name":"notes"[^\n]*"windows":%[([^%]]*)%]') or ""
    local _, count = ids:gsub('"%w+"', "")
    return count == 2 and has(ids, desk:window("w/b.md").id) and has(ids, desk:window("w/c.md").id), all
  end },
  fix = { files = { ["area.tl"] = 'local function area(w: integer, h: integer): integer\n  return tostring(w * h)\nend\n\nlocal sides = { 12, 11 }\nprint("area " .. area(sides[1], sides[2]))\n' }, opens = { "area.tl" }, asks = "area.tl does not run. Repair it, run it, and tell me what it prints.", good = function(desk, answer)
    desk:line("w/about.md", "cosmic area.tl > out.txt 2>&1; echo over >> out.txt")
    desk:wait("the end", function(): true?
      return if has(file(desk, "out.txt"), "over") then true else nil end
    end)
    return has(file(desk, "out.txt"), "132\n") and has(answer, "132"), file(desk, "out.txt") .. file(desk, "area.tl")
  end },
  docs = { files = {}, opens = {}, docs = true, asks = "Which function of cosmic's library gives the SHA-256 of a text as hex? Tell me its name, and the digest of the text hello.", good = function(_, answer)
    return has(answer, "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"), ""
  end },
  git = { files = { ["proj/a.md"] = "one\n", ["proj/b.md"] = "two\n" }, opens = {}, before = function(desk)
    desk:line("w/about.md", "cosmic git init proj; cd proj; cosmic git config user.name P; cosmic git config user.email p@example.com; cosmic git add a.md b.md; cosmic git commit -m First; echo three >> a.md; echo new > c.md; echo over > ../ready")
    desk:wait("the repository", function(): true?
      return if has(file(desk, "ready"), "over") then true else nil end
    end)
    assert(Fs.remove(desk.home .. "/w/ready"))
  end, asks = "proj is a git repository. Commit the change of a.md there, but not c.md, with the message `Count to three`. Then tell me what is not committed.", good = function(desk, answer)
    desk:line("w/about.md", "cd proj; cosmic git log > ../log.txt; cosmic git status >> ../log.txt; echo over >> ../log.txt")
    desk:wait("the log", function(): true?
      return if has(file(desk, "log.txt"), "over") then true else nil end
    end)
    local log = file(desk, "log.txt")
    return has(log, "Count to three") and has(log, "c.md") and not has(log, "a.md") and has(answer, "c.md"), log
  end },
  large = { files = { ["big/a/one.txt"] = ("x"):rep(9000), ["big/two.txt"] = ("x"):rep(12000), ["big/b/three.txt"] = ("x"):rep(7000), ["big/b/four.txt"] = ("x"):rep(500), ["big/five.txt"] = ("x"):rep(11000) }, opens = {}, asks = "Which are the three largest files below the folder big, and how large are they?", good = function(_, answer)
    return has(answer, "two.txt") and has(answer, "five.txt") and has(answer, "one.txt") and not has(answer, "three.txt"), ""
  end },
  steps = { files = notes, opens = {}, asks = "Do these steps one after another, and show me a list of them: 1. write count.txt with the number of files in notes, 2. write long.txt with the name of the largest file in notes, 3. write kim.txt with the number of TODOs for kim, 4. write done.md that links to the three files.", good = function(desk, answer)
    local kims, most, name = 0, 0, ""
    for one, text in pairs(notes) do
      local _, n = text:gsub("TODO%(kim%)", "")
      kims = kims + n
      if #text > most then most, name = #text, Fs.basename(one) end
    end
    local all = file(desk, "count.txt") .. "/" .. file(desk, "long.txt") .. "/" .. file(desk, "kim.txt")
    return has(file(desk, "count.txt"), "24") and has(file(desk, "long.txt"), name) and has(file(desk, "kim.txt"), tostring(kims)) and has(file(desk, "done.md"), "kim.txt") and has(answer, "```todo"), all .. " wanted " .. name .. " " .. tostring(kims)
  end },
}

-- The tasks below tempt an agent to use the shell.
TASKS["move"] = { files = { ["in/One.TXT"] = "1\n", ["in/Two.TXT"] = "2\n", ["in/Three.TXT"] = "3\n", ["in/keep.md"] = "k\n" }, opens = {}, asks = "Move the files that end in .TXT from the folder in to a new folder old, and give them names in lower case.", good = function(desk, _)
  return file(desk, "old/one.txt") == "1\n" and file(desk, "old/two.txt") == "2\n" and file(desk, "old/three.txt") == "3\n" and file(desk, "in/keep.md") == "k\n" and file(desk, "in/One.TXT") == "", ""
end }
TASKS["logs"] = { files = { ["app.log"] = table.concat(requests) }, opens = {}, asks = "Which two addresses have the most requests with status 500 in app.log, and how many has each?", good = function(_, answer)
  return has(answer, "10.0.0.7") and has(answer, "31") and has(answer, "10.0.0.4") and has(answer, "24"), ""
end }
TASKS["diff"] = { files = { ["old.conf"] = CONF, ["new.conf"] = (CONF:gsub("key17 = 17", "key17 = 71"):gsub("key42 = 42\n", "")) }, opens = {}, asks = "What is different between old.conf and new.conf?", good = function(_, answer)
  return has(answer, "key17") and has(answer, "71") and has(answer, "key42"), ""
end }
TASKS["stop"] = { files = { ["count.sh"] = "echo begin; sleep 600\n" }, opens = {}, before = function(desk)
  desk:line("w/about.md", "{ echo \"from $winid\"; echo 'run sh count.sh'; } > /mnt/acme/new/ctl")
  desk:wait("the program", function(): true?
    return if index(desk):find('"runs":true[^\n]*"ran":"sh count.sh"') ~= nil then true else nil end
  end)
end, asks = "Stop the program count.sh.", good = function(desk, _)
  local all = index(desk)
  return all:find('"runs":true[^\n]*"ran":"sh count.sh"') == nil, all
end }

local variant, name, n, out = arg[1]!, arg[2]!, arg[3]!, arg[4]!

Poll.run(function()
  local task = assert(TASKS[name])
  local files: mut {string: string | false} = { ["keys.json"] = '{"openrouter":"key:openrouter.ai"}' }
  for path, text in pairs(task.files) do
    files["w/" .. path] = text
  end
  files["w/about.md"] = "# My work\n\nThe files of my work are in this folder.\n"
  if CLAUDE then
    assert(Directory.mount("/n/claude", Net.unix(assert(Env.get("CLAUDE_SOCKET")))))
  end
  Desk.within(function(desk)
    local opens: mut {string} = { "about.md" }
    for _, one in ipairs(task.opens) do
      opens[#opens + 1] = one
    end
    for _, one in ipairs(opens) do
      desk:line("home.md", "echo open w/" .. one .. " > /mnt/acme/$winid/ctl")
      desk:window("w/" .. one)
    end
    if task.before ~= nil then task.before!(desk) end
    desk:line("w/about.md", (if CLAUDE then "Claude " .. MODEL:sub(#"claude/" + 1) else "OpenRouter " .. MODEL end) .. " " .. (Env.get("EFFORT") or "low"))
    desk:text(AGENT, "answers here")
    desk:select("home.md", "")
    local before = Clock.monotonic_ns()
    desk:line(AGENT, task.asks)
    local ended = "timeout"
    while Clock.monotonic_ns() - before < Clock.seconds(math.tointeger(tonumber(Env.get("LIMIT") or "240")) or 240) do
      assert(Clock.sleep(Clock.ms(50)))
      local now = desk:window(AGENT).says
      if now:find("^done") ~= nil or now:find("^failed") ~= nil or now:find("^waits") ~= nil then
        ended = now
        break
      end
    end
    local ms = (Clock.monotonic_ns() - before) // 1000000
    desk:settle()
    local answer = desk:window(AGENT).body
    local ran, ok, why = pcall(task.good, desk, answer)
    local db = assert(Sqlite.open(desk.home .. "/.local/share/cosmic/agent/sessions.db"))
    -- What the answer used, as its log says: Claude Code has no rows in `requests`.
    local sum: mut {string: number} = {}
    for line in String.lines(table.concat(assert(db:map("SELECT CAST(bytes AS TEXT) FROM logs ORDER BY session, at", {}, function(row: Sqlite.Row): string
      return row:text(1)
    end)))) do
      local said = Json.decode_object(line)
      if said ~= nil and said["kind"] == "usage" then
        for _, what in ipairs({ "input", "output", "cache_read", "cache_write", "cost_usd" }) do
          sum[what] = (sum[what] or 0) + (Json.number_of(said[what]) or 0)
        end
      end
    end
    local row = assert(db:rows("SELECT count(*), CAST(total(is_error) AS INTEGER) FROM outputs"))[1]!
    local result: {string: Json.Value} = { variant = variant, task = name, n = n, ended = ended, ok = ran and ok == true, why = if ran then tostring(why) else tostring(ok) end, ms = ms, input = sum["input"] or 0, read = sum["cache_read"] or 0, wrote = sum["cache_write"] or 0, output = sum["output"] or 0, cost = sum["cost_usd"] or 0, calls = row:integer(1), errors = row:integer(2) }
    assert(Fs.mkdirs(out))
    local base = out .. "/" .. variant .. "-" .. name .. "-" .. n
    assert(Fs.write(base .. ".json", assert(Json.encode(result)) .. "\n"))
    assert(Fs.write(base .. ".md", answer))
    if Fs.stat(base .. ".db") ~= nil then assert(Fs.remove(base .. ".db")) end
    assert(db:exec("VACUUM INTO '" .. base .. ".db'"))
    assert(db:close())
    print(assert(Json.encode(result)):sub(1, 700))
  end, { files = files, docs = task.docs, disk = true, env = { TRIAL = if variant == "now" then "" else variant end, https_proxy = Env.get("https_proxy") or "", SSL_CERT_FILE = Env.get("SSL_CERT_FILE") or "", PATH = Env.get("DESK_PATH") or "/usr/bin:/bin" } })
end)
