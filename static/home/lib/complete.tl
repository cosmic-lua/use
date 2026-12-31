--- Completes the word at the cursor in a tag, or in the line of a shell window. The place of the word decides what it can become: a command, a file, a window or a value.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Html = require("cosmic.html")
local Models = require("cosmic.agent.models")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local Shown = require("lib.shown")

local record Complete
  --- The models of an agent by company, and its efforts. `Model` and `Effort` take one of them.
  MODELS: {string: {string}}
  EFFORTS: {string}

  --- What a word can become: the text for the tag, and the short form for the list. A folder ends with a slash.
  record Match
    text: string
    shown: string
  end

  --- The word before the cursor and what it can become.
  record Found
    word: string
    matches: mut {Match}
    --- Why a folder that is there could not be listed.
    failed?: string
  end

  --- The tag up to the cursor, and what is known about its window.
  record Asked
    before: string
    --- Whether the text after the bar is for a person or an agent, and no command.
    prose: boolean
    --- Whether that text is a comment, so that not even `Move` is a command.
    comment: boolean
    --- Whether the first word of the tag is a name.
    named: boolean
    --- The commands of this tag, and the names of the windows, as this window can write them.
    commands: {string}
    windows: {string}
    --- If the line after the bar names the window that receives a text, the names and the ids of such windows.
    links?: {string}
    link_ids?: {string}
    --- The number of columns.
    columns: integer
    --- Returns the path of a name in the folder of this window. The `first` word of a tag names a file from the home folder instead.
    place: function(name: string, first: boolean): string
    --- Returns the names of the programs and then those of the shell.
    programs: function(): {string}
  end

  --- A completion that is in the tag now. `Tab` goes on to its next match until the tag changes.
  record Going
    --- The window or column, or `page`.
    id: string
    --- The texts before and after the word, and the word as it was typed.
    before: string
    typed: string
    after: string
    matches: {Match}
    --- The position of the cursor after the word, as the host counts it.
    mut cursor: integer
    --- The number of the match in the tag, or 0.
    mut at: integer
    --- The tag as the completion left it. If `body` is true, the word is in the text of a console, and this is what the person typed.
    mut tag: string
    body: boolean
    --- What to show in place of matches, if there are none because of an error. The next `Tab` asks again.
    failed?: string
  end
end

--- Returns the short names of the models of `provider`, with `before` in front of each.
local function names_of(provider: string, before: string): {string}
  local out: mut {string} = {}
  for _, one in ipairs(Models.of(provider)) do
    out[#out + 1] = before .. one.name
  end
  return out
end

Complete.MODELS = { anthropic = names_of("anthropic", ""), claude = names_of("anthropic", "claude/"), gemini = names_of("gemini", ""), openai = names_of("openai", "") }
Complete.EFFORTS = { "low", "medium", "high", "xhigh", "max" }

--- The commands of the shell, which do not change.
local shell: {string} = {}

--- Returns the names of the commands of the shell.
function Complete.shell(): ({string}) | (nil, Failure)
  if #shell > 0 then return shell end
  local result, why = Child.run({ assert(Proc.executable()), "sh", "-c", "help" }, { stdout = "capture", stderr = "capture", timeout_ns = Clock.seconds(20) })
  if result == nil then return nil, why end
  local out: mut {string} = { "cosmic" }
  -- `help` lists the names in indented lines.
  for line in String.lines(result.stdout or "") do
    if String.starts_with(line, "  ") then
      for name in line:gmatch("%S+") do
        if name:find("^%w[%w_-]*$") ~= nil then out[#out + 1] = name end
      end
    end
  end
  shell = out
  return out
end

--- Returns the last word of `text`. A space after a backslash is part of the word.
local function last_word(text: string): string
  -- Hide each backslash and its character, so that every space that is left ends a word.
  local hidden = text:gsub("\\.", "__")
  local at = hidden:find("%S*$") or 1
  return text:sub(at)
end

--- Returns the names of `names` that start with `word`. If there are none, upper and lower case count as equal.
local function begin_with(names: {string}, word: string): {string}
  local out: mut {string} = {}
  local seen: mut {string: boolean} = {}
  for _, exact in ipairs({ true, false }) do
    for _, name in ipairs(names) do
      if seen[name] ~= true and (if exact then String.starts_with(name, word) else String.starts_with(name:lower(), word:lower()) end) then
        seen[name] = true
        out[#out + 1] = name
      end
    end
    if #out > 0 then break end
  end
  return out
end

--- Returns the names as matches.
local function plain(names: {string}): mut {Complete.Match}
  local out: mut {Complete.Match} = {}
  for _, name in ipairs(names) do
    out[#out + 1] = { text = name, shown = name }
  end
  return out
end

--- Returns the files and folders whose name starts with `word`. In a line of the shell, `quoted` is true, and a backslash goes before a space. Elsewhere
--- a space ends a name, so names with one are left out. The second value says why the folder could not be listed. A folder that is missing has no matches, and that
--- is no error.
local function files(asked: Complete.Asked, word: string, quoted: boolean, first?: boolean): (mut {Complete.Match}, string?)
  local out: mut {Complete.Match} = {}
  local bare = if quoted then (word:gsub("\\(.)", "%1")) else word end
  local folder, start = bare:match("^(.*/)([^/]*)$")
  folder, start = folder or "", start or bare
  local path = asked.place(if folder == "" then "./" else folder end, first == true)
  local names, why = Fs.list(path)
  if names == nil then
    if why.errno == sys.ENOENT or why.errno == sys.ENOTDIR then return out, nil end
    return out, why.message
  end
  local seen: mut {string} = {}
  for _, name in ipairs(names) do
    if name:sub(1, 1) ~= "." or start:sub(1, 1) == "." then seen[#seen + 1] = name end
  end
  for _, name in ipairs(begin_with(seen, start)) do
    if utf8.len(name) == nil or name:find("%c") ~= nil or (not quoted and name:find("[%s|]") ~= nil) then
      continue
    end
    local there, _ = Fs.status((path:gsub("/*$", "/")) .. name)
    local shown = name .. (if there ~= nil and there.is_dir then "/" else "" end)
    local text = folder .. shown
    if quoted then
      -- The shell replaces a `~` only if no backslash is before it.
      local home, rest = text:match("^(~/)(.*)$")
      text = (home or "") .. ((rest or text):gsub("[%s\\'\"$`&;|<>()*?%[%]!#{}~]", "\\%0"))
    end
    out[#out + 1] = { text = text, shown = shown }
  end
  return out, nil
end

--- Returns the word and the files for it.
local function in_folder(asked: Complete.Asked, word: string, quoted: boolean, first?: boolean): Complete.Found
  local matches, failed = files(asked, word, quoted, first)
  return { word = word, matches = matches, failed = failed }
end

--- Returns the numbers from 1 to `most`.
local function numbers(most: integer): {string}
  local out: mut {string} = {}
  for n = 1, most do
    out[n] = tostring(n)
  end
  return out
end

--- Finds the word before the cursor and what it can become.
function Complete.find(asked: Complete.Asked): Complete.Found
  local bar = asked.before:find("|", 1, true)
  local line = if bar == nil then asked.before else asked.before:sub(bar + 1) end
  local word = last_word(line)
  local lead = line:sub(1, #line - #word)
  local first = lead:find("%S") == nil
  if bar ~= nil and first and asked.links ~= nil then
    local there = begin_with(asked.links!, word)
    if #there == 0 and word ~= "" then there = begin_with(asked.link_ids or {}, word) end
    if #there > 0 or word == "" then return { word = word, matches = plain(there) } end
  end
  -- `+` starts the name of a window, also after a folder.
  if Fs.basename(word):sub(1, 1) == "+" then
    local there = plain(begin_with(asked.windows, word))
    if #there > 0 then return { word = word, matches = there } end
  end
  if bar == nil and first and asked.named then
    return in_folder(asked, word, false, true)
  end
  local command = lead:match("^%s*(%S+)%s+$") or ""
  local values: {string}? = nil
  if command == "Move" or command == "Swap" or command == "Column" then
    values = numbers(asked.columns + (if command == "Move" then 1 else 0 end))
  elseif command == "Effort" then
    values = Complete.EFFORTS
  elseif command == "Model" then
    local all: mut {string} = {}
    for _, company in ipairs({ "anthropic", "gemini", "openai", "claude" }) do
      for _, name in ipairs(Complete.MODELS[company]!) do
        all[#all + 1] = name
      end
    end
    values = all
  end
  local shown = lead:match("^%s*Show%s+(%d*)%s*$")
  if bar ~= nil and shown ~= nil and not asked.comment then
    return { word = word, matches = plain(begin_with(if shown == "" then numbers(4) else { "Columns", "Windows" } end, word)) }
  end
  -- These two are apps, so they are not in the list. They are words of a window, and `Swap` also one of a column.
  local takes = asked.named and (command == "Move" or command == "Swap")
  for _, one in ipairs(asked.commands) do
    takes = takes or one == command
  end
  if bar ~= nil and values ~= nil and takes and not asked.comment then
    return { word = word, matches = plain(begin_with(values, word)) }
  end
  if bar ~= nil and asked.prose then
    return if word == "" then { word = word, matches = {} } else in_folder(asked, word, false) end
  end
  -- After `|`, `;` or `&` the shell starts another command.
  local later = not first and lead:find("[|;&]%s*$") ~= nil
  if first or later or bar == nil then
    if word:find("/", 1, true) == nil then
      local all: mut {string} = {}
      if not later then
        for _, name in ipairs(asked.commands) do
          all[#all + 1] = name
        end
      end
      for _, name in ipairs(asked.programs()) do
        all[#all + 1] = name
      end
      local found = begin_with(all, word)
      if #found > 0 then return { word = word, matches = plain(found) } end
    end
    return in_folder(asked, word, later or String.starts_with(word, "./"))
  end
  -- `Edit` and `Look` take a pattern.
  if command == "Look" or lead:find("^%s*Edit%s") ~= nil then
    return { word = word, matches = {} }
  end
  return in_folder(asked, word, lead:find("^%s*New%s") == nil)
end

--- Returns the start that all the matches share.
function Complete.shared(matches: {Complete.Match}): string
  local out = matches[1]!.text
  for _, one in ipairs(matches) do
    while not String.starts_with(one.text, out) do
      out = out:sub(1, -2)
    end
  end
  -- Do not end inside a character, or after a backslash whose character differs.
  while #out > 0 and utf8.len(out) == nil do
    out = out:sub(1, -2)
  end
  local slashes = out:match("\\*$") or ""
  return if #slashes % 2 == 1 then out:sub(1, -2) else out end
end

--- Returns the matches as HTML, from the one in the tag on, so that this one is always in view. A press on one sends `Complete N`. If there
--- are none, it returns the error.
function Complete.list(going: Complete.Going): string
  if going.failed ~= nil then return Html.raw(Html.escape(going.failed)) end
  local out: mut {string} = {}
  local count = #going.matches
  for i = 0, math.min(count, 12) - 1 do
    local n = (math.max(going.at, 1) - 1 + i) % count + 1
    local name = Html.raw(Html.escape(going.matches[n]!.shown))
    out[#out + 1] = Shown.pressed("Complete " .. tostring(n)) .. (if n == going.at then "<b>" .. name .. "</b>" else name end) .. "</a>"
  end
  return table.concat(out, " ")
end

return Complete
