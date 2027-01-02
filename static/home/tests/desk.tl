--- Runs the program of the windows (apps/windows/main.tl) for a test, without a browser. The test is the page: it sends what a person does in the
--- lines of JSON that app.js sends, and reads those that the page would draw, by /dev/draw as `cosmic machine` has it.
---
---     Desk.run(function(desk)
---       desk:line("home.md", "echo hi")
---       desk:text("+echo", "hi\n")
---     end)
---
--- Each desk has its own home folder and its own /use, a copy of this folder, which are bound as static/boot.tl does it. A test waits for a result (`wait`, `window`, `text`), and never for a time. After `write` and
--- all that uses it, the program has finished that action, and what it said about it is here.
---
--- If the variable DESK_CACHE names a folder where the test can write, all desks share there what they compile. Otherwise each desk compiles the
--- programs again, which takes most of the time of a test. The sandbox of a test does not let it write there.
---
--- A module of tests that uses this needs the policy that `desk_test.tl` has.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Directory = require("cosmic.directory")
local Codec = require("cosmic.codec")
local Draw = require("cosmic.draw.srv")
local Dump = require("cosmic.volume.srv")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Programs = require("cosmic.proc.srv")
local Service = require("cosmic.service")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")
local Test = require("cosmic.test")
local Volume = require("cosmic.volume")

--- A selection, as the page sends it.
local type Held = {string: Json.Value}
local MESSAGE <const> = Shape.record_of("lib.host.Message"):strict()

--- The time that a test waits for a result before it fails.
local PATIENCE <const> = Clock.seconds(40)

--- What the home folder begins with. The policy of a module of tests grants the same.
local FILES <const>: {string} = { "agent.md", "apps", "guide", "home.md", "kinds.tl", "lib", "own", "plumbing.tl", "practice", "services", "settings.tl", "shortcuts.tl", "start.sh", "theme.tl", "themes", "views" }

--- A window or a column, as the page shows it.
local record Part
  id: string
  mut tag: string
  mut body: string
  --- The number of the last update of the body.
  mut on?: integer
  --- Whether the program has sent the body, which follows the tag of a new window.
  mut full: boolean
  --- The rendered text, and the status at the right of the tag, as HTML.
  mut html: string
  --- The blocks of it.
  mut blocks?: {Host.Block}
  mut status: string
  --- The state that its program reports, such as `works`.
  mut says: string
  --- What the words in its tag are for (`mode`).
  mut mode?: string
  --- The text in its field for messages.
  mut draft?: string
  --- The last state of a window.
  mut state?: Host.State
  mut marked: {Host.Marked}
  --- The headings of the text and their sections.
  mut sections: {Host.Section}
  --- The words of the tag that are commands, without those that have nothing to do now, which are in `dim`.
  mut words: {string}
  mut dim: {string}
  --- The selection, which goes with each action.
  mut held?: Held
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
    part = { id = id, tag = "", body = "", full = false, html = "", status = "", says = "", marked = {}, sections = {}, words = {}, dim = {} }
    parts[id] = part
  end
  return part
end

local class Desk
  record Options
    --- Files of the home folder that differ from those of the page, by path. `false` removes the file.
    files?: {string: string | false}
    env?: {string: string}
    --- The hosts that have a key. There are none by default.
    keys?: {string}
    --- The size of the page in pixels: 1000 by 700 by default.
    width?: integer
    height?: integer
    --- Whether the documentation of cosmic is there, which takes a second. Without this, no name has documentation.
    docs?: boolean
    --- Whether the home folder is on a disk of cosmic, as in the page.
    disk?: boolean
  end
  --- The home folder of this desk.
  home: string
  --- The variables that the test added.
  env?: {string: string}
  parts: mut {string: Part}
  --- The ids of the windows, by column.
  mut columns: mut {{string}}
  --- The numbers of the columns in view, such as `2,3`.
  mut seen: string
  column_ids: mut {string}
  mut page_tag: string
  mut page_status: string
  --- All lines of the program, in order.
  said: mut {Host.Message}
  --- Whether the program asked the page to load again.
  mut restart: boolean
  child: Child.Handle
  --- The size of the page.
  mut width: integer
  height: integer
  --- The screen on which the program draws, and the id with which it does.
  screen: Draw.Screen
  mut id: string
  files: Directory.Served
  mut ready: boolean
  mut ended: boolean
  --- Whether the page was closed.
  mut closed: boolean
  --- The desk that [`Desk.again`] opened after this one, or nil.
  mut later?: Desk
  mut sent: integer
  mut did: integer
  --- The number of the last [`Desk.write`]. The harness also sends the sizes of the parts.
  mut asked: integer
  --- The error of the last action, or nil.
  mut refused?: string
  --- The id of the window that the program last gave the cursor, or "".
  mut focused: string
  --- The id of the window that the program last made the active one, or "".
  mut active: string

  --- The clipboard: the bytes of each form in base64, by type. With `no_board`, the host refuses with these words.
  mut board: {string: string}
  mut no_board?: string
  --- The pictures that the host gives, by the id of a window, and "" for the page. The host refuses another window.
  mut pictures: mut {string: string}

  --- The next answer to `sel`, such as that of a host that has not drawn the last changes of a text yet.
  mut late?: {string: Json.Value}

  --- Answers the question `said` of the program.
  function answer(self, said: Host.Message, its: {string: Json.Value})
    self.sent = self.sent + 1
    self.screen:act(self.id, assert(Json.encode({ n = self.sent, path = "page/answer", data = assert(Json.encode({ ...its, n = assert(said.n) })) })))
  end

  --- Applies one line of the program, as app.js does.
  function take(self, said: Host.Message)
    self.said[#self.said + 1] = said
    local kind, id = said.kind, said.id or ""
    local text, html = said.text or "", said.html or ""
    if kind == "info" then
      self:answer(said, { facts = { app = "test", commit = ("ab"):rep(20), width = self.width, height = self.height, used = 2500000, locked = false, name = "home", names = Json.array({ "work", "home" }) } })
      return
    end
    if kind == "snarf" then
      if said.how == "copy" and self.no_board == nil then self.board = assert(said.forms) end
      local types: mut {string} = {}
      local forms: mut {string: Json.Value} = {}
      for name, data in pairs(self.board) do
        types[#types + 1] = name
        if said.how == "read" and (said.name == nil or said.name == name) then
          forms[name] = data
        end
      end
      table.sort(types)
      self:answer(said, if self.no_board ~= nil then { error = self.no_board! } else { types = Json.array(types), forms = forms } end)
      return
    end
    if kind == "screen" then
      local data = self.pictures[id]
      self:answer(said, if data ~= nil then { data = Codec.base64(data) } else { error = "this window is not on the page" } end)
      return
    end
    if kind == "sel" then
      local part, late = self.parts[id], self.late
      self.late = nil
      self:answer(said, if late ~= nil then late elseif part ~= nil then { dot = part.held or {}, on = part.on or Json.null } else { error = "this window is not on the page" } end)
      return
    end
    if id == "page" then
      if kind == "tag" then self.page_tag = text end
      if kind == "status" then self.page_status = html end
      return
    end
    if id ~= "" and kind ~= "layout" then
      local part = part_of(self.parts, id)
      if kind == "tag" then
        part.tag = text
      elseif kind == "body" then
        part.full, part.body, part.on = true, text, said.n
      elseif kind == "more" then
        part.full, part.body, part.on = true, part.body .. text, said.n
      elseif kind == "state" then
        part.state = said.state
      elseif kind == "draft" then
        part.draft = text
      elseif kind == "marks" then
        part.marked = assert(said.marked)
      elseif kind == "html" then
        local old, blocks = part.blocks or {}, said.blocks or {}
        local from = said.from or 1
        assert(from >= 1 and from + (said.gone or 0) - 1 <= #old, "the host does not have the blocks that go")
        local now: mut {Host.Block} = {}
        for n = 1, from - 1 do
          now[n] = old[n]!
        end
        for _, block in ipairs(blocks) do
          now[#now + 1] = block
        end
        if said.gone ~= nil then
          for n = from + said.gone!, #old do
            now[#now + 1] = old[n]!
          end
        end
        local all: mut {string} = {}
        for n, block in ipairs(now) do
          all[n] = block.html
        end
        part.blocks, part.html = now, table.concat(all)
      elseif kind == "sections" then
        part.sections = assert(said.sections)
      elseif kind == "status" then
        part.status = html
        -- The words do not say the state, because the sign of the handle does.
        local work, says = said.work or "", said.says or ""
        part.says = work .. (if work ~= "" and says ~= "" then ": " else "" end) .. says
      elseif kind == "mode" then
        part.mode = said.how or ""
      elseif kind == "words" then
        local all, dim: mut {string}, mut {string} = {}, {}
        for _, range in ipairs(assert(said.dim)) do
          dim[#dim + 1] = units(part.tag, range[1]!, range[2]!)
        end
        for _, range in ipairs(assert(said.ranges)) do
          local word = units(part.tag, range[1]!, range[2]!)
          if (" " .. table.concat(dim, " ") .. " "):find(" " .. word .. " ", 1, true) == nil then
            all[#all + 1] = word
          end
        end
        part.words, part.dim = all, dim
      elseif kind == "select" or kind == "show" then
        -- A place that the program shows is not a selection of the person.
        local from, to = assert(said.from), assert(said.to)
        part.held = { start = from, ["end"] = to, text = units(part.body, from, to), jumped = kind == "show" }
      elseif kind == "focus" then
        self.focused, self.active = id, id
      elseif kind == "active" then
        self.active = id
      end
    elseif kind == "layout" then
      while #self.columns > 0 do
        table.remove(self.columns)
        table.remove(self.column_ids)
      end
      local seen: mut {string} = {}
      for _, column in ipairs(assert(said.columns)) do
        local ids: mut {string} = {}
        for _, one in ipairs(column.windows) do
          ids[#ids + 1] = one.id
        end
        self.columns[#self.columns + 1] = ids
        self.column_ids[#self.column_ids + 1] = column.id
        if column.seen == true then seen[#seen + 1] = tostring(#self.column_ids) end
      end
      self.seen = table.concat(seen, ",")
    elseif kind == "restart" then
      self.restart = true
    elseif kind == "ready" then
      self.ready = true
    elseif kind == "did" then
      self.did = assert(said.n)
      if self.did == self.asked then self.refused = said.error end
    end
  end

  --- The names of the windows in view, by column, such as `home.md a.txt | b.txt`.
  function shown(self): string
    local out: mut {string} = {}
    for i = #self.said, 1, -1 do
      local columns = self.said[i]!.columns
      if columns == nil then continue end
      for n, column in ipairs(columns) do
        local names: mut {string} = {}
        for _, one in ipairs(column.windows) do
          if one.seen then
            names[#names + 1] = (part_of(self.parts, one.id).tag:match("^%s*([^%s|]*)")) or ""
          end
        end
        out[n] = table.concat(names, " ")
      end
      break
    end
    return table.concat(out, " | ")
  end

  --- Returns the window `name` as the last layout has it.
  function row(self, name: string): Host.Row
    local id = self:window(name).id
    for i = #self.said, 1, -1 do
      for _, column in ipairs(self.said[i]!.columns or {}) do
        for _, one in ipairs(column.windows) do
          if one.id == id then return one end
        end
      end
    end
    error(name .. " is in no layout")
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
  function write(self, path: string, data: string, on?: integer, lines?: integer, at?: integer)
    self.sent = self.sent + 1
    local n = self.sent
    self.asked = n
    self.screen:act(self.id, assert(Json.encode({ n = n, path = path, data = data, on = on or Json.null, lines = lines or Json.null, at = at or Json.null })))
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
  function heard(self, kind: Host.Kind, is: function(said: Host.Message): boolean, after?: integer): Host.Message
    return self:wait("the message " .. kind .. " of the program", function(): Host.Message?
      for i = #self.said, (after or 0) + 1, -1 do
        local said = self.said[i]!
        if said.kind == kind and is(said) then return said end
      end
      return nil
    end)
  end

  --- Waits until the status of a window, or the state that its program reports with what it says, such as `works: Add`, reads `text`.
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
      return if part ~= nil and part.state ~= nil and not part.state!.running then part else nil end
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

  --- Returns the folder of the files of a window or a column, or of the page (/mnt/acme/README).
  function at(self, name: string): string
    local id = self:id_of(name)
    return "/mnt/acme/" .. (if id == "page" then "screens/main" else id end)
  end

  --- Runs `line` in a window of its own from the window `from`, or home.md, as a program does. It appears in the column `column`, if given.
  function starts(self, line: string, column?: integer | string, from?: string)
    local name = from or "home.md"
    local lines = "from " .. self:id_of(name) .. "\n" .. (if column ~= nil then "column " .. tostring(column) .. "\n" else "" end) .. "run " .. line .. "\n"
    self:put("starts", lines)
    self:line(name, "cat ~/starts > /mnt/acme/new/ctl; rm ~/starts")
    self:wait("the start of " .. line, function(): true?
      return if self:file("starts") == nil then true else nil end
    end)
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

  --- Types `text` in the field for messages of a window, and sends it with `Send`, or with Cmd+Shift+Enter if `now` is true.
  function say(self, name: string, text: string, now?: boolean)
    self:draft(name, text)
    self:ctl(name, if now == true then "say now" else "say" end)
  end

  --- Types `text` in that field.
  function draft(self, name: string, text: string)
    local id = self:id_of(name)
    self:wait("the field of " .. name, function(): true?
      local part = self:has(id)
      return if part ~= nil and part.state ~= nil and part.state!.input then true else nil end
    end)
    part_of(self.parts, id).draft = text
    self:write(id .. "/draft", text)
  end

  --- Presses the command `word` in a tag, or a button in a body.
  function press(self, name: string, word: string)
    self:ctl(name, "press " .. word)
  end

  --- Presses the link whose text is `text` in the rendered body or the status of a window.
  function follow(self, name: string, text: string)
    local to = self:wait("the link " .. text .. " in " .. name, function(): string?
      local part = self:has(name)
      if part == nil then return nil end
      for attributes, inside in (part.html .. part.status):gmatch("<a%s([^>]*)>(.-)</a>") do
        if String.trim(plain(inside)) == text then
          local press = attributes:match('data%-press="([^"]*)"')
          return if press ~= nil then "press " .. plain(press) else "plumb " .. plain(attributes:match('data%-open="([^"]*)"') or "") end
        end
      end
      return nil
    end)
    self:ctl(name, to)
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

  --- Types `words` over the selection in the body of a window, and presses Enter. The words are a comment.
  function comment(self, name: string, words: string)
    self:line(name, words, true)
  end

  --- Waits until the page has an open comment on the window `name` whose last text is `words`, and returns the words that it is on.
  function commented(self, name: string, words: string): string
    return self:wait("the comment " .. words .. " on " .. name, function(): string?
      local part = self:has(name)
      if part == nil then return nil end
      for i = #self.said, 1, -1 do
        local said = self.said[i]!
        if said.kind ~= "drawing" or said.id ~= part.id then continue end
        for _, one in ipairs(said.comments or {}) do
          if String.ends_with(one.line:gsub(" %(%d+%)$", ""), ": " .. words) then
            -- In a window that opens now, the comments can come before its text. They are then on no words, and come again.
            local on = units(part.body, one.on.from, one.on.to)
            return if on ~= "" then on else nil end
          end
        end
        return nil
      end
      return nil
    end)
  end

  --- Types `words` after the bar of a tag, and presses Enter there. The tag must have a command word. If `asking` is true, the person typed the words in
  --- the body.
  function line(self, name: string, words: string, asking?: boolean)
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
    if asking == true then self:ctl(id, "words") end
    self:write(id .. "/tag", tag)
    local at = length(tag)
    local what: mut {string: Json.Value} = { tag = tag, from = at, to = at, fresh = true }
    self:ctl(id, "enter " .. assert(Json.encode(what)))
  end

  --- Types `words` after the bar of a tag.
  function bar(self, name: string, words: string)
    local id = self:id_of(name)
    local part = part_of(self.parts, id)
    part.tag = String.trim(part.tag:match("^[^|]*") or "") .. " | " .. words
    self:write(id .. "/tag", part.tag)
  end

  --- Presses Enter behind the last word of a tag. `more` is the rest of the state, such as `"back":true` for Shift.
  function enter(self, name: string, more?: string)
    local tag = if name == "page" then self.page_tag else part_of(self.parts, self:id_of(name)).tag end
    local at = tostring(length(tag))
    self:ctl(name, ('enter {"tag":%s,"from":%s,"to":%s,"here":true,"fresh":true%s}'):format(assert(Json.encode(tag)), at, at, if more ~= nil then "," .. more else "" end))
  end

  --- Writes the whole text of a window, as a person who types there. `on` is the number of an earlier update of the text, if the page did not have
  --- the later ones yet. `lines` is the number of lines that end in it, if the person pasted them.
  --- `at` is the cursor after it, for a text with closed sections.
  function type(self, name: string, text: string, on?: integer, lines?: integer, at?: integer)
    -- A new window shows its name before its text.
    local part = self:window(name)
    if on == nil then self:settle() end
    local had = on or part.on
    part.body = text
    self:write(part.id .. "/body", text, had, lines, at)
  end

  --- Types `words` at the end of the text of a window. A `\n` is Enter.
  function types(self, name: string, words: string)
    local part = self:window(name)
    self:settle()
    local _, lines = words:gsub("\n", "")
    self:type(name, part.body .. words, part.on, if lines > 0 then lines else nil end)
  end

  --- Selects the first `text` in the source of a window. An empty `text` removes the selection.
  function select(self, name: string, text: string)
    local part = self:window(name)
    -- The program can select a text that it has just changed. An answer to a message comes after that.
    self:settle()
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

  --- Changes which hosts have a key, as the service of the keys does.
  function keys(self, hosts: {string})
    assert(Fs.write(Fs.dirname(self.home) .. "/factotum/ctl", Desk.listed(hosts)))
  end

  --- Waits until the page has what the program sent before now.
  function settle(self)
    self:room()
    local n = self.sent
    self:wait("an answer of the program", function(): true?
      return if self.did >= n then true else nil end
    end)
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
    self.screen:act(self.id, assert(Json.encode({ n = self.sent, path = "page/room", data = assert(Json.encode({ width = self.width, least = 320, single = self.width <= 600, zone = "UTC", parts = Json.array(rows) })) })))
  end

  --- Ends the program as a person who closes the page, which keeps the state of the windows. The program ends all programs of its windows.
  function close(self)
    if self.closed then return end
    self.closed = true
    self.screen:leave(self.id)
    assert(self.child:wait(Clock.seconds(10)))
    self.files:close()
  end

  --- Ends what still runs of this desk and of those that [`Desk.again`] opened after it, when the test has passed.
  function finish(self)
    if not self.closed then
      self.closed = true
      self.screen:leave(self.id)
      local late = Clock.monotonic_ns() + Clock.seconds(10)
      while not self.ended and Clock.monotonic_ns() < late do
        assert(Clock.sleep(Clock.ms(2)))
      end
      local _, _ = self.child:close()
      self.files:close()
    end
    if self.later ~= nil then self.later!:finish() end
  end
end

--- Returns the text of the file with the keys of `hosts`, without the secrets.
function Desk.listed(hosts: {string}): string
  local out: mut {string} = {}
  for _, host in ipairs(hosts) do
    out[#out + 1] = "key " .. assert(Json.encode({ host = host, proto = "header" })) .. "\n"
  end
  return table.concat(out)
end

--- Returns the folder for what the programs of a test compile, whose own folder is `root`.
function Desk.cache_of(root: string): string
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
  local screen = Draw.screen()
  local files = assert(Directory.serve("/dev/draw", screen:files()))
  local root = Fs.dirname(home)
  local env: mut {string: string} = { HOME = home, DOCS = root .. "/docs", XDG_CACHE_HOME = Desk.cache_of(root), TMPDIR = root .. "/tmp", PATH = "/usr/bin:/bin", TERM = "dumb", COSMIC_MEASURE = root .. "/measures.db" }
  -- A socket cannot be on a disk of cosmic.
  if options.disk == true then env["XDG_STATE_HOME"] = root .. "/state" end
  for name, value in pairs(options.env or {}) do
    env[name] = value
  end
  local started = Test.cosmic({ "/use/apps/windows/main.tl" }, { cwd = "/use", env = env, stdin = "null", stdout = "inherit", stderr = "inherit", timeout_ns = Child.FOREVER })
  local child = assert(Child.start(started.argv, started.options))
  local desk: Desk = { home = home, env = options.env, parts = {}, columns = {}, seen = "", column_ids = {}, page_tag = "", page_status = "", said = {}, restart = false, child = child, screen = screen, id = "", files = files, ready = false, ended = false, closed = false, later = nil, late = nil, sent = 0, did = 0, asked = 0, width = options.width or 1000, height = options.height or 700, refused = nil, focused = "", active = "", board = {}, no_board = nil, pictures = {} }
  screen.draws = function(id: string, lines: {string})
    -- No page answers any more.
    if desk.closed then return end
    desk.id = id
    for _, line in ipairs(lines) do
      local said = assert(MESSAGE:decode_into(line))
      desk:take(said)
      if said.kind == "layout" then desk:room() end
    end
  end
  Poll.spawn(function()
    local _, _ = child:wait()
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
  local later = start(desk.home, { width = desk.width, height = desk.height, env = desk.env })
  desk.later = later
  return later
end

--- Runs `does` with a desk that has just started, within the [`Poll.run`] of the caller.
function Desk.within(does: function(desk: Desk), options?: Desk.Options)
  local its = options or {}
  local root <const> = assert(Fs.mkdtemp("desk-"))
  local disk: Volume.Open? = nil
  if its.disk == true then
    local volume = assert(Volume.open(root .. "/machine.db"))
    assert(volume:mount(root .. "/home"))
    disk = volume
  end
  for _, name in ipairs({ "home", "came", "tmp", "docs", "factotum" }) do
    assert(Fs.mkdirs(root .. "/" .. name))
  end
  for _, name in ipairs(FILES) do
    assert(Fs.copy_tree(name, root .. "/came/" .. name))
    if name == "home.md" or name == "practice" then
      assert(Fs.copy_tree(name, root .. "/home/" .. name))
    end
  end
  -- As `cosmic machine` has it, also for the next machine of this desk.
  assert(Env.set("XDG_STATE_HOME", root .. "/state"))
  local _programs <close> = assert(Directory.serve("/prog", Programs.open()))
  for name, text in pairs(its.files or {}) do
    local path = root .. "/home/" .. name
    if text == false then
      assert(Fs.remove(path))
    else
      assert(Fs.mkdirs(Fs.dirname(path)))
      assert(Fs.write(path, text))
    end
  end
  local _ <close> = Defer.new(function() local _, _ = Directory.unmount("/use") end)
  local _ <close> = Defer.new(function() local _, _ = Directory.unmount("/use/original") end)
  local _ <close> = Defer.new(function() local _, _ = Directory.unmount(Own.FACTOTUM) end)
  assert(Directory.bind(root .. "/came", "/use"))
  -- The list of the keys, without their service.
  assert(Fs.write(root .. "/factotum/ctl", Desk.listed(its.keys or {})))
  assert(Directory.bind(root .. "/factotum", Own.FACTOTUM))
  -- The lines of the script `namespace`.
  assert(Directory.bind("/use", "/use/original"))
  for _, folder in ipairs({ "apps", "lib", "services", "views" }) do
    assert(Fs.mkdirs(root .. "/home/" .. folder))
    assert(Directory.bind(root .. "/home/" .. folder, "/use/" .. folder, { order = "before", creates = true }))
  end
  if its.docs ~= true then assert(Fs.write(root .. "/docs/names.tsv", "")) end
  -- As `cosmic machine` serves them.
  local dump = if disk ~= nil then assert(Dump.open(root .. "/home", { without = { "/.cache" } })) else nil end
  local days = assert(Service.socket("dump"))
  assert(Fs.mkdirs(Fs.dirname(days)))
  local past = if dump ~= nil then assert(Directory.listen(Net.unix(days), dump.at)) else nil end
  local there = if dump ~= nil then assert(Directory.mount("/n/dump", Net.unix(days))) else nil end
  local desk = start(root .. "/home", its)
  does(desk)
  desk:finish()
  if there ~= nil then there:close() end
  if past ~= nil then past:close() end
  if dump ~= nil then dump.close() end
  if disk ~= nil then assert(disk:close()) end
end

--- Runs `does` with a desk that has just started.
function Desk.run(does: function(desk: Desk), options?: Desk.Options)
  Poll.run(function() Desk.within(does, options) end)
end

return Desk
