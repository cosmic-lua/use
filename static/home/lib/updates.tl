--- What the page knows of a text that the person and programs change at the same time. The page takes no update of a text that it has just changed, and
--- the program of the windows gets the text of the person without the changes that the page did not show yet. This module puts them together.

--- The maximum number of updates that are kept, and the maximum size in bytes of their texts.
local MOST <const>, BYTES <const> = 64, 8 << 20

--- How a text differs from an earlier one: at the byte `at`, `now` replaced `was`.
local record Change
  at: integer
  was: string
  now: string
end

--- Compares two texts. Returns the first byte that differs, and the differing part of each text.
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

local class Updates
  --- One update: its number, and the text before it. That text is `text`, or the first `size` bytes of the text after it.
  record Update
    n: integer
    size: integer
    text?: string
  end
  --- The text that the page has: the last one that it got or sent.
  mut known: string
  --- The number of the last update.
  mut n: integer
  --- The latest updates, oldest first.
  log: mut {Update}
  --- The last text that the person typed, and the number of the update that the page had then.
  mut last?: string
  mut last_on?: integer

  --- Records that the page gets `text`, which only has more at its end if `more` is true. Returns the number of this update.
  function sent(self, text: string, more: boolean): integer
    local log = self.log
    self.n = self.n + 1
    log[#log + 1] = { n = self.n, size = #self.known, text = if more then nil else self.known end }
    self.known = text
    local bytes, first = 0, #log
    for i = #log, 1, -1 do
      bytes = bytes + #(log[i]!.text or "")
      if #log - i >= MOST or (bytes > BYTES and i < #log) then break end
      first = i
    end
    for _ = 2, first do
      table.remove(log, 1)
    end
    return self.n
  end

  --- Returns the text that the page had after the update number `on`, or nil if it is not known any more.
  function before(self, on: integer): string?
    if self.last_on == on then return self.last end
    if on > self.n then return nil end
    local text = self.known
    for i = #self.log, 1, -1 do
      local one = self.log[i]!
      if one.n <= on then return text end
      text = one.text or text:sub(1, one.size)
      if one.n == on + 1 then return text end
    end
    return if on == self.n then text else nil end
  end

  --- Returns the new text after the person typed `data`, where `body` is the text now, and `on` is the number of the last update that the page had. The
  --- changes since then stay. If a change and that of the person are in the same place, or the page gives no number, only `data` counts.
  function typed(self, data: string, body: string, on?: integer): string
    local base = if on ~= nil then self:before(on) else nil end
    self.known, self.last, self.last_on = data, data, on
    if base == nil or base == body then return data end
    local mine, other = difference(base, data), difference(base, body)
    local at = mine.at
    if other.at + #other.was <= at then
      at = at + #other.now - #other.was
    elseif at + #mine.was > other.at then
      return data
    end
    return body:sub(1, at - 1) .. mine.now .. body:sub(at + #mine.was)
  end
end

local record Module
  type Updates = Updates
  type Change = Change
  new: function(): Updates
  difference: function(was: string, now: string): Change
end

function Module.new(): Updates
  return { known = "", n = 0, log = {}, last = nil, last_on = nil }
end

Module.difference = difference

return Module
