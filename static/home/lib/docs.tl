--- Writes the documentation of cosmic as files in the folder /docs, one for each module, guide, command and error. The files are Markdown, so that
--- they open, link and search like any other text. The folder is in memory, and the page writes it again each time it loads. A test names its own
--- folder in DOCS.

local Child = require("cosmic.child")
local type Failure = require("cosmic.failure")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")

local record Docs
  --- The folder of the files.
  ROOT: string
  --- A name that has documentation, such as [`Fs.read`], its address, and the first sentence about it.
  record Name
    name: string
    address: string
    about: string
  end
  --- A folder of files that explains itself: the path of its `README`, the first line of it, and all of it.
  record Service
    folder: string
    address: string
    about: string
    text: string
  end
end
Docs.ROOT = Env.get("DOCS") or "/docs"

--- The file with a line for each name: the name, its address and the first sentence, with tabs between them.
local NAMES <const> = Docs.ROOT .. "/names.tsv"
--- A list with more names than this is folded.
local LISTED_MOST <const> = 12

--- Returns the path of the page `address`, such as `docs/cosmic.fs` or `guides/sql`.
local function path_of(address: string): string
  local folder, name = address:match("^(%l+)/(.+)$")
  if folder == nil or name == nil then
    return Docs.ROOT .. "/" .. (if address == "docs" then "modules" else address end) .. ".md"
  end
  return Docs.ROOT .. "/" .. (if folder == "docs" then "" else folder .. "/" end) .. name .. ".md"
end

--- Returns the first sentence of `text`, without links.
local function sentence(text: string): string
  local plain = text:gsub("%[([^%]]*)%]%([^)]*%)", "%1"):gsub("%s+", " ")
  return String.trim(plain:match("^(.-[.:])%s") or plain)
end

--- One heading of a page: its line, its words, and the first sentence below it.
local record Heading
  mut line: integer
  words: string
  mut about: string
end

--- Returns the headings of a page. A line in a code block is not a heading.
local function headings(lines: {string}): mut {Heading}
  local out: mut {Heading} = {}
  local fenced = false
  local last: Heading? = nil
  for i, line in ipairs(lines) do
    if line:find("^%s*```") ~= nil then
      fenced = not fenced
    elseif not fenced then
      local words = line:match("^##+ (.+)$")
      if words ~= nil then
        last = { line = i, words = words:gsub("`", ""), about = "" }
        out[#out + 1] = last
      elseif last ~= nil and last.about == "" and line:find("^%s*[-|#>]") == nil and line ~= "" then
        -- The sentence can continue on the next lines.
        local rest: mut {string} = {}
        for k = i, #lines do
          local more = lines[k] or ""
          if more == "" then break end
          rest[#rest + 1] = more
        end
        last.about = sentence(table.concat(rest, " "))
      end
    end
  end
  return out
end

--- Returns the anchor of a heading: the words themselves, or their form in the address of a guide.
local function anchor(words: string): string
  return (words:lower():gsub("[^%w%s_-]", ""):gsub("%s", "-"))
end

--- Runs `command` to its end. A reload of the page ends a program that computes and does not wait, so this starts the
--- program again after each of a few reloads.
local function run(command: {string}, folder?: string): (Child.Result) | (nil, Failure)
  local options: Child.Options = { cwd = folder, timeout_ns = Child.FOREVER, stdout = "capture", stderr = "capture", process_group = false, capture_limit = 64 << 20 }
  local tries = 0
  while true do
    tries = tries + 1
    local result, why = Child.run(command, options)
    if result == nil then return nil, why end
    if result.signal == nil or tries == 5 then return result end
  end
end

--- Writes all files. Returns the number of pages.
function Docs.lay(): (integer) | (nil, Failure)
  local result, why = run({ assert(Proc.executable()), "docs", "--book" })
  if result == nil then return nil, why end
  if not result.ok then return nil, Failure.new(result.stderr or "") end
  local book, bad = Json.decode_object(result.stdout or "")
  if book == nil then return nil, bad end
  local pages = Json.object_of(book["pages"]) or {}
  --- The text of each page, and the line of each anchor.
  local texts: mut {string: {string}} = {}
  local lines_of: mut {string: mut {string: integer}} = {}
  local abouts: mut {string: string} = {}
  for address, value in pairs(pages) do
    local page = Json.object_of(value) or {}
    local lines = String.split(Json.string_of(page["markdown"]) or "", "\n")
    local its = headings(lines)
    local at: mut {string: integer} = {}
    abouts[address] = Json.string_of(page["about"]) or ""
    -- A page of a module begins with a list of its names, before the first of them.
    local first = its[1]
    if String.starts_with(address, "docs/") and #its > 1 and first ~= nil then
      local list: mut {string} = {}
      local folded = #its > LISTED_MOST
      if folded then
        list[#list + 1] = "<details>"
        list[#list + 1] = "<summary>" .. tostring(#its) .. " names</summary>"
        list[#list + 1] = ""
      end
      local before = #list
      local added = before + #its + 1 + (if folded then 2 else 0 end)
      for _, one in ipairs(its) do
        list[#list + 1] = "- [`" .. one.words .. "`](/" .. address .. "#" .. one.words .. ")" .. (if one.about ~= "" then " " .. one.about else "" end)
      end
      list[#list + 1] = ""
      if folded then
        list[#list + 1] = "</details>"
        list[#list + 1] = ""
      end
      local whole: mut {string} = {}
      for i = 1, first.line - 1 do
        whole[i] = lines[i] or ""
      end
      for _, line in ipairs(list) do
        whole[#whole + 1] = line
      end
      for i = first.line, #lines do
        whole[#whole + 1] = lines[i] or ""
      end
      lines = whole
      for _, one in ipairs(its) do
        one.line = one.line + added
      end
    end
    for _, one in ipairs(its) do
      at[one.words], at[anchor(one.words)] = one.line, one.line
      if one.about ~= "" then abouts[address .. "#" .. one.words] = one.about end
    end
    texts[address], lines_of[address] = lines, at
  end
  --- Returns the file and the line for an address of the book, or nil if there is no such page.
  local function place(address: string): string?
    local page, hash = address:match("^([^#]*)#?(.*)$")
    if page == nil or pages[page] == nil then return nil end
    local line = (lines_of[page] or {})[hash or ""]
    return path_of(page) .. (if line ~= nil then ":" .. tostring(line) else "" end)
  end
  for _, folder in ipairs({ "guides", "help", "errors", "try" }) do
    local made, unmade = Fs.mkdirs(Docs.ROOT .. "/" .. folder)
    if made == nil then return nil, unmade end
  end
  local count = 0
  local names_of = Json.object_of(book["names"]) or {}
  --- Returns `line` with a link on each name in code that has documentation, such as [`Fs.read`].
  local function linked(line: string): string
    return (line:gsub("(%[?)`([%w_]+%.[%w_.]+)`", function(open: string, name: string): string?
      local address = Json.string_of(names_of[name])
      if open ~= "" or address == nil then return nil end
      return "[`" .. name .. "`](/" .. address .. ")"
    end))
  end
  for address, lines in pairs(texts) do
    local out: mut {string} = {}
    local fenced = false
    for i, line in ipairs(lines) do
      if line:find("^%s*```") ~= nil then fenced = not fenced end
      local plain = fenced or line:find("^#") ~= nil or line:find("^    ") ~= nil
      out[i] = if plain then line else linked(line) end
    end
    local text = table.concat(out, "\n"):gsub("%]%(/([%l]+[^)%s]*)%)", function(to: string): string?
      local example = to:match("^try/(.+)$")
      if example ~= nil then return "](<!Docs --try " .. example .. ">)" end
      local there = place(to)
      return if there ~= nil then "](" .. there .. ")" else nil end
    end)
    local ok, unwritten = Fs.write(path_of(address), text)
    if ok == nil then return nil, unwritten end
    count = count + 1
  end
  for name, source in pairs(Json.object_of(book["programs"]) or {}) do
    local ok, unwritten = Fs.write(Docs.ROOT .. "/try/" .. name .. ".tl", Json.string_of(source) or "")
    if ok == nil then return nil, unwritten end
  end
  local names: mut {string} = {}
  for name, value in pairs(names_of) do
    local address = Json.string_of(value) or ""
    names[#names + 1] = name .. "\t" .. (place(address) or "") .. "\t" .. (if address:match("#(.+)$") == name or address:find("#", 1, true) == nil then abouts[address] or "" else "" end)
  end
  table.sort(names)
  -- A program that finds this file finds all pages.
  local ok, unwritten = Fs.write(NAMES, table.concat(names, "\n") .. "\n")
  if ok == nil then return nil, unwritten end
  return count
end

--- Returns all names, or nil if the files are not written yet.
function Docs.names(): {Docs.Name}?
  local text, _ = Fs.read(NAMES)
  if text == nil then return nil end
  local out: mut {Docs.Name} = {}
  for line in String.lines(text) do
    local name, address, about = line:match("^([^\t]*)\t([^\t]*)\t(.*)$")
    if name ~= nil and address ~= nil and about ~= nil then
      out[#out + 1] = { name = name, address = address, about = about }
    end
  end
  return out
end

--- The folders with a folder for each service, the services of the machine itself, and how long all services together can take to give their `README`:
--- one on another computer can be out of reach. `/net/tailnet` is not here, because to read it starts the node of the tailnet.
local SERVICES <const>, OWN <const>, PATIENCE <const> = { "/mnt", "/n" }, { "/prog", "/cmd" }, Clock.seconds(3)

--- Returns the services with a `README`, sorted by folder. `/n/NAME` is left out if it is the service `/mnt/NAME`.
function Docs.services(): {Docs.Service}
  local texts: mut {string: string} = {}
  Poll.within(function()
    local reads: mut {Poll.Task} = {}
    local function read_from(folder: string)
      table.insert(reads, Poll.spawn(function()
        local text, _ = Fs.read(folder .. "/README")
        if text ~= nil then texts[folder] = text end
      end))
    end
    for _, folder in ipairs(OWN) do
      read_from(folder)
    end
    for _, root in ipairs(SERVICES) do
      table.insert(reads, Poll.spawn(function()
        local names, _ = Fs.list(root)
        for _, name in ipairs(names or {}) do
          read_from(root .. "/" .. name)
        end
      end))
    end
    local ends = Clock.monotonic_ns() + PATIENCE
    -- A folder adds its services before its own task ends.
    local i = 1
    while i <= #reads do
      local read = reads[i]!
      local _, _ = read:join(math.max(ends - Clock.monotonic_ns(), 0))
      read:cancel()
      i = i + 1
    end
  end)
  local out: mut {Docs.Service} = {}
  for folder, text in pairs(texts) do
    if texts["/mnt/" .. Fs.basename(folder)] == text and not String.starts_with(folder, "/mnt/") then
      continue
    end
    local about = String.trim(text:match("^[^\n]*") or "")
    out[#out + 1] = { folder = folder, address = folder .. "/README", about = about, text = text }
  end
  table.sort(out, function(a: Docs.Service, b: Docs.Service): boolean return a.folder < b.folder end)
  return out
end

--- Returns true if the file `name` is a page of the documentation.
function Docs.holds(name: string): boolean
  return String.starts_with(name, Docs.ROOT .. "/")
end

--- Returns true if all pages are there as files.
function Docs.written(): boolean
  return Fs.stat(NAMES) ~= nil
end

--- Whether the files are written, or are being written.
local state = ""

--- Writes the files if they are not written yet, by the app Docs, and waits until all of them are there.
function Docs.ready(): (true) | (nil, Failure)
  while state == "started" do
    local ok, why = Clock.sleep(Clock.ms(20))
    if ok == nil then return nil, why end
  end
  if state == "done" or Docs.written() then return true end
  state = "started"
  local program = Own.app("Docs")
  local result, why = run({ assert(Proc.executable()), program, "--lay" }, Own.CAME)
  state = if result ~= nil and Child.shell_status(result) == 0 then "done" else "" end
  if result == nil then return nil, why end
  if state == "" then
    return nil, Failure.new("The documentation is not available: " .. (result.stderr or "") .. (result.stdout or ""))
  end
  return true
end

return Docs
