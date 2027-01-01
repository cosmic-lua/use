--- Finds and shows the documentation of cosmic: run `Docs` in any tag, then type words. The pages are files in /docs (lib/docs.tl). It finds
--- the `README` of each service in /mnt and /n, of /prog and of /cmd too.
---
---     Docs                 shows the guides, and searches while you type
---     Docs walk a folder   searches for these words
---     Docs Fs.read         opens the page of that name
---     Docs --try NAME      copies an example to ~/try and runs it

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Docs = require("lib.docs")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local State = require("lib.state")
local String = require("cosmic.string")
local Table = require("lib.table")
local Win = require("lib.win")

local own = Win.own
--- The maximum number of names and of other results in the list.
local NAMES_MOST <const>, FOUND_MOST <const> = 12, 12

if arg[1] == "--lay" then
  assert(Docs.lay())
  return
end

if arg[1] == "--try" then
  local name = arg[2] or ""
  local example = Docs.ROOT .. "/try/" .. name .. ".tl"
  -- After a fresh start the pages can still be missing.
  if Fs.stat(example) == nil then assert(Docs.lay()) end
  local source = assert(Fs.read(example))
  local file = name:gsub("^cosmic%.", ""):gsub("[^%w_]", "-") .. ".tl"
  local path = Own.HOME .. "/try/" .. file
  -- The person's changes to an example stay.
  if Fs.stat(path) == nil then
    assert(Fs.mkdirs(Own.HOME .. "/try"))
    assert(Fs.write(path, source))
  end
  local window = assert(Win.open(path))
  assert(Win.write(window .. "/ctl", "run cosmic " .. file))
  -- This window has nothing to show.
  assert(Win.write(own .. "/ctl", "del"))
  return
end

-- The page writes the files a few seconds after it loads. This writes them now if they are missing, and waits.
if Docs.names() == nil then
  State.working("Writing the documentation")
  assert(Win.act("page", "docs"))
end
local all = assert(Docs.names())

--- Returns one row of the results.
local function row(name: string, address: string, about: string, code: boolean): {string}
  local label = if code then "`" .. name .. "`" else name end
  return { "[" .. label .. "](" .. address .. ")", about }
end

--- The services with a `README`, and the task that reads them. Each search reads them again, because one can start later, and works with those that are
--- there.
local services: {Docs.Service} = {}
local reading: Poll.Task? = nil
local function read_services(): Poll.Task
  local now = reading
  if now ~= nil and not now:has_ended() then return now end
  local task = Poll.spawn(function() services = Docs.services() end)
  reading = task
  return task
end

--- Returns the page for no words: the guides, the services, and the lists of everything else.
local function start(): string
  local guides = assert(Fs.read(Docs.ROOT .. "/guides.md"))
  local lines: mut {string} = {}
  for i, one in ipairs(services) do
    lines[i] = "- [" .. one.folder .. "](" .. one.address .. "): " .. one.about .. "\n"
  end
  local listed = if #lines > 0 then "\n## Files of this machine\n\n" .. table.concat(lines) else "" end
  return "Type words, such as `read a file`, or a name, such as `Fs.read`. Enter opens the first result.\n\n" ..
    "[Modules](" .. Docs.ROOT .. "/modules.md) · [Commands](" .. Docs.ROOT .. "/help.md) · [Errors](" .. Docs.ROOT .. "/errors.md)\n\n## Guides\n\n" ..
    String.trim(guides:match("\n(%- .*)$") or "") .. "\n" .. listed
end

--- Returns the names that match `words`, best first: the whole name, then the start of the name or of its last part, then any part.
local function named(words: string): {Docs.Name}
  local found: mut {{Docs.Name}} = {}
  local sought = words:lower()
  if sought:find("%s") ~= nil then return {} end
  local ranks: mut {mut {Docs.Name}} = { {}, {}, {}, {} }
  local seen: mut {string: boolean} = {}
  for _, one in ipairs(all) do
    local name = one.name:lower()
    local last = name:match("[^.]*$") or name
    local rank = if name == sought then 1
      elseif String.starts_with(name, sought) and one.about ~= "" then 2
      elseif String.starts_with(last, sought) and one.about ~= "" then 3
      elseif name:find(sought, 1, true) ~= nil and one.about ~= "" then 4
      else 0 end
    if rank > 0 and one.address ~= "" then
      local its = ranks[rank]!
      its[#its + 1] = one
    end
  end
  for _, its in ipairs(ranks) do
    table.sort(its, function(a: Docs.Name, b: Docs.Name): boolean
      return if #a.name ~= #b.name then #a.name < #b.name else a.name < b.name end
    end)
    found[#found + 1] = its
  end
  local out: mut {Docs.Name} = {}
  for _, its in ipairs(found) do
    for _, one in ipairs(its) do
      if #out < NAMES_MOST and seen[one.address] ~= true then
        seen[one.address] = true
        out[#out + 1] = one
      end
    end
  end
  return out
end

local by_name: mut {string: Docs.Name} = {}
for _, one in ipairs(all) do
  by_name[one.name] = one
end

--- Returns what the search of `cosmic docs` finds for `words`.
local function searched(words: string): {Docs.Name}
  local out: mut {Docs.Name} = {}
  local argv: mut {string} = { assert(Proc.executable()), "docs", "--json" }
  for word in words:gmatch("%S+") do
    -- A word that starts with a hyphen would be an option.
    local bare = word:gsub("^%-+", "")
    if bare ~= "" then argv[#argv + 1] = bare end
  end
  if #argv == 3 then return out end
  local result, _ = Child.run(argv, { cwd = "/", stdout = "capture", stderr = "null", timeout_ns = Clock.seconds(10), capture_limit = 16 << 20 })
  for line in String.lines(if result ~= nil then result.stdout or "" else "" end) do
    local entry, _ = Json.decode_object(line)
    if entry ~= nil and #out < FOUND_MOST then
      local symbol, module = Json.string_of(entry["symbol"]) or "", Json.string_of(entry["module"]) or ""
      local one = by_name[symbol] or by_name[module] or by_name[(module:gsub("^cmd%.cosmic%.", ""):gsub("^doc%.guides%.", ""))]
      if one ~= nil and one.address ~= "" then
        local name = if symbol ~= "" and by_name[symbol] ~= nil then symbol else one.name end
        out[#out + 1] = { name = name, address = one.address, about = one.about }
      end
    end
  end
  return out
end

--- Returns the services that `words` name, such as `acme`, if `by_its_name` is true, and else the others that have all the words in their text.
local function serving(words: string, by_its_name: boolean): {Docs.Name}
  local out: mut {Docs.Name} = {}
  for _, one in ipairs(services) do
    local text, name = one.text:lower(), one.folder:match("[^/]*$")
    local is_named, has_all = false, true
    for word in words:lower():gmatch("%S+") do
      if word == name or word == one.folder then
        is_named = true
      elseif text:find(word, 1, true) == nil then
        has_all = false
      end
    end
    if has_all and is_named == by_its_name then
      out[#out + 1] = { name = one.folder, address = one.address, about = one.about }
    end
  end
  return out
end

--- The address that Enter opens.
local best = ""
local shown = ""
local function show(text: string)
  if text == shown then return end
  shown = text
  assert(Win.write(own .. "/body", text))
  assert(Win.write(own .. "/ctl", "top"))
end

--- Shows the results for `words`. `still` returns false if the person has typed something else in the meantime.
local function find(words: string, still: function(): boolean)
  best = ""
  if words == "" then
    show(start())
    local _, _ = read_services():join()
    if not still() then return end
    show(start())
    State.idle()
    return
  end
  local seen: mut {string: boolean} = {}
  local out: mut {{string}} = {}
  local function results(): string return Table.text({ "name", "about" }, out) end
  local function add(some: {Docs.Name})
    for _, one in ipairs(some) do
      if seen[one.address] ~= true then
        seen[one.address] = true
        if best == "" then best = one.address end
        local line = row(one.name, one.address, one.about, one.address:find("/guides/", 1, true) == nil)
        out[#out + 1] = line
      end
    end
  end
  add(named(words))
  -- Show the names at once. The search takes longer.
  if #out > 0 then show(results()) end
  State.working("Searching")
  local read = read_services()
  local more = searched(words)
  if #services == 0 then local _, _ = read:join() end
  if not still() then return end
  State.idle()
  add(serving(words, true))
  add(more)
  add(serving(words, false))
  show(if #out > 0 then results() else "Nothing matches " .. words:gsub("[%p]", "\\%0") .. ". Try fewer or other words.\n" end)
end

local words = String.trim(table.concat(arg, " "))
local exact = by_name[words]
if exact ~= nil and exact.address ~= "" then
  assert(Win.write(own .. "/ctl", "plumb " .. exact.address))
  return
end

-- If the window of a search is already open, use it. If its program ended with an earlier page, this window takes its place.
local open: {Win.Row} = assert(Win.all())
for _, one in ipairs(open) do
  if one.id == own or one.name:find("^%+Docs%d*$") == nil then continue end
  if one.runs then
    assert(Win.act(one.id, "show"))
    assert(Win.type(one.id, words))
    assert(Win.act(one.id, "cursor"))
    return
  end
  assert(Win.write(one.id .. "/ctl", "delete"))
  local tag = assert(Win.read(own .. "/tag"))
  assert(Win.write(own .. "/ctl", "tag " .. tag:gsub("^%+Docs%d+", "+Docs")))
end

local events = Win.events(true)
Poll.run(function()
  assert(Win.write(own .. "/ctl", "view\nline " .. words .. "\ncursor"))
  --- The words of the tag, and the number of their last change.
  local typed, change = words, 1
  local function look()
    local mine = change
    Poll.spawn(function()
      find(typed, function(): boolean return mine == change end)
    end)
  end
  look()
  Win.resumes()
  for event in events do
    local kind = Json.string_of(event["kind"])
    if kind == "tag" then
      local tag, _ = Win.read(own .. "/tag")
      local now = String.trim((tag or ""):match("|(.*)$") or "")
      if now ~= typed then
        typed, change, best = now, change + 1, ""
        Win.resumes({ typed })
        look()
      end
    elseif kind == "line" then
      local line = String.trim(Json.string_of(event["text"]) or "")
      if line ~= typed then typed, change, best = line, change + 1, "" end
      -- The search while the person types can be late.
      if best == "" then find(typed, function(): boolean return true end) end
      if best ~= "" then assert(Win.write(own .. "/ctl", "plumb " .. best)) end
    end
  end
end)
