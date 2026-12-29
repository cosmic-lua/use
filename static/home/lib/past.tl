--- The lines that were run from the bar of a tag. Up and Down go through them, as in a shell.

local record Past
  --- The lines of one tag.
  record Lines
    --- The lines, the oldest first. In a window of output, the first one is the line that made it.
    lines: mut {string}
    --- The number of steps back from the line that the person types.
    mut back: integer
    --- What the person typed before the first step back.
    mut typed: string
  end

  new: function(lines?: {string}): Past.Lines
  add: function(past: Past.Lines, line: string)
  step: function(past: Past.Lines, now: string, back: boolean): string?
  shows: function(past: Past.Lines, now: string): boolean
end

--- The maximum number of lines that a tag remembers.
local MOST <const> = 100

--- Returns a history that holds `lines`.
function Past.new(lines?: {string}): Past.Lines
  local all: mut {string} = {}
  for _, line in ipairs(lines or {}) do
    all[#all + 1] = line
  end
  return { lines = all, back = 0, typed = "" }
end

--- Adds a line that runs now, unless it is the last one again. The next step back starts from there.
function Past.add(past: Past.Lines, line: string)
  past.back, past.typed = 0, ""
  if line == "" or past.lines[#past.lines] == line then return end
  past.lines[#past.lines + 1] = line
  if #past.lines > MOST then table.remove(past.lines, 1) end
end

--- Returns the line one step further `back`, or one step forward, for a bar that shows `now`. Returns nil if there is none.
function Past.step(past: Past.Lines, now: string, back: boolean): string?
  -- A line that the person changed is new text of theirs, and stays at the end of the way forward.
  -- In an empty bar, the way back starts anew.
  if now == "" then past.back = 0 end
  if past.back == 0 or (now ~= "" and past.lines[#past.lines - past.back + 1] ~= now) then
    past.typed = now
  end
  local to = past.back + (if back then 1 else -1 end)
  -- The line in the bar can be the last one already.
  if back and to == 1 and now ~= "" and past.lines[#past.lines] == now and #past.lines > 1 then
    to = 2
  end
  if to < 0 or to > #past.lines then return nil end
  past.back = to
  return if to == 0 then past.typed else past.lines[#past.lines - to + 1] end
end

--- Returns whether the last step brought back `now`.
function Past.shows(past: Past.Lines, now: string): boolean
  return past.back > 0 and past.lines[#past.lines - past.back + 1] == now
end

return Past
