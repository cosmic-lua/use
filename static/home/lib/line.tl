--- What the words after the bar of a tag are for now: a line to run, the words of a search, words for the text of the window, or the choice in a list.
--- While they are not a line to run, the line that was there is kept, and returns afterwards.

local String = require("cosmic.string")

local enum How
  --- The words after `Look` are searched for.
  "look"
  --- The person types them for the text: they are a comment on it, or words for its program.
  "words"
  --- The words after `Go` or `Do` choose from a list. This also stays while the person deletes the word, and the list is not there.
  "list"
end

--- What a change of the line means for the search: a new one begins, the words of this one changed, or it ends.
local enum Change
  "begin"
  "search"
  "end"
end

--- Whether the line is one of these words, or the start of one, with or without other words. The person often types it over another line.
local function begins(line: string, words: {string}): boolean
  if line == "" then return false end
  for _, word in ipairs(words) do
    if String.starts_with(word, line) or String.starts_with(line, word .. " ") then return true end
  end
  return false
end

local LIST <const>: {string} = { "Go", "Do" }
local ALL <const>: {string} = { "Go", "Do", "Look" }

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
    if self.how == nil and not begins(line, ALL) then self.kept = line end
  end

  --- The person has changed the line to `now`, which can end with a space. In a tag that does not search (`no_look`), `Look` is a word like others.
  function typed(self, now: string, no_look: boolean): Change?
    local line = String.trim(now)
    if self.how == "words" then return nil end
    if self.how == "look" then
      self.away = false
      if words_of(line) ~= nil then return if self.from >= 0 then "search" else nil end end
      self.how = nil
      self:put(line)
      return "end"
    end
    if self.how == "list" then
      if line == "" or begins(line, LIST) then return nil end
      self.how = nil
    end
    self:put(line)
    if no_look or now:match("^%s*Look%s") == nil then return nil end
    self.how, self.from, self.away = "look", -1, false
    return "begin"
  end

  --- Begins the choice in a list.
  function list(self) self.how = "list" end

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
  return { kept = if begins(line, ALL) then "" else line end, from = 0, away = false, comment = false, how = nil, answers = nil }
end

Module.words = words_of

return Module
