--- The files of one window in /mnt/acme (lib/acme.tl).

local type AcmeColumns = require("lib.acme_columns")
local Cons = require("lib.cons")
local type Directory = require("cosmic.directory")
local Edit = require("lib.edit")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Parts = require("lib.acme_parts")
local String = require("cosmic.string")
local Updates = require("lib.updates")

--- Where `edit` begins, whatever the address is that the programs share.
local START <const>: Edit.Range = { from = 1, past = 1 }

--- Returns the number of characters in the first `bytes` bytes.
local function characters(text: string, bytes: integer): integer
  return utf8.len(text:sub(1, bytes)) or bytes
end

--- Returns a range of bytes as an address, such as `#12,#15`.
local function address_of(text: string, at: Edit.Range): string
  local from, past = characters(text, at.from - 1), characters(text, at.past - 1)
  return "#" .. tostring(from) .. (if past ~= from then ",#" .. tostring(past) else "" end) .. "\n"
end

--- Returns a function that gives each write to `puts` without the start of a character that the next write completes, and one that gives it what is left.
local function whole(puts: function(data: string): (true) | (nil, Failure)): function(data: string): (true) | (nil, Failure), function(): (true) | (nil, Failure)
  local rest = ""
  return function(data: string): (true) | (nil, Failure)
    data, rest = rest .. data, ""
    local at = data:find("[\xC0-\xFF][\x80-\xBF]*$")
    if at ~= nil then
      local first = data:byte(at) or 0
      local size = if first >= 0xF0 then 4 elseif first >= 0xE0 then 3 else 2 end
      if #data - at + 1 < size then data, rest = data:sub(1, at - 1), data:sub(at) end
    end
    if data == "" then return true end
    return puts(data)
  end, function(): (true) | (nil, Failure)
    if rest == "" then return true end
    return puts(rest)
  end
end

--- The `addr` of a window, and the text in which it is that range.
local record Place
  mut at: Edit.Range
  mut of: string
end

local class AcmeWindow
  page: Parts.Page
  columns: AcmeColumns
  --- The address of each window that a program has used.
  places: mut {string: Place}

  --- Returns the address of a window, which moves with the text.
  function place(self, window: Parts.Window): Edit.Range
    local its = self.places[window.id] or { at = { from = 1, past = 1 }, of = window.body }
    self.places[window.id] = its
    if its.of ~= window.body then
      local change = Updates.difference(its.of, window.body)
      local function moved(at: integer): integer
        if at < change.at then return at end
        return if at >= change.at + #change.was then at + #change.now - #change.was else change.at end
      end
      its.at, its.of = { from = moved(its.at.from), past = moved(its.at.past) }, window.body
    end
    return its.at
  end

  --- Reads an address in the text of a window. It starts at `at`, or at the address that the programs share.
  function address(self, window: Parts.Window, words: string, at?: Edit.Range): (Edit.Range) | (nil, Failure)
    local line = String.trim(words)
    if line == "" then
      return nil, Failure.new("write an address, such as 5,7 or #120 or /word/ or $")
    end
    local found, why = Edit.run(window.body, line, at or self:place(window))
    if found == nil then return nil, why end
    if found.selects == nil then
      return nil, Failure.new(line .. ": this is a command and not an address")
    end
    return found.selects!
  end

  --- `ctl` of a window: the acts of lib/acts.tl, and those on `addr`.
  function control(self, id: string, line: string): (true) | (nil, Failure)
    local word = line:match("^%s*(%S+)")
    local window = self.page.window(id)
    if word == nil then return true end
    if window == nil then return nil, Parts.no_window(id) end
    if word == "dot=addr" then
      return self.page.control(id, "edit " .. String.trim(address_of(window.body, self:place(window))))
    elseif word == "addr=dot" then
      local dot, why = self.page.dot(id)
      if dot == nil then return nil, why end
      local now = self.page.window(id)
      if now ~= nil then self.places[id] = { at = dot, of = now.body } end
      return true
    end
    local ok, why = Parts.rest(self.page, id, word, String.trim(line))
    if ok == nil then
      -- What the system says has no name in it.
      return nil, if why.errno ~= 0 and (word == "get" or word == "put") then Failure.new(window.name .. ": " .. why.message) else why end
    end
    return true
  end

  --- Returns `file` of the window `id` as one program has it open. All its writes to a program that reads the window are one message, and so are those
  --- to `data` and `errors`.
  function opened(self, id: string, name: string, file: Directory.File, how: Directory.How): (Directory.Open) | (nil, Failure)
    if file.open ~= nil then return file.open!(how) end
    local text: string? = nil
    local reads = if file.read == nil or not how.reads then nil else function(at: integer, count: integer): (string) | (nil, Failure)
      if text == nil then
        local now, why = file.read!()
        if now == nil then return nil, why end
        text = now
      end
      return text!:sub(at + 1, at + count)
    end end
    local puts = file.append or file.write
    if puts == nil or not how.writes then return { read = reads } end
    local message: mut {string} = {}
    -- `>` replaces the text in one step, but a program that reads the window gets it as a message.
    local replaces = name == "body" and how.empties and not self.page.hears(id)
    -- What was added before the program reads the window.
    local early: mut {string} = {}
    local write, ends = whole(function(data: string): (true) | (nil, Failure)
      if name == "body" and not replaces and #message == 0 and not self.page.hears(id) then
        early[#early + 1] = data
        return puts(data)
      end
      if name == "data" or name == "errors" or replaces or (name == "body" and (#message > 0 or self.page.hears(id))) then
        message[#message + 1] = data
        return true
      end
      return puts(data)
    end)
    return { read = reads, write = write, close = function(keeps: boolean): (true) | (nil, Failure)
      local ended, why = ends()
      if ended == nil then return nil, why end
      -- A message whose writer was cut off can be a part.
      if not keeps then return true end
      local all = table.concat(message)
      if replaces and not self.page.hears(id) then
        local window = self.page.window(id)
        if window == nil then return nil, Parts.no_window(id) end
        return self.page.replace(id, 1, #window.body + 1, all)
      end
      -- The program can have begun to read the window between two writes.
      if #early > 0 and self.page.early(id, table.concat(early) .. all) then return true end
      if all == "" then return true end
      if self.page.window(id) == nil then return nil, Parts.no_window(id) end
      if name == "body" and not self.page.hears(id) then
        return nil, Failure.new("the program of the window " .. id .. " does not read any more, so it did not get this")
      end
      return puts(all)
    end }
  end

  --- Runs each line of `data`, a command such as `,s/old/new/g`, on the text of a window, in one step. It does not use the address that the programs share.
  function commands(self, window: Parts.Window, data: string): (true) | (nil, Failure)
    local text = window.body
    local all: mut {Updates.Change} = {}
    for line in String.lines(data) do
      if String.trim(line) == "" then continue end
      local found, why = Edit.run(text, line, START)
      if found == nil then
        return nil, Failure.new(why.message .. ". Or write an address, a line break, and the text that goes there")
      elseif found.selects ~= nil then
        return nil, Failure.new(line .. ": this address needs the new text on the lines after it. To delete what is there, write " .. line .. "d")
      elseif found.line ~= nil then
        return nil, Failure.new(line .. ": this file runs no commands of the shell")
      end
      for i = #found.changes, 1, -1 do
        local one = found.changes[i]!
        local its = Updates.difference(text:sub(one.from, one.past - 1), one.text)
        its.at = its.at + one.from - 1
        all[#all + 1] = its
      end
      text = Edit.apply(text, found.changes)
    end
    if text == window.body then return true end
    return self.page.replace(window.id, 1, #window.body + 1, text, function(place: integer): integer
      local now = place
      for _, one in ipairs(all) do
        -- What replaces the last bytes before the place is before it too.
        now = if #one.was > 0 and one.at + #one.was - 1 == now then now + #one.now - #one.was else Cons.after(now, one.at, #one.was, #one.now) end
      end
      return now
    end)
  end

  --- Returns the file `name` of a window.
  function file(self, id: string, name: string): Directory.File?
    local its = self:made(id, name)
    if its == nil or its.open ~= nil or name ~= "body" then return its end
    -- A long text comes in several writes.
    return { open = function(how: Directory.How): (Directory.Open) | (nil, Failure)
      if self.page.window(id) == nil then return nil, Parts.no_window(id) end
      return self:opened(id, name, its, how)
    end }
  end

  --- Returns the file `name` of a window without the turn of several writes to `body` ([`AcmeWindow.opened`]), or nil if there is none.
  function made(self, id: string, name: string): Directory.File?
    local page = self.page
    --- Reads or writes with the window as it is at that moment.
    local function reads(what: function(window: Parts.Window): (string) | (nil, Failure)): function(): (string) | (nil, Failure)
      return function(): (string) | (nil, Failure)
        local window = page.window(id)
        if window == nil then return nil, Parts.no_window(id) end
        return what(window)
      end
    end
    local function writes(what: function(window: Parts.Window, data: string): (true) | (nil, Failure)): function(data: string): (true) | (nil, Failure)
      return function(data: string): (true) | (nil, Failure)
        local window = page.window(id)
        if window == nil then return nil, Parts.no_window(id) end
        return what(window, data)
      end
    end
    if name == "body" then
      return {
        read = reads(function(window: Parts.Window): string return window.body end),
        append = writes(function(_: Parts.Window, data: string): (true) | (nil, Failure)
          return page.append(id, data)
        end),
      }
    elseif name == "tag" then
      return {
        read = reads(function(window: Parts.Window): string return window.tag .. "\n" end),
        append = writes(function(window: Parts.Window, data: string): (true) | (nil, Failure)
          local words = data:gsub("%s*\n%s*", " ")
          -- The first word that a window without a name gets is its name.
          if window.name == "" and words:find("^%s*|") == nil then
            return page.tag(id, String.trim(words) .. " " .. String.trim(window.tag))
          end
          return page.tag(id, window.tag .. words)
        end),
      }
    elseif name == "ctl" then
      return {
        read = reads(function(window: Parts.Window): string return self.columns:line(window) end),
        append = writes(function(_: Parts.Window, data: string): (true) | (nil, Failure)
          return Parts.lines(data, function(line: string): (true) | (nil, Failure)
            return self:control(id, line)
          end)
        end),
      }
    elseif name == "addr" then
      return {
        read = reads(function(window: Parts.Window): string
          return address_of(window.body, self:place(window))
        end),
        append = writes(function(window: Parts.Window, data: string): (true) | (nil, Failure)
          local at, why = self:address(window, data)
          if at == nil then return nil, why end
          self.places[id]!.at = at
          return true
        end),
      }
    elseif name == "data" or name == "xdata" then
      return {
        read = reads(function(window: Parts.Window): string
          local at = self:place(window)
          if name == "xdata" then return window.body:sub(at.from, at.past - 1) end
          self.places[id]!.at = { from = #window.body + 1, past = #window.body + 1 }
          return window.body:sub(at.from)
        end),
        append = writes(function(window: Parts.Window, data: string): (true) | (nil, Failure)
          local at = self:place(window)
          local ok, why = page.replace(id, at.from, at.past, data)
          if ok == nil then return nil, why end
          local now, past = page.window(id), at.from + #data
          if now ~= nil then
            self.places[id] = { at = { from = past, past = past }, of = now.body }
          end
          return true
        end),
      }
    elseif name == "rdsel" then
      return { read = reads(function(_: Parts.Window): (string) | (nil, Failure)
        local dot, why = page.dot(id)
        if dot == nil then return nil, why end
        -- `window` is from before the page answered, and its text can be an older one.
        local now = page.window(id)
        if now == nil then return nil, Parts.no_window(id) end
        return now.body:sub(dot.from, dot.past - 1)
      end) }
    elseif name == "edit" then
      return {
        write = writes(function(window: Parts.Window, data: string): (true) | (nil, Failure)
          local words, text = data:match("^([^\n]*)\n(.+)$")
          if words ~= nil and text ~= nil then
            local at, _ = self:address(window, words, START)
            if at ~= nil then return page.replace(id, at.from, at.past, text) end
          end
          return self:commands(window, data)
        end),
      }
    elseif name == "errors" then
      return {
        append = writes(function(_: Parts.Window, data: string): (true) | (nil, Failure)
          page.errors(id, (data:gsub("\n$", "")))
          return true
        end),
      }
    elseif name == "status" then
      return {
        read = reads(function(window: Parts.Window): string
          return String.trim(window.state .. " " .. window.says) .. "\n"
        end),
        append = writes(function(_: Parts.Window, data: string): (true) | (nil, Failure)
          return page.status(id, String.trim(data))
        end),
      }
    elseif name == "marks" then
      return { write = writes(function(_: Parts.Window, data: string): (true) | (nil, Failure)
        return page.set(id .. "/marks", data)
      end) }
    elseif name == "values" then
      return { read = reads(function(_: Parts.Window): (string) | (nil, Failure)
        return page.values(id)
      end) }
    elseif name == "window" then
      return { read = reads(function(_: Parts.Window): (string) | (nil, Failure)
        return page.picture(id)
      end) }
    elseif name == "outpoint" then
      return {
        read = reads(function(window: Parts.Window): string
          local at = (window.point or #window.body) + 1
          return address_of(window.body, { from = at, past = at })
        end),
        append = writes(function(window: Parts.Window, data: string): (true) | (nil, Failure)
          local at, why = self:address(window, data)
          if at == nil then return nil, why end
          return page.point(id, at.from - 1)
        end),
      }
    elseif name == "consctl" then
      return {
        read = reads(function(window: Parts.Window): string
          return (if window.holds then "holdon\n" else "holdoff\n" end) .. (if window.field then "fieldon\n" else "fieldoff\n" end)
        end),
        append = writes(function(_: Parts.Window, data: string): (true) | (nil, Failure)
          return Parts.lines(data, function(line: string): (true) | (nil, Failure)
            local word = String.trim(line)
            if word == "" then return true end
            if word == "fieldon" or word == "fieldoff" then
              return page.field(id, word == "fieldon")
            end
            if word ~= "holdon" and word ~= "holdoff" then
              return nil, Failure.new(word .. ": write holdon, holdoff, fieldon or fieldoff")
            end
            return page.hold(id, word == "holdon")
          end)
        end),
      }
    elseif name == "cons" then
      return { open = function(how: Directory.How): (Directory.Open) | (nil, Failure)
        if page.window(id) == nil then return nil, Parts.no_window(id) end
        local leaves: function()? = nil
        if how.reads then
          local ends_read, why = page.reads(id)
          if ends_read == nil then return nil, why end
          leaves = ends_read
        end
        local write, ends = whole(function(data: string): (true) | (nil, Failure)
          return page.print(id, data)
        end)
        --- Whether the reader has had a whole text, and now gets an end.
        local over = false
        return {
          read = if not how.reads then nil else function(_: integer, count: integer): (string) | (nil, Failure)
            if over then
              over = false
              return ""
            end
            local text, last = page.take(id, count)
            if text == nil then return nil, last end
            over = last
            return text
          end end,
          write = if not how.writes then nil else write end,
          close = function(_: boolean): (true) | (nil, Failure)
            local ended, why = ends()
            if leaves ~= nil then leaves() end
            if ended == nil then return nil, why end
            return true
          end,
        }
      end }
    elseif name == "event" then
      return { open = function(how: Directory.How): (Directory.Open) | (nil, Failure)
        if page.window(id) == nil then return nil, Parts.no_window(id) end
        local events: Parts.Events? = if how.reads then page.follow(id) else nil end
        return {
          read = if events == nil then nil else function(_: integer, _: integer): (string) | (nil, Failure)
            local event, why = events!.queue:receive()
            if event == nil then return nil, why end
            return if event == false then "" else event .. "\n" end
          end end,
          write = if not how.writes then nil else function(data: string): (true) | (nil, Failure)
            return Parts.lines(data, function(line: string): (true) | (nil, Failure)
              if String.trim(line) == "" then return true end
              local event, why = Json.decode_object(line)
              if event == nil then return nil, why end
              return page.returns(id, event)
            end)
          end end,
          close = function(_: boolean): true
            if events ~= nil then events.close() end
            return true
          end,
        }
      end }
    end
    return nil
  end
end

function AcmeWindow.new(page: Parts.Page, columns: AcmeColumns): AcmeWindow
  return { page = page, columns = columns, places = {} }
end

return AcmeWindow
