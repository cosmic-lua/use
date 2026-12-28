--- Runs the program of the windows (apps/windows/main.tl) for a test, without a browser. The test is the page: it sends what a person does in the
--- lines of JSON that app.js sends, and reads those that the page would draw.
---
---     Desk.run(function(desk)
---       desk:line("home.md", "echo hi")
---       desk:text("+echo", "hi\n")
---     end)
---
--- Each desk has its own home folder, a copy of this one. A test waits for a result (`wait`, `window`, `text`), and never for a time. After `write` and
--- all that uses it, the program has finished that action, and what it said about it is here.
---
--- Each desk compiles the programs again, which takes most of the time of a test. If the variable DESK_CACHE names a folder where the test can
--- write, all desks share it for this. The sandbox of a test does not let it write there.
---
--- A module of tests that uses this needs the policy that `desk_test.tl` has.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Test = require("cosmic.test")

local type Message = {string: Json.Value}

--- The time that a test waits for a result before it fails.
local PATIENCE <const> = Clock.seconds(40)

--- What the home folder begins with. The policy of a module of tests grants the same.
local FILES <const>: {string} = { "agent.md", "apps", "guide", "home.md", "kinds.txt", "lib", "practice", "settings.txt", "shortcuts.txt", "start.sh", "style.css", "themes", "views", "words.txt" }

--- A window or a column, as the page shows it.
local record Part
  id: string
  mut tag: string
  mut body: string
  --- Whether the program has sent the body, which follows the tag of a new window.
  mut full: boolean
  --- The rendered text, and the status at the right of the tag, as HTML.
  mut html: string
  mut status: string
  --- The state that its program reports, such as `working`.
  mut says: string
  --- The last `state` of a window: `rendered`, `running`, `changed`, `input`, `free` and others.
  mut state: Message
  mut marks: string
  --- The words of the tag that are commands.
  mut words: {string}
  --- The selection, which goes with each action.
  mut held?: Message
end

--- Returns the text between UTF-16 positions, for text that is ASCII, or by a walk over its characters.
local function units(text: string, from: integer, to: integer): string
  local out: mut {string} = {}
  local at = 0
  for char in text:gmatch(utf8.charpattern) do
    if at >= from and at < to then out[#out + 1] = char end
    at = at + (if #char == 4 then 2 else 1 end)
  end
  return table.concat(out)
end

--- Returns the length of `text` in UTF-16 units, in which the page counts.
local function length(text: string): integer
  local out = 0
  for char in text:gmatch(utf8.charpattern) do
    out = out + (if #char == 4 then 2 else 1 end)
  end
  return out
end

--- Returns the text that a person reads in HTML.
local function plain(html: string): string
  return (html:gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&amp;", "&"))
end

local function part_of(parts: mut {string: Part}, id: string): Part
  local part = parts[id]
  if part == nil then
    part = { id = id, tag = "", body = "", full = false, html = "", status = "", says = "", state = {}, marks = "", words = {} }
    parts[id] = part
  end
  return part
end

local class Desk
  record Options
    --- Files of the home folder that differ from those of the page, by path. `false` removes the file.
    files?: {string: string | false}
    env?: {string: string}
    --- The size of the page in pixels: 1000 by 700 by default.
    width?: integer
    height?: integer
    --- Whether the documentation of cosmic is there, which takes a second. Without this, no name has documentation.
    docs?: boolean
  end
  --- The home folder of this desk.
  home: string
  parts: mut {string: Part}
  --- The ids of the windows, by column.
  mut columns: mut {{string}}
  column_ids: mut {string}
  mut page_tag: string
  mut page_status: string
  --- All lines of the program, in order.
  said: mut {Message}
  --- Whether the program asked the page to load again.
  mut restart: boolean
  child: Child.Handle
  --- The size of the page.
  width: integer
  height: integer
  --- The descriptor that the program reads.
  input: integer
  writer: Stream.Writer
  mut ready: boolean
  mut ended: boolean
  mut sent: integer
  mut did: integer
  --- The number of the last [`Desk.write`]. The harness also sends the sizes of the parts.
  mut asked: integer
  --- The error of the last action, or nil.
  mut refused?: string
  --- The id of the window that the program last gave the cursor, or "".
  mut focused: string

  --- Applies one line of the program, as app.js does.
  function take(self, said: Message)
    self.said[#self.said + 1] = said
    local path, data = Json.string_of(said["path"]), Json.string_of(said["data"]) or ""
    if path == "page/tag" then
      self.page_tag = data
    elseif path == "page/layout" then
      while #self.columns > 0 do
        table.remove(self.columns)
        table.remove(self.column_ids)
      end
      for _, row in ipairs(assert(Json.decode_array(data))) do
        local column = Json.object_of(row) or {}
        local ids: mut {string} = {}
        for _, one in ipairs(Json.array_of(column["windows"]) or {}) do
          ids[#ids + 1] = Json.string_of((Json.object_of(one) or {})["id"]) or ""
        end
        self.columns[#self.columns + 1] = ids
        local column_id = Json.string_of(column["id"]) or ""
        self.column_ids[#self.column_ids + 1] = column_id
      end
    elseif path ~= nil then
      local id, file = path:match("^(.+)/(%a+)$")
      local part = part_of(self.parts, assert(id))
      if file == "tag" then
        part.tag = data
      elseif file == "body" then
        local add = Json.string_of(said["add"])
        part.full = true
        part.body = if add ~= nil then part.body .. add else data end
      elseif file == "state" then
        part.state = assert(Json.decode_object(data))
      elseif file == "marks" then
        part.marks = data
      end
    end
    local html, status, words = Json.string_of(said["html"]), Json.string_of(said["status"]), Json.string_of(said["words"])
    if html ~= nil then part_of(self.parts, html).html = data end
    if status == "page" then
      self.page_status = data
    elseif status ~= nil then
      part_of(self.parts, status).status = data
      part_of(self.parts, status).says = Json.string_of(said["says"]) or ""
    end
    if words ~= nil and words ~= "page" then
      local part = part_of(self.parts, words)
      local all: mut {string} = {}
      for _, pair in ipairs(Json.array_of(said["at"]) or {}) do
        local range = Json.array_of(pair) or {}
        all[#all + 1] = units(part.tag, Json.integer_of(range[1]) or 0, Json.integer_of(range[2]) or 0)
      end
      part.words = all
    end
    -- The program selects a part of a text.
    local chosen = Json.string_of(said["select"])
    if chosen ~= nil then
      local part = part_of(self.parts, chosen)
      local start, last = Json.integer_of(said["start"]) or 0, Json.integer_of(said["end"]) or 0
      part.held = { start = start, ["end"] = last, text = units(part.body, start, last) }
    end
    -- It shows a place, which is not a selection of the person.
    local shown = Json.string_of(said["show"])
    if shown ~= nil then
      local part = part_of(self.parts, shown)
      local start, last = Json.integer_of(said["start"]) or 0, Json.integer_of(said["end"]) or 0
      part.held = { start = start, ["end"] = last, text = units(part.body, start, last), jumped = true }
    end
    self.focused = Json.string_of(said["focus"]) or self.focused
    if said["restart"] == true then self.restart = true end
    if said["ready"] == true then self.ready = true end
    local did = Json.integer_of(said["did"])
    if did ~= nil then
      self.did = did
      if did == self.asked then self.refused = Json.string_of(said["error"]) end
    end
  end

  --- Returns what the page shows, for the message of a test that fails.
  function picture(self): string
    local out: mut {string} = { "the page: " .. self.page_tag .. "\n" }
    for at, ids in ipairs(self.columns) do
      out[#out + 1] = "column " .. tostring(at) .. "\n"
      for _, id in ipairs(ids) do
        local part = part_of(self.parts, id)
        out[#out + 1] = "  [" .. part.tag .. "] " .. part.status .. " " .. part.says .. "\n    " .. part.body:sub(1, 400):gsub("\n", "\n    ") .. "\n"
      end
    end
    return table.concat(out)
  end

  --- Waits until `is` returns a value that is not nil, and returns it. `what` says what the test waits for.
  function wait<T>(self, what: string, is: function(): T?): T
    local until_ns = Clock.monotonic_ns() + PATIENCE
    while true do
      local got = is()
      if got ~= nil then return got end
      if self.ended then
        error("the program of the windows ended before: " .. what .. "\n" .. self:picture(), 2)
      end
      if Clock.monotonic_ns() > until_ns then
        error("waited in vain for: " .. what .. "\n" .. self:picture(), 2)
      end
      assert(Clock.sleep(Clock.ms(2)))
    end
  end

  --- Writes to a path as the page does, and waits until the program has done it. An error is in `refused`.
  function write(self, path: string, data: string)
    self.sent = self.sent + 1
    local n = self.sent
    self.asked = n
    assert(self.writer:write(assert(Json.encode({ n = n, path = path, data = data })) .. "\n"))
    self:wait("the end of " .. path .. ": " .. data:sub(1, 200), function(): true?
      return if self.did >= n then true else nil end
    end)
  end

  --- Returns the ids of the windows, from the first column to the last.
  function ids(self): {string}
    local out: mut {string} = {}
    for _, ids in ipairs(self.columns) do
      for _, id in ipairs(ids) do
        out[#out + 1] = id
      end
    end
    return out
  end

  --- Returns the tags of the windows, from the first column to the last.
  function tags(self): {string}
    local out: mut {string} = {}
    for _, id in ipairs(self:ids()) do
      out[#out + 1] = part_of(self.parts, id).tag
    end
    return out
  end

  --- Returns the names of the windows, the first words of their tags.
  function names(self): {string}
    local out: mut {string} = {}
    for _, tag in ipairs(self:tags()) do
      out[#out + 1] = tag:match("^%s*([^%s|]*)") or ""
    end
    return out
  end

  --- Returns the window `name` if the page shows it now. `name` is the first word of its tag or its id. Of two windows with one name, the last one counts.
  function has(self, name: string): Part?
    local found: Part? = nil
    for _, id in ipairs(self:ids()) do
      local part = part_of(self.parts, id)
      if id == name or part.tag:match("^%s*([^%s|]*)") == name then found = part end
    end
    return found
  end

  --- Waits for the window `name`, and returns it.
  function window(self, name: string): Part
    return self:wait("the window " .. name, function(): Part?
      local part = self:has(name)
      return if part ~= nil and part.full then part else nil end
    end)
  end

  --- Waits until the text of the window `name` contains `text`, and returns the window.
  function text(self, name: string, text: string): Part
    return self:wait(name .. " with: " .. text, function(): Part?
      local part = self:has(name)
      return if part ~= nil and part.body:find(text, 1, true) ~= nil then part else nil end
    end)
  end

  --- Waits until the rendered text of the window `name` contains `html`, and returns the window.
  function drawn(self, name: string, html: string): Part
    return self:wait(name .. " with the HTML: " .. html, function(): Part?
      local part = self:has(name)
      return if part ~= nil and part.html:find(html, 1, true) ~= nil then part else nil end
    end)
  end

  --- Waits until a line of the program after the first `after` lines has a `key` that `is` accepts, and returns that line.
  function heard(self, key: string, is: function(said: Message): boolean, after?: integer): Message
    return self:wait("a line of the program with " .. key, function(): Message?
      for i = #self.said, (after or 0) + 1, -1 do
        local said = self.said[i]!
        if said[key] ~= nil and is(said) then return said end
      end
      return nil
    end)
  end

  --- Waits until the status of a window, or the state that its program reports, reads `text`.
  function status(self, name: string, text: string)
    self:wait("the status " .. text .. " of " .. name, function(): true?
      local part = self:has(name)
      return if part ~= nil and (part.says == text or plain(part.status) == text) then true else nil end
    end)
  end

  --- Waits until the program of the window `name` has ended.
  function over(self, name: string): Part
    return self:wait("the end of the program in " .. name, function(): Part?
      local part = self:has(name)
      return if part ~= nil and part.state["running"] == false then part else nil end
    end)
  end

  --- Returns the id for `name`: a window, or the id of a window or a column, or `page`.
  function id_of(self, name: string): string
    if name == "page" or String.starts_with(name, "page/") then return "page" end
    for _, id in ipairs(self.column_ids) do
      if id == name then return id end
    end
    return self:window(name).id
  end

  --- Waits until the program selects `text` in the window `name`.
  function selected(self, name: string, text: string)
    self:wait("the selection in " .. name .. " of: " .. text, function(): true?
      local part = self:has(name)
      return if part ~= nil and part.held ~= nil and part.held!["text"] == text then true else nil end
    end)
  end

  --- Waits until the tag of the window `name` has these command words, with a space between them.
  function commands(self, name: string, words: string)
    self:wait("the commands of " .. name .. ": " .. words, function(): true?
      local part = self:has(name)
      return if part ~= nil and table.concat(part.words, " ") == words then true else nil end
    end)
  end

  --- Sends a line of `ctl` for `name`, a window, the id of a column, or `page`. The selection of a window goes before it.
  function ctl(self, name: string, line: string)
    local id = self:id_of(name)
    local part = self:has(id)
    self:write(id .. "/ctl", (if part == nil then "" else "held " .. (if part.held ~= nil then assert(Json.encode(part.held!)) else "{}" end) .. "\n" end) .. line)
  end

  --- Presses the command `word` in a tag, or a button in a body.
  function press(self, name: string, word: string)
    self:ctl(name, "press " .. word)
  end

  --- Presses the link whose text is `text` in the rendered body or the status of a window. `apart` is a press with Cmd.
  function follow(self, name: string, text: string, apart?: boolean)
    local to = self:wait("the link " .. text .. " in " .. name, function(): string?
      local part = self:has(name)
      if part == nil then return nil end
      for attributes, inside in (part.html .. part.status):gmatch("<a%s([^>]*)>(.-)</a>") do
        if String.trim(plain(inside)) == text then
          return plain(attributes:match('data%-open="([^"]*)"') or attributes:match('href="([^"]*)"') or "")
        end
      end
      return nil
    end)
    to = (to:gsub("%%(%x%x)", function(digits: string): string
      return string.char(math.tointeger(tonumber(digits, 16)) or 0)
    end))
    if String.starts_with(to, "!") then
      self:press(name, to:sub(2))
    else
      self:ctl(name, (if apart == true then "apart" else "plumb" end) .. " " .. (to:gsub("^%./", "")))
    end
  end

  --- Clicks `times` in a window, at the first letter of `text`, and with `to` drags to the first letter of that text.
  function click(self, name: string, text: string, times: integer, to?: string)
    self:ctl(name, "select " .. tostring(self:place(name, text)) .. " " .. tostring(times) .. (if to ~= nil then " " .. tostring(self:place(name, to)) else "" end))
  end

  --- Returns the text that is selected in a window, or "".
  function held(self, name: string): string
    local held = self:window(name).held
    return if held ~= nil then Json.string_of(held["text"]) or "" else "" end
  end

  --- Returns the position of the first `text` in the source of a window, as the page counts it. Waits until the window contains it.
  function place(self, name: string, text: string): integer
    local body = self:text(name, text).body
    return length(body:sub(1, assert(body:find(text, 1, true)) - 1))
  end

  --- Types `words` after the bar of a tag, and presses Enter there. The tag must have a command word.
  function line(self, name: string, words: string)
    local id = self:id_of(name)
    -- The program adds the command words of a new window after its text. What is typed before that would remove them.
    if self:has(id) ~= nil then
      self:wait("the commands of " .. name, function(): true?
        return if #part_of(self.parts, id).words > 0 then true else nil end
      end)
    end
    local part = self:has(id)
    local old = if id == "page" then self.page_tag elseif part ~= nil then part.tag else (self.parts[id] or part_of(self.parts, id)).tag end
    local tag = String.trim(old:match("^[^|]*") or "") .. " | " .. words
    -- The page shows what the person types at once. The program does not send it back.
    if id == "page" then self.page_tag = tag else part_of(self.parts, id).tag = tag end
    self:write(id .. "/tag", tag)
    local at = length(tag)
    local what: mut {string: Json.Value} = { from = at, to = at, note = false, fresh = true }
    if part ~= nil and part.held ~= nil then what["held"] = part.held! end
    self:ctl(id, "enter " .. assert(Json.encode(what)))
  end

  --- Writes the whole text of a window, as a person who types there.
  function type(self, name: string, text: string)
    local part = self:window(name)
    part.body = text
    self:write(part.id .. "/body", text)
  end

  --- Selects the first `text` in the source of a window. An empty `text` removes the selection.
  function select(self, name: string, text: string)
    local part = self:window(name)
    -- The program can select a text that it has just changed. An answer to a message comes after that.
    self:room()
    local n = self.sent
    self:wait("an answer of the program", function(): true?
      return if self.did >= n then true else nil end
    end)
    if text == "" then
      part.held = nil
      return
    end
    local start = self:place(name, text)
    part.held = { start = start, ["end"] = start + length(text), text = text }
  end

  --- Returns the text of the file `name` in the home folder, or nil.
  function file(self, name: string): string?
    local text, _ = Fs.read(self.home .. "/" .. name)
    return text
  end

  --- Writes the file `name` in the home folder, as a program does.
  function put(self, name: string, text: string)
    assert(Fs.mkdirs(Fs.dirname(self.home .. "/" .. name)))
    assert(Fs.write(self.home .. "/" .. name, text))
  end

  --- Reports the size of each part, as the page does after each change of the layout. A line of text is 20 pixels high.
  function room(self)
    local rows: mut {Json.Value} = {}
    for _, id in ipairs(self.column_ids) do
      rows[#rows + 1] = { id = id, height = self.height - 50 }
    end
    for _, id in ipairs(self:ids()) do
      local _, lines = part_of(self.parts, id).body:gsub("\n", "")
      rows[#rows + 1] = { id = id, tag = 24, text = 20 * (lines + 1) }
    end
    self.sent = self.sent + 1
    assert(self.writer:write(assert(Json.encode({ n = self.sent, path = "page/room", data = assert(Json.encode({ width = self.width, zone = "UTC", parts = Json.array(rows) })) })) .. "\n"))
    -- The page shows two columns. A new column comes into view, and it is the last one.
    self.sent = self.sent + 1
    local view = assert(Json.encode({ first = self.column_ids[math.max(1, #self.column_ids - 1)] or "", fits = math.min(2, #self.column_ids), shares = "{}" }))
    assert(self.writer:write(assert(Json.encode({ n = self.sent, path = "page/view", data = view })) .. "\n"))
  end

  --- Ends the program as a person who closes the page, which keeps the state of the windows.
  function close(self)
    local _, _ = sys.close(self.input)
    assert(self.child:wait(Clock.seconds(10)))
  end
end

--- Returns the folder for what the programs of a desk compile.
local function cache_of(root: string): string
  local shared = Env.get("DESK_CACHE")
  if shared ~= nil and Fs.mkdirs(shared) ~= nil then
    local probe = shared .. "/" .. Fs.basename(root)
    if Fs.write(probe, "") ~= nil then
      assert(Fs.remove(probe))
      return shared
    end
  end
  return root .. "/cache"
end

--- Starts the program of the windows in the home folder `home`, and waits until it is ready.
local function start(home: string, options: Desk.Options): Desk
  local pipe = assert(sys.pipe())
  -- The program waits for its input beside its other tasks only if the pipe does not block.
  assert(sys.set_nonblocking(pipe.reader, true))
  local root = Fs.dirname(home)
  local env: mut {string: string} = { HOME = home, CAME = root .. "/came", DOCS = root .. "/docs", XDG_CACHE_HOME = cache_of(root), TMPDIR = root .. "/tmp", PATH = "/usr/bin:/bin", TERM = "dumb", COSMIC_MEASURE = root .. "/measures.db" }
  for name, value in pairs(options.env or {}) do
    env[name] = value
  end
  local started = Test.cosmic({ "main.tl" }, { cwd = home .. "/apps/windows", env = env, stdin = pipe.reader, stdout = "stream", stderr = "inherit", timeout_ns = Child.FOREVER })
  local child = assert(Child.start(started.argv, started.options))
  assert(sys.close(pipe.reader))
  local desk: Desk = { home = home, parts = {}, columns = {}, column_ids = {}, page_tag = "", page_status = "", said = {}, restart = false, child = child, input = pipe.writer, writer = Stream.to_fd(pipe.writer), ready = false, ended = false, sent = 0, did = 0, asked = 0, width = options.width or 1000, height = options.height or 700, refused = nil, focused = "" }
  Poll.spawn(function()
    for line in Stream.lines(assert(child.stdout_stream), 64 << 20):each() do
      local said = assert(Json.decode_object(line))
      desk:take(said)
      if said["path"] == "page/layout" then desk:room() end
    end
    desk.ended = true
  end)
  desk:wait("the start of the program", function(): true?
    return if desk.ready then true else nil end
  end)
  return desk
end

--- Closes the page and opens it again with a new machine: what is stored stays, and the programs have ended.
function Desk.again(desk: Desk): Desk
  desk:close()
  return start(desk.home, { width = desk.width, height = desk.height })
end

--- Runs `does` with a desk that has just started, within the [`Poll.run`] of the caller.
function Desk.within(does: function(desk: Desk), options?: Desk.Options)
  local its = options or {}
  local root <const> = assert(Fs.mkdtemp("desk-"))
  for _, name in ipairs({ "home", "came", "tmp", "docs" }) do
    assert(Fs.mkdirs(root .. "/" .. name))
  end
  for _, name in ipairs(FILES) do
    for _, folder in ipairs({ "home", "came" }) do
      assert(Fs.copy_tree(name, root .. "/" .. folder .. "/" .. name))
    end
  end
  for name, text in pairs(its.files or {}) do
    local path = root .. "/home/" .. name
    if text == false then
      assert(Fs.remove(path))
    else
      assert(Fs.mkdirs(Fs.dirname(path)))
      assert(Fs.write(path, text))
    end
  end
  if its.docs ~= true then assert(Fs.write(root .. "/docs/names.tsv", "")) end
  assert(Fs.symlink("../../lib", root .. "/home/apps/windows/lib"))
  local desk = start(root .. "/home", its)
  does(desk)
  local _, _ = desk.child:close()
end

--- Runs `does` with a desk that has just started.
function Desk.run(does: function(desk: Desk), options?: Desk.Options)
  Poll.run(function() Desk.within(does, options) end)
end

return Desk
