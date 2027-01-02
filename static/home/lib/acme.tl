--- The windows as files, at /mnt/acme. The files have the names and the meaning of those of the editor Acme in Plan 9, acme(4). A few of them are ours.
--- The file `README` there lists them.
---
--- The program of the windows (apps/windows/main.tl) serves these files, and gives this module what it knows and can do in an [`Acme.Page`]. Here is only
--- how a file reads, and what a text that a program writes there means. The files of a window are in lib/acme_window.tl, and the columns in
--- lib/acme_columns.tl.

local AcmeColumns = require("lib.acme_columns")
local AcmeWindow = require("lib.acme_window")
local Channel = require("cosmic.channel")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local type Json = require("cosmic.json")
local Parts = require("lib.acme_parts")
local Readme = require("lib.acme_readme")
local Service = require("cosmic.service")
local String = require("cosmic.string")
local Words = require("lib.words")

local record Acme
  --- The folder of the files.
  AT: string

  --- What the modules of these files share (lib/acme_parts.tl).
  type Window = Parts.Window
  type Column = Parts.Column
  type Events = Parts.Events
  type Shown = Parts.Shown
  type Page = Parts.Page

  --- What [`Acme.serve`] returns.
  record Served
    --- Tells the readers of `log` what happened to a window: `new`, `get`, `put`, `focus` or `del`.
    log: function(id: string, op: string, name: string, more?: {{Json.Value}})
    --- Ends the files. A program that has one open gets an error.
    close: function()
  end
end

Acme.AT = "/mnt/acme"

--- What `new/` has: the files that a program can write before it knows the window.
local NEW <const>: {string} = { "body", "consctl", "ctl", "status", "tag" }
--- What `WINDOW/` has.
local FILES <const>: {string} = { "addr", "body", "cons", "consctl", "ctl", "data", "edit", "errors", "event", "marks", "outpoint", "rdsel", "status", "tag", "values", "window", "xdata" }
--- The other files of a screen, and the texts behind them ([`Page.get`]).
local TEXTS <const>: {string: string} = { info = "page/info", status = "page/status", tag = "page/tag" }
local SCREEN <const> = Parts.SCREEN

local class Files
  page: Acme.Page
  columns: AcmeColumns
  windows: AcmeWindow
  --- The programs that read `log`.
  logs: mut {Channel.Queue<string>}

  --- Tells the readers of `log` what happened to a window: `new`, `get`, `put`, `focus` or `del`.
  function log(self, id: string, op: string, name: string, more?: {{Json.Value}})
    if op == "del" then self.windows.places[id] = nil end
    if #self.logs == 0 then return end
    local fields: mut {{Json.Value}} = { { "id", id }, { "op", op }, { "name", name } }
    for _, one in ipairs(more or {}) do
      fields[#fields + 1] = one
    end
    for _, one in ipairs(self.logs) do
      local _, _ = one:try_send(Parts.row(fields))
    end
  end

  --- `ctl` of a screen: only a write here moves the view.
  function screen(self, line: string): (true) | (nil, Failure)
    local id, act = line:match("^%s*do%s+(%S+)%s+(.+)$")
    -- `do WORD` and `do WORD WORDS` are for the page. A column can have the name of a word, and then comes first.
    if id == nil or act == nil or (Words.has(id) and self.columns:column(id) == nil) then
      return self.page.control(nil, String.trim(line), true)
    end
    -- `do ID LINE` does what the person would do in that window or column. `page` is the whole page.
    if act:find("^%u") ~= nil then act = "do " .. act end
    local column = if id ~= "page" then self.columns:column(id) else nil end
    return self.page.act(if column ~= nil then column.id elseif id ~= "page" then id else nil end, act)
  end

  --- Returns a file for a text of the page ([`Page.get`]). A write to it replaces the text.
  function text(self, path: string, writes: boolean): Directory.File
    local page = self.page
    return {
      read = function(): (string) | (nil, Failure)
        local text, why = page.get(path)
        if text == nil then return nil, why end
        return if text == "" or String.ends_with(text, "\n") then text else text .. "\n" end
      end,
      write = if not writes then nil else function(data: string): (true) | (nil, Failure)
        return page.set(path, (data:gsub("\n$", "")))
      end end,
    }
  end

  --- Returns the file `name` below `new`. The first write of each program that has it open makes a window, and a read then gives the id of that one.
  function new(self, name: string, column?: string): Directory.File?
    if name == "" then return { names = function(): {string} return NEW end } end
    local known = false
    for _, one in ipairs(NEW) do
      known = known or one == name
    end
    if not known then return nil end
    return { open = function(how: Directory.How): Directory.Open
      local its: Directory.Open? = nil
      local says, made = "", ""
      --- What `from`, `binds` and `column` in `new/ctl` said.
      local from, binds: string?, string? = nil, nil
      local into = column
      --- Takes the lines of `new/ctl` that come before the window: `from ID`, `binds LINE`, `column NAME` and `run LINE`. Returns the lines after them.
      local function begins(data: string): (string) | (nil, Failure)
        local rest = data
        while its == nil do
          local line, more = rest:match("^([^\n]*)\n?(.*)$")
          local word, what = (line or ""):match("^%s*(%l+)%s+(.-)%s*$")
          if what == nil or (what == "" and word ~= "binds") or more == nil then break end
          if word == "from" then
            from = what
          elseif word == "binds" then
            binds = what
          elseif word == "column" then
            into = what
          elseif word == "run" then
            local id, why = self.page.start(what, from, into, binds)
            if id == nil then return nil, why end
            local open, unopened = self.windows:opened(id, name, assert(self.windows:made(id, name)), { ...how, reads = false, empties = false })
            if open == nil then return nil, unopened end
            its, says, made = open, id .. "\n", id
          else
            break
          end
          rest = more
        end
        return rest
      end
      return {
        read = if not how.reads then nil else function(_: integer, _: integer): string
          local text = says
          says = ""
          return text
        end end,
        write = if not how.writes then nil else function(data: string): (true) | (nil, Failure)
          if name == "ctl" and its == nil then
            local rest, why = begins(data)
            if rest == nil then return nil, why end
            data = rest
          end
          if data == "" then return true end
          if its ~= nil then return its!.write!(data) end
          local place = if into ~= nil then self.columns:column(into!) else nil end
          if into ~= nil and place == nil then
            return nil, Failure.new("column: there is no column " .. into!)
          end
          local id = self.page.make(if place ~= nil then place.id else nil end)
          local open, why = self.windows:opened(id, name, assert(self.windows:made(id, name)), { ...how, reads = false, empties = false })
          if open == nil then return nil, why end
          local ok, refused = open.write!(data)
          if ok == nil then
            -- No empty window is left of what was refused.
            local _, _ = self.page.control(id, "del")
            return nil, refused
          end
          its, says, made = open, id .. "\n", id
          return true
        end end,
        close = function(keeps: boolean): (true) | (nil, Failure)
          local open = its
          if open == nil or open.close == nil then return true end
          local ok, why = open.close!(keeps)
          if ok ~= nil then return true end
          -- Nobody uses the window yet: it is empty, and its id was not read.
          local window = self.page.window(made)
          if window ~= nil and window.body == "" and window.name == "" and says ~= "" then
            local _, _ = self.page.control(made, "del")
          end
          return nil, why
        end,
      }
    end }
  end

  --- Returns what is at a path below [`Acme.AT`].
  function at(self, path: string): Directory.File?
    local page = self.page
    local function folder(names: {string}): Directory.File
      return { names = function(): {string} return names end }
    end
    if path == "" then
      return { names = function(): {string}
        local names: mut {string} = { "README", "columns", "event", "index", "new", "screens" }
        for _, column in ipairs(page.columns()) do
          for _, id in ipairs(column.windows) do
            names[#names + 1] = id
          end
        end
        for _, id in ipairs(page.hidden()) do
          names[#names + 1] = id
        end
        return names
      end, remove = function(name: string): (true) | (nil, Failure)
        return self.columns:close(name)
      end }
    elseif path == "README" then
      return Service.readme(Readme.TEXT)("", "")
    elseif path == "index" then
      return { read = function(): string return self.columns:index() end }
    elseif path == "event" then
      return { open = function(_: Directory.How): Directory.Open
        local queue: Channel.Queue<string> = Channel.new({ capacity = 1024, overflow = "close" })
        self.logs[#self.logs + 1] = queue
        return {
          read = function(_: integer, _: integer): (string) | (nil, Failure)
            local line, why = queue:receive()
            if line == nil then return nil, why end
            return if line == false then "" else line end
          end,
          close = function(_: boolean): true
            queue:close()
            for i, one in ipairs(self.logs) do
              if one == queue then
                table.remove(self.logs, i)
                break
              end
            end
            return true
          end,
        }
      end }
    elseif path == "columns" then
      return self.columns:all()
    elseif path == "columns/index" then
      return { read = function(): string return self.columns:lines() end }
    elseif path == "columns/layout" then
      return self:text("page/layout", true)
    elseif path == "columns/ctl" then
      return { append = function(data: string): (true) | (nil, Failure)
        return Parts.lines(data, function(line: string): (true) | (nil, Failure)
          local name, place = line:match("^%s*move%s+(%S+)%s+(%d+)%s*$")
          if name == nil or place == nil then
            local word = line:match("^%s*(%S+)")
            if word == nil then return true end
            return Parts.rest(page, nil, word, line)
          end
          local column = self.columns:column(name)
          if column == nil then return nil, Failure.new("move: there is no column " .. name) end
          return page.control(column.id, "move " .. place)
        end)
      end }
    elseif path == "screens" then
      return folder({ SCREEN })
    elseif path == "screens/" .. SCREEN then
      return folder({ "ctl", "info", "status", "tag", "view" })
    elseif path == "screens/" .. SCREEN .. "/view" then
      return { read = function(): string return self.columns:view() end }
    elseif path == "screens/" .. SCREEN .. "/ctl" then
      return { append = function(data: string): (true) | (nil, Failure)
        return Parts.lines(data, function(line: string): (true) | (nil, Failure)
          return self:screen(line)
        end)
      end }
    end
    local text = TEXTS[path:match("^screens/" .. SCREEN .. "/(%l+)$") or ""]
    if text ~= nil then return self:text(text, text ~= "page/info") end
    local name, below = path:match("^columns/([^/]+)/?(.*)$")
    if name ~= nil and below ~= nil then
      local column = self.columns:column(name)
      if column == nil then return nil end
      if below == "" then return self.columns:one(column) end
      local first, rest = below:match("^([^/]+)/?(.*)$")
      if first == nil or rest == nil then return nil end
      if first == "new" then return self:new(rest, column.id) end
      for _, id in ipairs(column.windows) do
        if id == first then return self:at(below) end
      end
      return nil
    end
    local id, file = path:match("^([^/]+)/?(.*)$")
    if id == nil or file == nil then return nil end
    if id == "new" then return self:new(file) end
    if page.window(id) == nil then return nil end
    return if file == "" then folder(FILES) else self.windows:file(id, file) end
  end
end

--- Returns whether a read of the file at `path` waits for what happens next. The program that serves the files cannot show such a file.
function Acme.waits(path: string): boolean
  if not String.starts_with(path, Acme.AT .. "/") then return false end
  local last = path:match("[^/]*$")
  return last == "cons" or last == "event" or last == "window"
end

--- Serves the windows at [`Acme.AT`]. The programs that start after this see them.
function Acme.serve(page: Acme.Page): (Acme.Served) | (nil, Failure)
  local columns = AcmeColumns.new(page)
  local files: Files = { page = page, columns = columns, windows = AcmeWindow.new(page, columns), logs = {} }
  local served, why = Directory.serve(Acme.AT, function(path: string): Directory.File?
    return files:at(path)
  end)
  if served == nil then return nil, why end
  return { log = function(id: string, op: string, name: string, more?: {{Json.Value}})
    files:log(id, op, name, more)
  end, close = function() served:close() end }
end

return Acme
