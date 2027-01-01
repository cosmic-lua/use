--- Draws a diff, such as the output of `git diff` or the file `changes.diff` of a pull request: a heading for each file, and its lines with a color for
--- what was added and removed. The other text in it, such as the message of a commit, stays where it is. A text without the names of files is only lines,
--- as in a block of Markdown.

local Parts = require("lib.parts")
local String = require("cosmic.string")

--- One file of the diff, or the text between two files, which has no `name`.
local record File
  mut name?: string
  --- Whether `name` is from a line of git that says it exactly.
  mut sure: boolean
  --- The place of the name in the text, and what else the heading says, such as `new`.
  mut at?: integer
  notes: mut {string}
  mut added: integer
  mut removed: integer
  --- The lines from the first `@@` on, from the byte `from` up to `past`. Before that, or without one, they are those after the name.
  mut from: integer
  mut past: integer
  mut hunks: boolean
  spans: mut {Parts.Span}
end

--- The characters after a `\` in a name that git puts in quotes.
local ESCAPES <const>: {string: string} = { a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v" }

--- Returns a name as git writes it, without its quotes. The bytes of other alphabets are numbers in them, as in `"\303\251.txt"`.
local function unquoted(name: string): string
  local inner = name:match('^"(.*)"$')
  if inner == nil then return name end
  return (inner:gsub("\\(.)(%d?%d?)", function(one: string, more: string): string
    local byte = if one:find("%d") ~= nil then math.tointeger(tonumber(one .. more, 8)) else nil end
    return if byte ~= nil then string.char(byte & 255) else (ESCAPES[one] or one) .. more end
  end))
end

--- Returns the name in a line such as `+++ b/lib/a.tl`, as it is there. A tab ends a name, and a time can follow.
local function named(line: string): string
  return unquoted(line:match("^....([^\t\r]*)") or "")
end

--- Returns `name` without the folder that git adds, such as `b/`, if the name of the other side has one too. They differ: `c/a.c` and `c/a.c` are names.
local function bare(name: string, other: string): string
  local adds = name:match("^[abciow12]/")
  local pairs_up = other == "/dev/null" or other:match("^[abciow12]/") ~= nil
  return if adds ~= nil and pairs_up and other:sub(1, 2) ~= adds then name:sub(3) else name end
end

--- Returns the name in the words after `diff --git`, if both sides have the same one. Else a later line has the names.
local function same_name(words: string): string?
  local half = #words // 2
  local old, new = unquoted(words:sub(1, half)), unquoted(words:sub(half + 2))
  if #words % 2 == 0 or words:sub(half + 1, half + 1) ~= " " then return nil end
  if old == new then return new end
  return if bare(old, new) == bare(new, old) then bare(new, old) else nil end
end

--- Returns the color of a line, if it has one. In a merge of `sides` texts, a line begins with a sign for each.
local function color_of(line: string, sides: integer): string?
  local signs = line:sub(1, sides)
  return if signs:find("-", 1, true) ~= nil then "removed"
    elseif signs:find("+", 1, true) ~= nil then "added"
    elseif signs:find("^[@\\]") ~= nil then "comment"
    else nil end
end

--- Adds the color `kind` to the line of `long` bytes at the byte `at` of the text of `file`. Lines of one color that follow each other have one span.
local function paint(file: File, at: integer, long: integer, kind: string)
  local last = file.spans[#file.spans]
  if last ~= nil and last.kind == kind and last.offset + last.length == at then
    table.remove(file.spans)
    table.insert(file.spans, { offset = last.offset, length = last.length + long, kind = kind })
  elseif long > 0 then
    file.spans[#file.spans + 1] = { offset = at, length = long, kind = kind }
  end
end

local function file_at(name: string?, from: integer): File
  return { name = name, sure = false, at = nil, notes = {}, added = 0, removed = 0, from = from, past = from, hunks = false, spans = {} }
end

--- Returns how many lines each old text and the new text have in the hunk after `line`, such as `@@ -1,3 +1,4 @@`, or nil if it starts none. A merge has
--- an `@` more for each other old text.
local function counts(line: string): (mut {integer}, integer) | (nil)
  local marks, ranges = line:match("^(@@+) (.-) @@")
  if marks == nil or ranges == nil then return nil end
  local olds: mut {integer} = {}
  local new: integer? = nil
  for sign, many in ranges:gmatch("([-+])%d+(,?%d*)") do
    local count = math.tointeger(tonumber(many:sub(2))) or 1
    if sign == "+" then new = count else olds[#olds + 1] = count end
  end
  if new == nil or #olds ~= #marks - 1 then return nil end
  return olds, new
end

--- Returns the files of `text`, and the text between them.
local function files_of(text: string): {File}
  local out: mut {File} = {}
  local its = file_at(nil, 1)
  out[1] = its
  local past = 1
  -- How many lines of the old texts and the new one the hunk still has: in it, `--- a` is a removed line.
  local olds: mut {integer} = {}
  local new, left = 0, false
  --- Whether the file began with a line of git, and its `---` belongs to it.
  local opened, binary = false, false
  --- Whether the hunk does not say how many lines it has, as a model writes one: `@@` alone. It ends where a line has no sign.
  local loose = false
  local other = ""
  --- The last file with a hunk, if only text came after it.
  local before: File? = nil
  local function begin(name: string?, from: integer)
    before = if name == nil and its.hunks then its else nil end
    its = file_at(name, from)
    out[#out + 1] = its
    other, opened, binary = "", false, false
  end
  for line in String.lines(text) do
    local from = past
    past = past + #line + 1
    local first = line:sub(1, 1)
    local heads = String.starts_with(line, "--- ") and text:find("^%+%+%+ [^\n]*\n@@", past) ~= nil
    if its.hunks and not (loose and heads) and (first == "\\" or (left and (line == "" or first:find("[-+ \r]") ~= nil))) then
      if first ~= "\\" then
        -- A removed line is in the old texts that have a `-` for it. Any other line is in the new text, and in the old ones without a `+`.
        local signs = line:sub(1, #olds)
        local gone = signs:find("-", 1, true) ~= nil
        if gone then
          its.removed = its.removed + 1
        else
          new = new - 1
          if signs:find("+", 1, true) ~= nil then its.added = its.added + 1 end
        end
        left = new > 0
        local after: mut {integer} = {}
        for i, count in ipairs(olds) do
          local sign = signs:sub(i, i)
          local rest = if (gone and sign == "-") or (not gone and sign ~= "+") then count - 1 else count end
          after[i] = rest
          left = left or rest > 0
        end
        olds = after
      end
      its.past = past
      local kind = color_of(line, #olds)
      if kind ~= nil then paint(its, from - its.from + 1, #line + 1, kind) end
      continue
    end
    left, loose = false, false
    local words = line:gsub("\r$", "")
    local git, merge = words:match("^diff %-%-git (.*)$"), words:match("^diff %-%-cc (.*)$") or words:match("^diff %-%-combined (.*)$")
    if git ~= nil or merge ~= nil then
      local name = if git ~= nil then same_name(git) else unquoted(merge!) end
      begin(name or git or "", past)
      its.sure, its.at, opened = name ~= nil, nil, true
      continue
    end
    if heads and not opened then
      begin("", from)
      opened = true
    end
    local many, count = counts(line)
    if many ~= nil and before ~= nil then
      -- The hunk before had more lines than it said, or an empty line after it. This one is of the same file.
      table.remove(out)
      its, before = before!, nil
    end
    if many == nil and (opened or its.hunks) and words:find("^@@%f[^@]") ~= nil then
      loose, many, count = true, { math.maxinteger }, math.maxinteger
    end
    if many ~= nil and its.name ~= nil then
      olds, new, left = many, count!, true
      -- The lines of git before this one are in the heading.
      if not its.hunks then its.hunks, its.from = true, from end
      its.past, opened = past, false
      paint(its, from - its.from + 1, #line + 1, "comment")
      continue
    end
    -- What follows the lines of a file is not a part of it, such as the message of the next commit.
    -- Data of a binary file has empty lines.
    if its.hunks or (opened and ((words == "" and not binary) or words:find("^%-%- ?$") ~= nil or words:find("^commit ") ~= nil or words:find("^From ") ~= nil)) then
      begin(nil, from)
    end
    its.past = past
    if its.name == nil then continue end
    if opened and (String.starts_with(line, "--- ") or String.starts_with(line, "+++ ")) then
      local name = named(line)
      if name == "/dev/null" then
        if not its.sure and other ~= "" then
          its.name = bare(other, name)
          if its.at ~= nil then its.at = its.at! + #other - #its.name! end
        end
      else
        if not its.sure then its.name = bare(name, other) end
        -- The name is at the end of what the line has. One in quotes can be another text there.
        local written = line:match("^....([^\t\r]*)") or ""
        its.at = if String.ends_with(written, its.name!) then from + 4 + #written - #its.name! else nil end
      end
      other = name
    elseif opened then
      binary = binary or words == "GIT binary patch"
      local was, copied = words:match("^rename from (.*)$"), words:match("^copy from (.*)$")
      local now = words:match("^rename to (.*)$") or words:match("^copy to (.*)$")
      local mode = words:match("^new mode (%d+)$")
      if now ~= nil then its.name, its.sure = unquoted(now), true end
      local note = if was ~= nil then "was " .. unquoted(was)
        elseif copied ~= nil then "copy of " .. unquoted(copied)
        elseif mode ~= nil then "mode " .. mode
        elseif String.starts_with(line, "new file mode ") then "new"
        elseif String.starts_with(line, "deleted file mode ") then "deleted"
        else nil end
      if note ~= nil then its.notes[#its.notes + 1] = note end
    end
  end
  return out
end

--- Returns the part with the lines of `file`.
local function code(text: string, file: File): Parts.Node
  return { kind = "code", text = text:sub(file.from, file.past - 1), at = file.from, spans = file.spans }
end

return function(text: string): Parts.Node
  if text == "" then return { kind = "text", text = "There is no change." } end
  local kids: mut {Parts.Node} = {}
  local files = files_of(text)
  if #files == 1 then
    local whole = file_at(nil, 1)
    whole.past = #text + 1
    local past = 1
    for line in String.lines(text) do
      local kind = color_of(line, 1)
      if kind ~= nil then paint(whole, past, math.min(#line + 1, #text - past + 1), kind) end
      past = past + #line + 1
    end
    return code(text, whole)
  end
  for _, file in ipairs(files) do
    if file.name ~= nil then
      local notes: mut {string} = { table.unpack(file.notes) }
      if file.added > 0 then notes[#notes + 1] = "+" .. tostring(file.added) end
      if file.removed > 0 then notes[#notes + 1] = "−" .. tostring(file.removed) end
      kids[#kids + 1] = { kind = "heading", text = file.name, at = file.at, value = if #notes > 0 then table.concat(notes, " ") else nil end }
    end
    -- Without changed lines, those of git say what changed, such as the mode.
    if String.trim(text:sub(file.from, file.past - 1)) ~= "" then
      kids[#kids + 1] = code(text, file)
    end
  end
  return { kind = "column", kids = kids }
end
