--- Puts together what the person types in a text, and what programs change there at the same time. The page takes no update of a text while a change of
--- its own is on the way, so the person can type in a text without the latest changes. Each update of the page has a number, and the page names the
--- last one that it has. Here are the changes since then.

local Json = require("cosmic.json")
local Lines = require("lib.lines")

--- The maximum number of changes that are kept, and the maximum size in bytes of their texts.
local MOST <const>, BYTES <const> = 4096, 8 << 20

--- How a text differs from an earlier one: at the byte `at`, `now` replaced `was`.
local record Change
  mut at: integer
  was: string
  now: string
end

--- Returns the change from `was` to `now`. If it can be at several places, this is the last one.
local function difference(was: string, now: string): Change
  local most = math.min(#was, #now)
  local same, high = 0, most
  while same < high do
    local middle = (same + high + 1) // 2
    if was:sub(same + 1, middle) == now:sub(same + 1, middle) then
      same = middle
    else
      high = middle - 1
    end
  end
  -- Do not split a character of several bytes.
  local function inside(text: string, at: integer): boolean
    local byte = text:byte(at)
    return byte ~= nil and byte >= 0x80 and byte < 0xC0
  end
  while same > 0 and (inside(was, same + 1) or inside(now, same + 1)) do same = same - 1 end
  local tail, top = 0, most - same
  while tail < top do
    local middle = (tail + top + 1) // 2
    if was:sub(#was - middle + 1, #was - tail) == now:sub(#now - middle + 1, #now - tail) then
      tail = middle
    else
      top = middle - 1
    end
  end
  while tail > 0 and (inside(was, #was - tail + 1) or inside(now, #now - tail + 1)) do
    tail = tail - 1
  end
  return { at = same + 1, was = was:sub(same + 1, #was - tail), now = now:sub(same + 1, #now - tail) }
end

--- Moves `one` so that it fits the text after `other`, or `other` so that it fits the text after `one`: that which comes later in the text. Both were
--- made in the same text. Of two texts at the same place, that of `one` comes first. Returns false if they change the same place.
local function moved(one: Change, other: Change): boolean
  if one.at + #one.was <= other.at then
    other.at = other.at + #one.now - #one.was
  elseif other.at + #other.was <= one.at then
    one.at = one.at + #other.now - #other.was
  else
    return false
  end
  return true
end

--- Returns `text` after `change`.
local function after(text: string, change: Change): string
  return text:sub(1, change.at - 1) .. change.now .. text:sub(change.at + #change.was)
end

--- A change, and the number of the update that tells the page of it.
local record Update
  n: integer
  change: Change
end

--- Returns the changes in `log` that the page did not have when it had the update `on`, oldest first. Output that follows other output is one change.
local function since(log: {Update}, on: integer): {Change}
  local runs: mut {mut {at: integer, was: string, parts: mut {string}, size: integer}} = {}
  for _, one in ipairs(log) do
    if one.n <= on then continue end
    local its, last = one.change, runs[#runs]
    if last ~= nil and its.was == "" and its.at == last.at + last.size then
      last.parts[#last.parts + 1] = its.now
      last.size = last.size + #its.now
    else
      runs[#runs + 1] = { at = its.at, was = its.was, parts = { its.now }, size = #its.now }
    end
  end
  local changes: mut {Change} = {}
  for i, one in ipairs(runs) do
    changes[i] = { at = one.at, was = one.was, now = table.concat(one.parts) }
  end
  return changes
end

--- Returns the text before `changes` were made. After them it is `body`.
local function before(body: string, changes: {Change}): string
  local base = body
  for i = #changes, 1, -1 do
    local one = changes[i]!
    base = after(base, { at = one.at, was = one.now, now = one.was })
  end
  return base
end

local class Updates
  --- The text after all changes.
  mut text: string
  --- The number of the last update, and of the last one whose changes are not kept any more.
  mut n: integer
  mut gone: integer
  --- The changes that the page may not have, oldest first.
  mut log: mut {Update}
  --- The size of their texts.
  mut bytes: integer

  --- Records that the text is now `text`. `change` says what changed, if that is known exactly.
  function took(self, text: string, change?: Change)
    if text == self.text then return end
    local its = change or difference(self.text, text)
    self.text = text
    self.log[#self.log + 1] = { n = self.n + 1, change = its }
    self.bytes = self.bytes + #its.was + #its.now
    while #self.log > MOST or (self.bytes > BYTES and #self.log > 1) do
      local first = table.remove(self.log, 1)!
      self.gone = first.n
      self.bytes = self.bytes - #first.change.was - #first.change.now
    end
  end

  --- Records that the page gets the text `text`. Returns the number of this update.
  function sent(self, text: string): integer
    self:took(text)
    self.n = self.n + 1
    return self.n
  end

  --- Returns where `unit`, a position in UTF-16 units of the text on the page, is in `body`, the text now. `on` is the number of the last update that
  --- the page had. The position moves with the words behind it, or, if it is the end of a selection (`last`), stays at those before it.
  function place(self, body: string, on: integer, unit: integer, last: boolean): integer
    self:took(body)
    if on < self.gone or on > self.n then return unit end
    local changes = since(self.log, on)
    if #changes == 0 then return unit end
    local at = Lines.byte(before(body, changes), unit)
    for _, one in ipairs(changes) do
      local from = one.at - 1
      if from > at or (last and from == at) then continue end
      at = if from + #one.was <= at then at + #one.now - #one.was else from + #one.now end
    end
    return Lines.units(body, at)
  end

  --- Returns whether there are changes that the page did not have when the person typed last.
  function waits(self): boolean return #self.log > 0 end

  --- Returns the new text after the person typed `data`, where `body` is the text now, and `on` is the number of the last update that the page had. The
  --- changes since then stay. If one of them and that of the person are at the same place, or the page gives no number, only `data` counts.
  function typed(self, data: string, body: string, on?: integer): string
    self:took(body)
    local log, last = self.log, self.n + 1
    self.log, self.bytes, self.text = {}, 0, data
    if on == nil or on < self.gone or on > self.n then return data end
    local changes = since(log, on)
    local its = difference(before(body, changes), data)
    local mine: Change = { at = its.at, was = its.was, now = its.now }
    for _, one in ipairs(changes) do
      if not moved(one, mine) then return data end
    end
    for _, one in ipairs(changes) do
      self.log[#self.log + 1] = { n = last, change = one }
      self.bytes = self.bytes + #one.was + #one.now
    end
    self.text = after(body, mine)
    return self.text
  end
end

--- One change of a body for `Undo`. `typed` is the time of the person's last keystroke in it, or 0. If the text of another file replaced the body, `from`
--- and `to` are the names of both files.
local record Step
  mut at: integer
  was: string
  now: string
  typed: integer
  mut from?: string
  mut to?: string
end

--- Moves the changes `steps` that were made, or that were undone if `undone` is true, so that they fit the text after `change`. The last one fits the
--- text now. Returns false if one of them changed the same place.
local function shifted(steps: mut {Step}, change: Change, undone: boolean): boolean
  local other: Change = { at = change.at, was = change.was, now = change.now }
  for i = #steps, 1, -1 do
    local step = steps[i]!
    local old, new = if undone then step.was else step.now end, if undone then step.now else step.was end
    -- Takes the step back in the text, and `other` with it.
    local back: Change = { at = step.at, was = old, now = new }
    if not moved(other, back) then return false end
    step.at = back.at
  end
  return true
end

--- Converts the changes for `Undo` to their stored form, and back.
local function stored(steps?: {Step}): Json.Value
  local out: mut {Json.Value} = {}
  for _, one in ipairs(steps or {}) do
    out[#out + 1] = { at = one.at, was = one.was, now = one.now, from = one.from or Json.null, to = one.to or Json.null }
  end
  return Json.array(out)
end
local function restored(value: Json.Value?): mut {Step}
  local out: mut {Step} = {}
  if value == nil then return out end
  for _, row in ipairs(Json.array_of(value) or {}) do
    local one = Json.object_of(row) or {}
    out[#out + 1] = { at = Json.integer_of(one["at"]) or 1, was = Json.string_of(one["was"]) or "", now = Json.string_of(one["now"]) or "", typed = 0, from = Json.string_of(one["from"]), to = Json.string_of(one["to"]) }
  end
  return out
end

local record Module
  type Updates = Updates
  type Change = Change
  type Step = Step
  new: function(): Updates
  difference: function(was: string, now: string): Change
  stored: function(steps?: {Step}): Json.Value
  restored: function(value: Json.Value?): mut {Step}
  shifted: function(steps: mut {Step}, change: Change, undone: boolean): boolean
end

function Module.new(): Updates
  return { text = "", n = 0, gone = 0, log = {}, bytes = 0 }
end

Module.difference, Module.shifted, Module.stored, Module.restored = difference, shifted, stored, restored

return Module
