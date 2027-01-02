--- The values of the forms in a window, and the changes of a person to a drawn block.

local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Model = require("apps.windows.model")
local Start = require("apps.windows.start")
local Texts = require("apps.windows.texts")
local String = require("cosmic.string")

local type Drawn = Model.Drawn
local type Part = Model.Part

local record Forms end

--- Returns the values of the forms in a window by name, or nil if a view has not read the text yet.
function Forms.values_in(window: Part): {string: Json.Value}?
  local out: mut {string: Json.Value} = {}
  if not window.rendered then return out end
  if window.awaits == true then return nil end
  for _, one in ipairs(window.blocks or {}) do
    for name, value in pairs(one.values) do
      out[name] = value
    end
  end
  return out
end

--- Returns the position in `body` of the text of the drawn block number `at`.
local function place_of(body: string, at: integer): integer?
  local count, from = 0, 1
  local fence, start, its = "", 1, false
  while from <= #body do
    local last = body:find("\n", from, true) or (#body + 1)
    local line = body:sub(from, last - 1)
    if fence == "" then
      local marks, name = line:match("^%s*(```+)%s*([%w_+.-]*)")
      if marks == nil then marks, name = line:match("^%s*(~~~+)%s*([%w_+.-]*)") end
      if marks ~= nil then
        fence, start = marks, last + 1
        its = Model.views[name or ""] == true
        if its then count = count + 1 end
      end
    elseif String.starts_with(String.trim(line), fence) and String.trim(line):gsub(fence:sub(1, 1), "") == "" then
      if its and count == at then return start end
      fence = ""
    end
    from = last + 1
  end
  if fence ~= "" and its and count == at then return start end
  return nil
end

--- `change WHAT` updates the text of a block after the person changed a part of it. WHAT is JSON: the number of the `block`, the first byte `from` in
--- its text, the old text `was`, the new text `now`, and the `name` of the part. The name identifies the part if the text has changed in the
--- meantime.
function Forms.change(window: Part, rest: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local at, from = Json.integer_of(what["block"]) or 0, Json.integer_of(what["from"]) or 1
  local was, now = Json.string_of(what["was"]) or "", (Json.string_of(what["now"]) or ""):gsub("[\r\n]+", " ")
  local start = if not Model.prints(window) and Model.views[Model.kind_of(Model.name_of(window))] == true then 1 else place_of(window.body, at) end
  if start == nil then return nil, Failure.new("the text of that part has changed. Try again") end
  -- The text can have changed since the page got this block, so the name of the part and its last known place count first.
  local its = (window.blocks or {})[at]
  local none: {{string: Json.Value}} = {}
  -- If the text has changed in another way, nothing tells where an empty part is now.
  local known = its ~= nil and window.body:sub(start, start + #its.text - 1) == its.text
  local page_from, page_was, best = from, was, -1.0
  for _, field in ipairs(if its ~= nil then its.fields else none end) do
    local first, old = Json.integer_of(field["from"]) or 1, Json.string_of(field["was"]) or ""
    if field["name"] == what["name"] and (known or old ~= "") and window.body:sub(start + first - 1, start + first + #old - 2) == old then
      -- Several parts can have one name. The best one has the same text, and then the nearest place in the text that was drawn.
      local fits = (if old == page_was then 1 else 0 end) + 1 / (1 + math.abs((Json.integer_of(field["drawn"]) or first) - page_from))
      if fits > best then from, was, best = first, old, fits end
    end
  end
  if best < 0 and (was == "" or window.body:sub(start + from - 1, start + from + #was - 2) ~= was) then
    Texts.caught_up(window, true)
    return true
  end
  local body = window.body:sub(1, start + from - 2) .. now .. window.body:sub(start + from + #was - 1)
  -- The page can have the block as it was before this change. The person's next change in it must still find its place.
  local blocks = window.blocks
  local block = if blocks ~= nil then blocks[at] else nil end
  if blocks ~= nil and block ~= nil then
    local fields: mut {{string: Json.Value}} = {}
    for i, field in ipairs(block.fields) do
      local first = Json.integer_of(field["from"]) or 1
      fields[i] = { name = Json.string_of(field["name"]) or "", drawn = Json.integer_of(field["drawn"]) or first, from = if first > from then first + #now - #was else first end, was = if first == from then now else Json.string_of(field["was"]) or "" end }
    end
    local all: mut {Drawn} = {}
    for i, one in ipairs(blocks) do
      all[i] = if i == at then { html = one.html, values = one.values, fields = fields, text = if known then one.text:sub(1, from - 1) .. now .. one.text:sub(from + #was) else one.text end } else one end
    end
    window.blocks = all
  end
  if body == window.body then
    Texts.caught_up(window, true)
    return true
  end
  Texts.remember(window, body, true)
  window.body = body
  Texts.tabbed(window)
  Model.changed({ kind = "body", id = window.id, text = body })
  -- The page takes a new form only after it has heard that this change came, and a press waits for the new values.
  window.awaits = true
  Texts.caught_up(window, true)
  if not Model.prints(window) then window.changed = true end
  Model.offer(window)
  Start.happened(window, { kind = "body", typed = true })
  return true
end

return Forms
