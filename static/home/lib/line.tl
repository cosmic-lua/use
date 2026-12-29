--- What the words after the bar of a window's tag are for now: a line to run, the words of a search, or words for the text of the window. While they are
--- not a line to run, the line that was there is kept, and returns afterwards.

local String = require("cosmic.string")

local enum How
  --- The words after `Look` are searched for.
  "look"
  --- The person types them for the text: they are a comment on it, or words for its program.
  "words"
end

--- What a change of the line means for the search: a new one begins, the words of this one changed, or it ends.
local enum Change
  "begin"
  "search"
  "end"
end

--- Whether the line is the start of the word `Look`, or a search.
local function looks(line: string): boolean
  return String.starts_with("Look", line) or line:match("^Look%s") ~= nil
end

--- Returns the words that `line` searches for, or nil if it is not a search.
local function words_of(line: string): string?
  if line == "Look" then return "" end
  return line:match("^Look%s+(.*)$")
end

local class Line
  mut how?: How
  --- The line that returns.
  mut kept: string
  --- The position in the text from which the search goes, in UTF-16 units, or -1 until the host has said it.
  mut from: integer
  --- Whether the cursor has left the tag since the last word of the search.
  mut away: boolean
  --- Whether the words are a comment in any case, and the comment that they answer.
  mut comment: boolean
  mut answers?: string

  --- Remembers a line that is there now, unless it stands in the place of another one.
  function put(self, line: string)
    if self.how == nil and not looks(line) then self.kept = line end
  end

  --- The person has changed the line from `was` to `now`, which can end with a space. In a tag that takes `lines` for a program, `Look` is one of its words.
  function typed(self, was: string, now: string, lines: boolean): Change?
    local line = String.trim(now)
    if self.how == "words" then return nil end
    if self.how == "look" then
      self.away = false
      if words_of(line) ~= nil then return if self.from >= 0 then "search" else nil end end
      self.how = nil
      self:put(line)
      return "end"
    end
    if not lines and now:match("^%s*Look%s") ~= nil then
      self.how, self.from, self.away = "look", -1, false
      return "begin"
    end
    -- While the person deletes a line, it can still return. They often write `Look` in its place.
    if #line >= #was then self:put(line) end
    return nil
  end

  --- Begins a search from a position, or begins it again there.
  function look(self, line: string, from: integer)
    self:put(line)
    self.how, self.from, self.away = "look", from, false
  end

  --- Begins to take words for the text.
  function ask(self, line: string, comment: boolean, answers?: string)
    self:put(line)
    if self.how ~= "words" then self.comment, self.answers = false, nil end
    self.how, self.comment, self.answers = "words", self.comment or comment, answers or self.answers
  end

  --- Ends the search or the words, and returns the line that was there before.
  function back(self): string
    self.how = nil
    return self.kept
  end

  --- The cursor leaves the tag. Returns the line that comes back, because the person typed no words.
  function leave(self, line: string): string?
    self.away = true
    return if self.how == "words" and line == "" then self:back() else nil end
  end
end

local record Module
  type Line = Line
  type How = How
  new: function(line: string): Line
  words: function(line: string): string?
end

function Module.new(line: string): Line
  return { kept = if looks(line) then "" else line end, from = 0, away = false, comment = false, how = nil, answers = nil }
end

Module.words = words_of

return Module
