--- The marks and the comments on one window, and the file that has them (lib/drawing.tl). The file is the truth: if a program or an agent changes it, the window shows that.

local Clock = require("cosmic.clock")
local Drawing = require("lib.drawing")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Host = require("lib.host")
local String = require("cosmic.string")
local Updates = require("lib.updates")

--- The number of changes that `Undo` can take back.
local STEPS_MOST <const> = 200
--- The tools, and all commands in the tag while the person draws, in their order.
local TOOLS <const>: {string} = { "Pen", "Arrow", "Box", "Text" }
local COMMANDS <const>: {string} = { "Pen", "Arrow", "Box", "Text", "Erase", "Done" }

--- The time and the distance in which a line of the pen belongs to the mark of the one before it, as in a written word.
local SOON <const> = Clock.seconds(1.5)
local NEAR <const> = 30

--- The last line of the pen.
local record Wrote
  at: integer
  id: string
  path: string
  box: {number}
  --- The text at that time.
  of: string
end

local record Hook
  --- Called with the id of the window after each change of its marks or its tool.
  mut told: function(id: string, done: boolean)
end
Hook.told = function(_: string, _: boolean) end

--- Returns whether `words` has `word`.
local function has(words: {string}, word: string): boolean
  for _, one in ipairs(words) do
    if one == word then return true end
  end
  return false
end

--- Returns what tells whether the file at `path` has changed, or "" if it is not there.
local function stamp_of(path: string): string
  local there = Fs.stat(path)
  return if there == nil then "" else tostring(there.mtime_ns) .. ":" .. tostring(there.size) end
end

--- Returns whether two rectangles touch, or almost.
local function beside(a: {number}, b: {number}): boolean
  return a[1]! < b[1]! + b[3]! + NEAR and a[1]! + a[3]! > b[1]! - NEAR and a[2]! < b[2]! + b[4]! + NEAR and a[2]! + a[4]! > b[2]! - NEAR
end

local class Sheet
  --- The id of the window, its name, and the file of the marks, or "" for a window without a name.
  id: string
  mut name: string
  mut path: string
  --- What told last whether the file has changed.
  mut stamp: string
  mut marks: {Drawing.Mark}
  --- The text that the places of the marks fit.
  mut of: string
  --- Whether the file was read before the window had a text, in which the marks look for their words.
  mut early: boolean
  --- Whether the file must be read again although it has not changed, because the window now has its text.
  mut late: boolean
  --- The tool, while the person draws.
  mut tool?: string
  --- The marks before each change, and those that were undone.
  mut past: mut {{Drawing.Mark}}
  mut undone: mut {{Drawing.Mark}}
  mut wrote?: Wrote
  --- When the host last got the places of the marks. It can have a newer text than they fit, so for a moment it gets them after each change.
  mut placed?: integer
  --- When a change of the text moved the marks, until the file has their new places.
  mut moved?: integer
  --- Why the file cannot be read, and whether the person knows it.
  mut unread?: Failure
  mut warned: boolean
  --- The comments that show only their sign, by id. This is not in the file, because it is only how this window looks.
  mut folded: mut {string: boolean}
  --- The words that the person has typed for a comment and not sent yet, by its id.
  mut drafts: mut {string: string}
  --- Those of the other files that this window has shown, by path. The person can delete the name in the tag for a moment.
  others: mut {string: mut {string: string}}
  --- The comments as the host got them last. One that is no longer in the file, such as after `rm`, stays while it has such words.
  mut sent: {Drawing.Mark}

  --- Returns the marks for the page.
  function for_page(self): {Host.Mark} return Drawing.sent(self.marks, self.of) end

  --- Returns the open comments for the page. `html` renders a text of one, with its writer and its time.
  function talks(self, html: function(said: Drawing.Said): string): {Host.Remark}
    local all: mut {Drawing.Mark} = {}
    local there: mut {string: boolean} = {}
    for i, one in ipairs(self.marks) do
      all[i] = one
      there[one.id] = true
    end
    for _, one in ipairs(self.sent) do
      if one.kind == "comment" and there[one.id] == nil then
        all[#all + 1] = { id = one.id, kind = one.kind, on = one.on, says = one.says, closed = true }
      end
    end
    self.sent = all
    return Drawing.talks(all, self.of, html, self.folded, self.drafts)
  end

  --- Moves the marks with their words after a change of the text. The host moves them too, so it has to know only what more has changed.
  function follow(self, body: string)
    if self.of == body then return end
    local touched = false
    if self.early then
      self.early, self.late, self.stamp = false, true, ""
    else
      local its = Updates.difference(self.of, body)
      local known: mut {Drawing.Place: Drawing.Place} = {}
      if #self.marks > 0 then
        local now = Drawing.moved(self.marks, its, body, known)
        self.marks, self.moved, touched = now.marks, Clock.monotonic_ns(), now.touched
      end
      if #self.sent > 0 then self.sent = Drawing.moved(self.sent, its, body, known).marks end
      -- `Undo` and `Redo` have the marks at the present places of their words.
      local function follows(steps: {{Drawing.Mark}}): mut {{Drawing.Mark}}
        local out: mut {{Drawing.Mark}} = {}
        for i, marks in ipairs(steps) do
          local now = Drawing.moved(marks, its, body, known).marks
          out[i] = now
        end
        return out
      end
      self.past, self.undone = follows(self.past), follows(self.undone)
    end
    self.of = body
    if touched then
      self:tell()
    elseif #self.marks > 0 and self.placed ~= nil and Clock.monotonic_ns() - self.placed! < Clock.seconds(1) then
      Hook.told(self.id, false)
    end
  end

  --- Tells the host the places of the marks.
  function tell(self)
    self.placed = Clock.monotonic_ns()
    Hook.told(self.id, false)
  end

  --- Reads the marks if the file has changed, or if the window now has another name. `whole` is the path of the text, or "".
  function look(self, name: string, whole: string, body: string)
    local path = if whole == "" then "" else whole .. ".marks.svg" end
    if path ~= self.path then
      local had = #self.marks > 0 or self.tool ~= nil
      self.others[self.path] = self.drafts
      self.name, self.path, self.stamp, self.marks, self.of, self.tool = name, path, "", {}, body, nil
      self.past, self.undone, self.moved, self.unread, self.warned = {}, {}, nil, nil, false
      self.early, self.folded, self.drafts, self.sent = false, {}, self.others[path] or {}, {}
      if had then Hook.told(self.id, false) end
    end
    self:follow(body)
    self.late = false
    local stamp = if path == "" then "" else stamp_of(path) end
    if stamp == self.stamp then return end
    local again = self.stamp == ""
    self.unread, self.warned = nil, false
    local marks: {Drawing.Mark} = {}
    if stamp ~= "" then
      local text, why = Fs.read(path)
      if text ~= nil then
        local its, fault = Drawing.read(text, body)
        if its ~= nil then
          marks = its
        else
          self.unread = Failure.new(path .. ": " .. tostring(fault))
        end
      else
        self.unread = why
      end
    end
    self.stamp = stamp
    -- After an error, the last marks stay on the page.
    if self.unread ~= nil then return end
    if #self.marks > 0 and not again then self:step(self.marks) end
    self.marks, self.moved, self.early = marks, nil, body == "" and #marks > 0
    Hook.told(self.id, false)
  end

  --- Stores the marks once the text rests after a change. Returns an error that the person does not know.
  function tend(self): Failure?
    if self.unread ~= nil then
      if self.warned then return nil end
      self.warned = true
      return self.unread
    end
    if self.moved == nil or Clock.monotonic_ns() - self.moved! < Clock.seconds(1) then
      return nil
    end
    local ok, why = self:save()
    self:tell()
    return if ok == nil then why else nil end
  end

  --- Removes the file.
  function forget(self)
    if self.stamp ~= "" then local _, _ = Fs.remove(self.path) end
    self.stamp = ""
  end

  --- Writes the file. Without marks there is none.
  function save(self): (true) | (nil, Failure)
    self.moved = nil
    if #self.marks == 0 then
      self:forget()
      return true
    end
    local text, why = self:text()
    if text == nil then return nil, why end
    local made, unmade = Fs.mkdirs(Fs.dirname(self.path))
    if made == nil then return nil, unmade end
    local ok, unwritten = Fs.write(self.path, text)
    if ok == nil then return nil, unwritten end
    self.stamp, self.early = stamp_of(self.path), false
    return true
  end

  --- Returns the marks as SVG.
  function text(self): (string) | (nil, Failure)
    if self.unread ~= nil then return nil, self.unread! end
    return Drawing.write(self.marks, self.of, if self.name ~= "" then self.name else self.id end)
  end

  --- Adds the marks `was` to those that `Undo` returns to.
  function step(self, was: {Drawing.Mark})
    self.past[#self.past + 1], self.undone = was, {}
    if #self.past > STEPS_MOST then table.remove(self.past, 1) end
  end

  --- Replaces the marks. With `step`, `Undo` can return to the earlier ones.
  function set(self, marks: {Drawing.Mark}, step: boolean): (true) | (nil, Failure)
    if self.path == "" then
      return nil, Failure.new("The tag contains no name for the file of the marks and comments. Type one at its start")
    end
    if self.unread ~= nil then return nil, self.unread! end
    local was = self.marks
    self.marks = marks
    local ok, why = self:save()
    if ok == nil then
      self.marks = was
      return nil, why
    end
    if step then self:step(was) end
    Hook.told(self.id, false)
    return true
  end

  --- Returns `marks` with the present comments in place of its own. Only their own commands change comments: `Undo` in a drawing and a program
  --- that writes a drawing do not know the last answers.
  function beside(self, marks: {Drawing.Mark}): {Drawing.Mark}
    local out: mut {Drawing.Mark} = {}
    for _, from in ipairs({ marks, self.marks }) do
      for _, one in ipairs(from) do
        if (one.kind == "comment") == (from == self.marks) then out[#out + 1] = one end
      end
    end
    return out
  end

  --- Adds a comment on the bytes of the text from `from` to before `past`. Returns its id.
  function comment(self, body: string, from: integer, past: integer, said: Drawing.Said): (string) | (nil, Failure)
    -- A comment that is gone but has unsent words keeps its id.
    local all: mut {Drawing.Mark} = { table.unpack(self.marks) }
    for _, one in ipairs(self.sent) do
      if self.drafts[one.id] ~= nil then all[#all + 1] = one end
    end
    local mark = Drawing.comment(all, body, from, past, said)
    local ok, why = self:set(Drawing.put(self.marks, mark), false)
    if ok == nil then return nil, why end
    return mark.id
  end

  --- Folds the comment `id` or opens it, and with `all` each comment.
  function fold(self, id: string, folded: boolean, all: boolean)
    for _, one in ipairs(self.marks) do
      if one.kind == "comment" and (all or one.id == id) then self.folded[one.id] = folded end
    end
    self:tell()
  end

  --- Stores the words `draft` that the person has typed for the comment `id`. A closed comment comes back with the first of them, and goes with the last.
  function keep(self, id: string, draft: string)
    local had, some = self.drafts[id] ~= nil, String.trim(draft) ~= ""
    if some then self.drafts[id] = draft else self.drafts[id] = nil end
    if had == some then return end
    for _, one in ipairs(self.marks) do
      if one.id == id and one.closed ~= true then return end
    end
    self:tell()
  end

  --- Adds `said` to the comment `id`, if there is one, and closes the comment, opens it, or leaves it as it is.
  function remark(self, id: string, said?: Drawing.Said, closed?: boolean): (true) | (nil, Failure)
    for _, one in ipairs(self.marks) do
      if one.id ~= id or one.kind ~= "comment" then continue end
      local says: mut {Drawing.Said} = { table.unpack(one.says or {}) }
      if said ~= nil then says[#says + 1] = said end
      local shut = if closed == nil then one.closed else closed end
      return self:set(Drawing.put(self.marks, { id = id, kind = one.kind, on = one.on, says = says, closed = if shut == true then true else nil end }), false)
    end
    return nil, Failure.new("there is no comment " .. id .. " on " .. (if self.name ~= "" then self.name else "this window" end))
  end

  --- Replaces the marks by those of the SVG `data`. An empty text removes all of them. The comments stay as they are.
  function write(self, data: string, body: string): (true) | (nil, Failure)
    local none: {Drawing.Mark} = {}
    local marks = none
    if String.trim(data) ~= "" then
      local its, why = Drawing.read(data, body)
      if its == nil then return nil, why end
      marks = its
    end
    -- This also mends a file that cannot be read.
    local unread = self.unread
    self.unread = nil
    local ok, why = self:set(self:beside(marks), true)
    if ok == nil then
      self.unread = unread
      return nil, why
    end
    return true
  end

  --- Adds what the person drew.
  function draw(self, its: Host.Stroke, body: string): (true) | (nil, Failure)
    local now, last = Clock.monotonic_ns(), self.wrote
    local all = its
    local joins: Drawing.Mark? = nil
    if its.kind == "pen" and its.id == nil and last ~= nil and last.of == body and now - last.at < SOON and beside(Drawing.around(its.path or ""), last.box) then
      for _, one in ipairs(self.marks) do
        if one.id == last.id and one.path == last.path then
          joins = one
          all = { kind = "pen", id = one.id, path = last.path .. (its.path or ""), near = its.near }
        end
      end
    end
    local mark, why = Drawing.taken(self.marks, all, body)
    if mark == nil then return nil, why end
    local whole = mark
    local near = its.near
    if joins ~= nil and near ~= nil then
      whole = { id = mark.id, kind = mark.kind, on = Drawing.joined(joins.on, mark.on, near, body), path = mark.path }
    end
    local ok, unset = self:set(Drawing.put(self.marks, whole), true)
    if ok == nil then return nil, unset end
    if its.kind == "pen" and its.id == nil and mark.path ~= nil then
      self.wrote = { at = now, id = mark.id, path = mark.path!, box = Drawing.around(mark.path!), of = body }
    end
    return true
  end

  --- Returns whether a press on `word` is about the marks now, and not about the text.
  function takes(self, word: string): boolean
    return self.tool ~= nil and (word == "Undo" or word == "Redo" or word == "Draw" or has(COMMANDS, word))
  end

  --- Does a line of `ctl`:
  --- - `draw` starts the drawing with the pen, or ends it. `draw box` starts it with that tool, and `draw done` ends it.
  --- - `stroke STROKE` adds a mark, or changes one. STROKE is JSON ([`Host.Stroke`]).
  --- - `erase ID...` removes marks.
  function control(self, word: string, rest: string, body: string): (true) | (nil, Failure)
    if word == "stroke" then
      local its, why = Drawing.stroke(rest)
      if its == nil then return nil, why end
      return self:draw(its, body)
    end
    if word == "erase" then
      if rest == "" then return nil, Failure.new("erase: write the id of a mark") end
      return self:set(self:beside(Drawing.without(self.marks, rest)), true)
    end
    if rest == "done" or rest == "draw" or (rest == "" and self.tool ~= nil) then
      self.tool = nil
    elseif self.path == "" then
      return nil, Failure.new("Draw: the tag contains no name for the file of the marks. Type one at its start")
    elseif rest == "" then
      self.tool = "pen"
    elseif has(TOOLS, rest:sub(1, 1):upper() .. rest:sub(2)) then
      self.tool = rest
    else
      return nil, Failure.new("draw: write pen, arrow, box, text or done")
    end
    Hook.told(self.id, self.tool == nil)
    return true
  end

  --- Does a press on a word that `takes` accepts. `selected` is the id of the mark that the person selected.
  function press(self, word: string, body: string, selected?: string): (true) | (nil, Failure)
    if word == "Erase" then
      if selected == nil then return nil, Failure.new("Erase: click a mark first") end
      return self:control("erase", selected, body)
    end
    if word ~= "Undo" and word ~= "Redo" then return self:control("draw", word:lower(), body) end
    if self.unread ~= nil then return nil, self.unread! end
    local from, to = self.past, self.undone
    if word == "Redo" then from, to = to, from end
    local marks = table.remove(from)
    if marks == nil then return true end
    to[#to + 1] = self.marks
    self.marks = self:beside(marks)
    Hook.told(self.id, false)
    return self:save()
  end
end

local record Module
  type Sheet = Sheet
  COMMANDS: {string}
  --- Sets what is called with the id of a window after each change of its marks or its tool. `done` is true if the person ended the drawing.
  on: function(told: function(id: string, done: boolean))
  new: function(id: string): Sheet
end

Module.COMMANDS = COMMANDS

function Module.on(told: function(id: string, done: boolean)) Hook.told = told end

function Module.new(id: string): Sheet
  return { id = id, name = "", path = "", stamp = "", marks = {}, of = "", early = false, late = false, past = {}, undone = {}, warned = false, folded = {}, drafts = {}, others = {}, sent = {}, tool = nil, moved = nil, unread = nil, wrote = nil, placed = nil }
end

return Module
