--- The marks on one window: what the person draws and says there, and what the host shows (lib/drawing.tl). The service of the marks has them (lib/pins.tl).
--- Nothing updates a mark when its text changes: the window looks for its words again, as each reader of /mnt/marks does.

local Acme = require("lib.acme")
local Clock = require("cosmic.clock")
local Drawing = require("lib.drawing")
local Failure = require("cosmic.failure")
local Host = require("lib.host")
local Ids = require("lib.ids")
local Pinned = require("lib.pinned")
local Pins = require("lib.pins")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")
local Updates = require("lib.updates")

--- The number of changes that `Undo` can take back.
local STEPS_MOST <const> = 200
--- The tools, and all commands in the tag while the person draws, in their order.
local TOOLS <const>: {string} = { "Pen", "Arrow", "Box", "Text", "Erase" }
local COMMANDS <const>: {string} = { "Pen", "Arrow", "Box", "Text", "Erase", "Done" }

--- The time and the distance in which a line of the pen belongs to the shape of the one before it, as in a written word.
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

--- The marks that a drawing changed, by id, as they were before. `false` is one that was not there.
local type Step = {string: Pins.Mark | false}

local record Hook
  --- Called with the id of the window after each change of its marks or its tool.
  mut told: function(id: string)
  --- Called with the path of a text whose marks have changed.
  mut changed: function(path: string)
end
Hook.told = function(_: string) end
Hook.changed = function(_: string) end

--- All marks.
local ALL <const> = Pinned.new(function(path: string) Hook.changed(path) end)

--- Returns the path of the text of the window `id`.
local function own_path(id: string): string return Acme.AT .. "/" .. id .. "/body" end

--- Returns whether `words` has `word`.
local function has(words: {string}, word: string): boolean
  for _, one in ipairs(words) do
    if one == word then return true end
  end
  return false
end

--- Returns the words of the lines so far and those of the next line, each once.
local function both(was: {string}?, now: {string}?): {string}?
  local out: mut {string} = {}
  for _, one in ipairs(was or {}) do
    out[#out + 1] = one
  end
  for _, one in ipairs(now or {}) do
    if not has(out, one) then out[#out + 1] = one end
  end
  return if #out > 0 then out else nil end
end

--- Returns whether two rectangles touch, or almost.
local function beside(a: {number}, b: {number}): boolean
  return a[1]! < b[1]! + b[3]! + NEAR and a[1]! + a[3]! > b[1]! - NEAR and a[2]! < b[2]! + b[4]! + NEAR and a[2]! + a[4]! > b[2]! - NEAR
end

--- Returns whether `now` is `was` after the change `its` of the text, if the change only moved it. The host does that itself. Without its words, a mark is
--- at a letter beside them, and that can be another one now.
local function only_moved(was: Drawing.Place, its: Updates.Change, now: Drawing.Place): boolean
  if now.past == now.from then return false end
  local past, more = its.at + #its.was, #its.now - #its.was
  if past <= was.from then
    return now.from == was.from + more and now.past == was.past + more
  end
  return its.at >= was.past and now.from == was.from and now.past == was.past
end

--- Gives the mark `id` the drawing of `want`, and makes the mark if it is not there. Without `want`, removes the drawing, and the mark if nobody has said
--- something about it.
local function put(id: string, want?: Pins.Mark): (true) | (nil, Failure)
  local was = ALL:open(id)
  if want ~= nil and was ~= nil then
    local ok, why = Pins.draw(id, want.on, want.shapes)
    if ok == nil then return nil, why end
  elseif want ~= nil then
    local made, why = Pins.make({ id = id, path = want.path, by = want.by, on = want.on, shapes = want.shapes })
    if made == nil then return nil, why end
  elseif was == nil then
    return true
  elseif #was.said > 0 then
    local ok, why = Pins.draw(id, was.on, {})
    if ok == nil then return nil, why end
  else
    local ok, why = Pins.delete(id)
    if ok == nil then return nil, why end
    ALL:gone(id)
    return true
  end
  return ALL:look(id)
end

local class Sheet
  --- The id of the window, and the name and the path of its text. Without a file, the path is that of the text in /mnt/acme.
  id: string
  mut name: string
  mut path: string
  --- The marks on that path, and those on the text in /mnt/acme, as they were last.
  mut pinned: {Pins.Mark}
  mut own: {Pins.Mark}
  --- What the host shows of them on the text `of`.
  mut marks: {Drawing.Mark}
  mut of: string
  --- The tool, while the person draws, and the mark that gets all shapes until the end of the drawing.
  mut tool?: string
  mut drawn?: string
  --- The number of each shape in its id, for a mark that lost one: the other shapes keep their ids.
  numbers: mut {string: {integer}}
  --- The same for each mark of a step, so that `Undo` brings back the ids too.
  kept: mut {Pins.Mark: {integer}}
  --- The changes that `Undo` and `Redo` return to.
  mut past: mut {Step}
  mut undone: mut {Step}
  mut wrote?: Wrote
  --- When the host last got the places of the marks. It can have a newer text than they fit, so for a moment it gets them after each change.
  mut placed?: integer
  --- The comments that show only their sign, by id. Only this window knows it, because it is only how this window looks.
  folded: mut {string: boolean}
  --- The words that the person has typed for a comment and not sent yet, by its id.
  drafts: mut {string: string}

  --- Returns the drawn marks for the page.
  function for_page(self): {Host.Mark} return Drawing.sent(self.marks, self.of) end

  --- Returns the open comments for the page. `html` renders a text of one, with its writer and its time. If the words of a comment are gone, `old` is the
  --- address of the text that had them, for the first text of the comment.
  function talks(self, html: function(said: Pins.Said, old?: string): string): {Host.Remark}
    return Drawing.talks(self.marks, self.of, html, self.folded, self.drafts)
  end

  --- Returns the numbers of the shapes of `mark`.
  function numbered(self, mark: Pins.Mark): {integer}
    local its = self.numbers[mark.id]
    if its ~= nil and #its == #mark.shapes then return its end
    local out: mut {integer} = {}
    for i = 1, #mark.shapes do
      out[i] = i
    end
    return out
  end

  --- Looks for the words of all marks in the text.
  function fit(self)
    local out: mut {Drawing.Mark} = {}
    for _, all in ipairs({ self.pinned, self.own }) do
      for _, mark in ipairs(all) do
        for _, one in ipairs(Drawing.of(mark, self.of, self:numbered(mark))) do
          out[#out + 1] = one
        end
      end
    end
    self.marks = out
  end

  --- Follows a change of the text. The host moves the marks too, so it has to know only what more has changed.
  function follow(self, body: string)
    if self.of == body then return end
    local was, old = self.of, self.marks
    self.of = body
    if #old == 0 then return end
    self:fit()
    local its = Updates.difference(was, body)
    local touched = false
    for i, now in ipairs(self.marks) do
      local one = old[i]!
      touched = touched or not only_moved(one.on, its, now.on) or (now.to ~= nil and not only_moved(one.to!, its, now.to!))
    end
    if touched or (self.placed ~= nil and Clock.monotonic_ns() - self.placed! < Clock.seconds(1)) then
      self:tell(touched)
    end
  end

  --- Tells the host the places of the marks. `anew` says that it does not know them.
  function tell(self, anew: boolean)
    if anew then self.placed = Clock.monotonic_ns() end
    Hook.told(self.id)
  end

  --- Takes the marks of the text `path`. Tells the host if they are other ones.
  function look(self, name: string, path: string, body: string)
    local drew = self.tool ~= nil and path ~= self.path
    if path ~= self.path then
      self.name, self.path, self.tool, self.drawn = name, path, nil, nil
      self.past, self.undone = {}, {}
    end
    self:follow(body)
    local mine = own_path(self.id)
    local pinned, own = ALL:on(path), ALL:on(if path ~= mine then mine else "" end)
    if pinned ~= self.pinned or own ~= self.own then
      self.pinned, self.own = pinned, own
      self:fit()
      self:tell(true)
    elseif drew then
      self:tell(true)
    end
  end

  --- Changes the drawings of marks to those that `all` has by id, or removes them. `Undo` can return to the earlier ones.
  function set(self, all: {string: Pins.Mark | false}): (true) | (nil, Failure)
    local back, why = self:turn(all)
    if back == nil then return nil, why end
    self.past[#self.past + 1], self.undone = back, {}
    if #self.past > STEPS_MOST then table.remove(self.past, 1) end
    return true
  end

  --- Does the same without a step for `Undo`, and returns what takes it back.
  function turn(self, all: {string: Pins.Mark | false}): (Step) | (nil, Failure)
    local back: mut {string: Pins.Mark | false} = {}
    for id, want in pairs(all) do
      local was = ALL:open(id)
      back[id] = if was ~= nil then was else false end
      if was ~= nil then self.kept[was] = self:numbered(was) end
      local had = self.numbers[id]
      if want ~= false and self.kept[want] ~= nil then self.numbers[id] = self.kept[want]! end
      local ok, why = put(id, if want ~= false then want else nil end)
      if ok == nil then
        if had ~= nil then self.numbers[id] = had else self.numbers[id] = nil end
        return nil, why
      end
    end
    return back
  end

  --- Makes a comment on the bytes of the text from `from` to before `past`.
  function comment(self, from: integer, past: integer, words: string): (true) | (nil, Failure)
    local id, why = Pins.make({ path = self.path, on = Drawing.point(self.of, from, past), text = words })
    if id == nil then return nil, why end
    return ALL:look(id)
  end

  --- Folds the comment `id` or opens it, and with `all` each comment.
  function fold(self, id: string, folded: boolean, all: boolean)
    for _, one in ipairs(self.marks) do
      if one.kind == "comment" and (all or one.id == id) then self.folded[one.id] = folded end
    end
    self:tell(true)
  end

  --- Stores the words `draft` that the person has typed for the comment `id`. A closed comment comes back with the first of them, and goes with the last.
  function keep(self, id: string, draft: string)
    local had, some = self.drafts[id] ~= nil, String.trim(draft) ~= ""
    if some then self.drafts[id] = draft else self.drafts[id] = nil end
    if had == some or ALL:open(id) ~= nil then return end
    self:tell(true)
  end

  --- Adds the words of the person to the comment `id`, if there are any, and closes the comment or opens it.
  function remark(self, id: string, words: string, closed?: boolean): (true) | (nil, Failure)
    if ALL.all[id] == nil then return nil, Failure.new("there is no comment " .. id) end
    if words ~= "" then
      local ok, why = Pins.say(id, words)
      if ok == nil then return nil, why end
    end
    if closed ~= nil then
      local ok, why = Pins.set(id, if closed then "closed" else "open" end)
      if ok == nil then return nil, why end
    end
    return ALL:look(id)
  end

  --- Adds what the person drew.
  function draw(self, its: Host.Stroke, body: string): (true) | (nil, Failure)
    self:follow(body)
    local now, last = Clock.monotonic_ns(), self.wrote
    local all = its
    local joins: Drawing.Mark? = nil
    if its.kind == "pen" and its.id == nil and last ~= nil and last.of == body and now - last.at < SOON and beside(Drawing.around(its.path or ""), last.box) then
      for _, one in ipairs(self.marks) do
        if one.kind == "pen" and one.id == last.id and one.path == last.path then
          joins = one
          all = { kind = "pen", id = one.id, path = last.path .. (its.path or ""), near = its.near }
        end
      end
    end
    local mark, why = Drawing.taken(self.marks, all, body)
    if mark == nil then return nil, why end
    local whole, near = mark, its.near
    if joins ~= nil and near ~= nil then
      whole = { id = mark.id, kind = mark.kind, on = Drawing.joined(joins.on, mark.on, near, body), path = mark.path, encloses = both(joins.encloses, mark.encloses), crosses = both(joins.crosses, mark.crosses) }
    end
    local shape = Drawing.shape(whole, body)
    local part = Drawing.part_of(mark.id)
    local id, n = part.id, part.n
    if mark.id == "" then
      -- One that was closed or deleted meanwhile does not come back.
      local open = self.drawn
      id = if open ~= nil and (ALL.all[open] == nil or ALL:open(open) ~= nil) then open else Ids.new() end
      if self.tool ~= nil then self.drawn = id end
    end
    local was = ALL:open(id)
    local shapes: mut {Pins.Shape} = if was ~= nil then { table.unpack(was.shapes) } else {} end
    local numbers: mut {integer} = if was ~= nil then { table.unpack(self:numbered(was)) } else {} end
    local at: integer? = nil
    for i, one in ipairs(numbers) do
      if mark.id ~= "" and one == n then at = i end
    end
    if at ~= nil and shapes[at] ~= nil then
      shapes[at] = shape
    else
      n = (numbers[#numbers] or 0) + 1
      shapes[#shapes + 1], numbers[#numbers + 1] = shape, n
    end
    local want: Pins.Mark = { id = id, path = self.path, state = "open", at = "", on = if was ~= nil and #was.said > 0 then was.on else shapes[1]!.on end, shapes = shapes, said = {} }
    self.kept[want] = numbers
    local ok, unset = self:set({ [id] = want })
    if ok == nil then return nil, unset end
    if its.kind == "pen" and its.id == nil and mark.path ~= nil then
      -- The service can take a moment for the first line.
      self.wrote = { at = Clock.monotonic_ns(), id = Drawing.named(id, n), path = mark.path!, box = Drawing.around(mark.path!), of = body }
    end
    return true
  end

  --- Removes the shapes `ids`, which have a space between them.
  function erase(self, ids: string): (true) | (nil, Failure)
    local gaps: mut {string: {integer}} = {}
    local all: mut {string: Pins.Mark | false} = {}
    for name in ids:gmatch("%S+") do
      local id = Drawing.part_of(name).id
      local mark = ALL:open(id)
      if mark == nil then continue end
      local left: mut {Pins.Shape} = {}
      local numbers = self:numbered(mark)
      local rest: mut {integer} = {}
      for i, one in ipairs(mark.shapes) do
        local n = numbers[i]!
        if (" " .. ids .. " "):find(" " .. Drawing.named(id, n) .. " ", 1, true) == nil then
          left[#left + 1], rest[#rest + 1] = one, n
        end
      end
      if #left == #mark.shapes then continue end
      gaps[id] = rest
      all[id] = if #left > 0 then { id = id, path = mark.path, state = "open", at = mark.at, by = mark.by, on = if #mark.said > 0 then mark.on else left[1]!.on end, shapes = left, said = mark.said } else false end
    end
    if next(all) == nil then return true end
    for id, rest in pairs(gaps) do
      local want = all[id]
      if want ~= nil and want ~= false then self.kept[want] = rest end
    end
    return self:set(all)
  end

  --- Returns whether a press on `word` is about the marks now, and not about the text.
  function takes(self, word: string): boolean
    return self.tool ~= nil and (word == "Undo" or word == "Redo" or word == "Draw" or has(COMMANDS, word))
  end

  --- Does a line of `ctl`:
  --- - `draw` starts the drawing with the pen, or ends it. `draw box` starts it with that tool, and `draw done` ends it.
  --- - `stroke STROKE` adds a shape, or changes one. STROKE is JSON ([`Host.Stroke`]).
  --- - `erase ID...` removes shapes.
  function control(self, word: string, rest: string, body: string): (true) | (nil, Failure)
    if word == "stroke" then
      local its, why = Drawing.stroke(rest)
      if its == nil then return nil, why end
      return self:draw(its, body)
    end
    if word == "erase" then
      if rest == "" then return nil, Failure.new("erase: write the id of a mark") end
      return self:erase(rest)
    end
    if rest == "done" or rest == "draw" or (rest == "" and self.tool ~= nil) then
      self.tool, self.drawn = nil, nil
    elseif rest == "" then
      self.tool = "pen"
    elseif has(TOOLS, rest:sub(1, 1):upper() .. rest:sub(2)) then
      self.tool = rest
    else
      return nil, Failure.new("draw: write pen, arrow, box, text, erase or done")
    end
    self:tell(true)
    return true
  end

  --- Does a press on a word that `takes` accepts. `selected` is the id of the mark that the person selected.
  function press(self, word: string, body: string, selected?: string): (true) | (nil, Failure)
    -- Without a selected mark, it is a tool: a drag removes the marks that it crosses.
    if word == "Erase" and selected ~= nil then return self:control("erase", selected, body) end
    if word ~= "Undo" and word ~= "Redo" then return self:control("draw", word:lower(), body) end
    local from, to = self.past, self.undone
    if word == "Redo" then from, to = to, from end
    local step = from[#from]
    if step == nil then return true end
    -- A step that fails does not hide those before it, as after another program closed the mark.
    table.remove(from)
    local back, why = self:turn(step)
    if back ~= nil then to[#to + 1] = back end
    self:tell(true)
    if back == nil then return nil, why end
    return true
  end
end

local record Module
  type Sheet = Sheet
  COMMANDS: {string}
  --- All marks, as the service had them last.
  ALL: Pinned.Store
  --- Sets what is called with the id of a window after each change of its marks or its tool, and with the path of a text whose marks have changed.
  on: function(told: function(id: string), changed: function(path: string))
  new: function(id: string): Sheet
  --- Returns the path of the text of the window `id` for a mark.
  own: function(id: string): string
  --- Closes the marks on the text of the window `id`, which has closed.
  ended: function(id: string)
end

Module.COMMANDS = COMMANDS
Module.ALL = ALL

function Module.on(told: function(id: string), changed: function(path: string))
  Hook.told, Hook.changed = told, changed
end

function Module.own(id: string): string return own_path(id) end

function Module.ended(id: string)
  local open: mut {string} = {}
  for _, one in ipairs(ALL:on(own_path(id))) do
    if one.state == "open" then open[#open + 1] = one.id end
  end
  if #open == 0 then return end
  Poll.spawn(function()
    for _, one in ipairs(open) do
      local _, _ = Pins.set(one, "closed")
    end
  end)
end

function Module.new(id: string): Sheet
  return { id = id, name = "", path = "", pinned = ALL:on(""), own = ALL:on(""), marks = {}, of = "", numbers = {}, kept = setmetatable({}, { __mode = "k" }), past = {}, undone = {}, folded = {}, drafts = {}, tool = nil, drawn = nil, wrote = nil, placed = nil }
end

return Module
