--- Reads a Teal file that holds only values. Nothing of the file runs, because this reader knows no calls and no operators. The file has one form:
---
---     local Host = require("lib.host")
---     local came = require("original.theme")
---
---     local theme: Host.Theme = { ...came, scheme = "dark", colors = { ...came.colors!, paper = "#111" }, tags = came.tags }
---
---     return theme
---
--- `require("original.theme")` names the file /use/original/theme.tl, which is read in the same way. `...came` takes in all its values, and those after it replace them. The type
--- is for cosmic and for editors, and this reader does not use it. To get a record from the value, check it with [`cosmic.shape`].

local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")

--- A file of the person that was checked.
local class Checked
  name: string
  --- What it holds. Without a table this is empty.
  values: {string: Json.Value}
  --- The line of each value, and of the `...` of each table, such as `colors....`.
  lines: {string: integer}
  --- The errors, each with the name of the file and the line.
  faults: mut {string}
  --- The first byte of each value, by its path.
  froms: {string: integer}

  --- Adds an error for each table that lacks a value of `came`, the values of the original `module`. The file must take them in itself, so that it shows
  --- where each value comes from.
  function complete(self, came: {string: Json.Value}, module: string)
    --- Looks at the table at `path`, which has the values `mine`.
    local function look(path: string, its: {string: Json.Value}, mine: {string: Json.Value})
      local names: mut {string} = {}
      for name in pairs(its) do
        names[#names + 1] = name
      end
      table.sort(names)
      for _, name in ipairs(names) do
        local old, new = Json.object_of(its[name]), Json.object_of(mine[name])
        if mine[name] == nil then
          local from = if path == "" then "came" else "came." .. path .. "!" end
          self:fault(path, "`" .. name .. "` is missing. To keep the other original values, begin this table with `..." .. from .. ",` and the file with `local came = require(\"" .. module .. "\")`")
          return
        elseif old ~= nil and new ~= nil then
          look((if path == "" then "" else path .. "." end) .. name, old, new)
        end
      end
    end
    look("", came, self.values)
  end

  --- Adds the error `why` of the value at `path`. Only the first error of a value counts.
  function fault(self, path: string, why: string)
    -- A value that the file took in has the line of the `...` that did it.
    local line, above = self.lines[path], path
    while line == nil and above ~= "" do
      above = above:match("^(.*)%.[^.]*$") or ""
      line = self.lines[(if above == "" then "" else above .. "." end) .. "..."] or self.lines[above]
    end
    local begins = self.name .. ":" .. tostring(line or 1) .. ": " .. (if path == "" then "" else path .. ": " end)
    for _, one in ipairs(self.faults) do
      if String.starts_with(one, begins) then return end
    end
    self.faults[#self.faults + 1] = begins .. why
  end

  --- Returns the names of the values of the table in the order of the file.
  function names(self): {string}
    local out: mut {string} = {}
    for name in pairs(self.values) do
      out[#out + 1] = name
    end
    table.sort(out, function(a: string, b: string): boolean
      return (self.froms[a] or 0) < (self.froms[b] or 0)
    end)
    return out
  end

  --- Returns the errors in the order of their lines.
  function sorted(self): {string}
    table.sort(self.faults, function(a: string, b: string): boolean
      local one, other = tonumber(a:match(":(%d+):")) or 0, tonumber(b:match(":(%d+):")) or 0
      return if one ~= other then one < other else a < b end
    end)
    return self.faults
  end
end

local record Data
  --- What a file holds, or why it was refused.
  record Read
    value?: Json.Value
    --- The line of each value, by its path, such as `colors.paper` or `sans.2`, and of the `...` of each table, such as `colors....`.
    lines: {string: integer}
    --- The error, with its line.
    fault?: string
    --- The first and the last byte of each value in `text`, by its path. The path of the table itself is "".
    froms: {string: integer}
    lasts: {string: integer}
    --- What each table takes in, by its path, such as `came.colors!`, and the last byte of that.
    takes: {string: string}
    took: {string: integer}
    --- The text of the file, with `\n` as each line end.
    text: string
  end

  type File = Checked
end

local ESCAPES <const>: {string: string} = { n = "\n", t = "\t", r = "\r", ["\\"] = "\\", ['"'] = '"', ["'"] = "'" }

--- Reads `content`, the text of the file. With `names`, a value of a field of that name can be a name that `local NAME = require("MODULE")` gives, and is
--- the name of that module here. `inside` has the paths of the files that take in this one.
function Data.read(content: string, names?: string, inside?: {string}): Data.Read
  -- Teal takes each kind of line end for the same.
  local text = content:gsub("\r\n?", "\n")
  local at = 1
  local lines: mut {string: integer} = {}
  local froms: mut {string: integer} = {}
  local lasts: mut {string: integer} = {}
  local takes: mut {string: string} = {}
  local took_to: mut {string: integer} = {}
  local fault: string? = nil
  --- The modules, by their names in the file.
  local modules: mut {string: string} = {}

  --- Returns the number of the line at `place`.
  local function line_of(place: integer): integer
    local _, count = text:sub(1, place - 1):gsub("\n", "")
    return count + 1
  end
  local function refused(why: string)
    if fault == nil then fault = tostring(line_of(at)) .. ": " .. why end
  end
  --- Goes to the next word or sign, after spaces and comments.
  local function skip()
    while true do
      at = text:find("%S", at) or (#text + 1)
      if text:sub(at, at + 1) ~= "--" then return end
      local level = text:match("^%-%-%[(=*)%[", at)
      if level ~= nil then
        local _, last = text:find("]" .. level .. "]", at, true)
        if last == nil then return refused("this comment has no end") end
        at = last + 1
      else
        at = (text:find("\n", at, true) or #text) + 1
      end
    end
  end
  --- Goes past `sign` and returns true, if it is next.
  local function took(sign: string): boolean
    if text:sub(at, at + #sign - 1) ~= sign then return false end
    at = at + #sign
    return true
  end
  --- Reads a string in quotes.
  local function quoted(): string?
    local quote = text:sub(at, at)
    local from = at + 1
    local out: mut {string} = {}
    while true do
      local stop = text:find("[\\\n" .. quote .. "]", from)
      if stop == nil or text:sub(stop, stop) == "\n" then
        refused("this string has no end")
        return nil
      end
      out[#out + 1] = text:sub(from, stop - 1)
      if text:sub(stop, stop) == quote then
        at = stop + 1
        return table.concat(out)
      end
      local plain = ESCAPES[text:sub(stop + 1, stop + 1)]
      if plain == nil then
        refused("a string can have only the escapes \\n, \\t, \\r, \\\\, \\\" and \\'")
        return nil
      end
      out[#out + 1] = plain
      from = stop + 2
    end
  end

  --- The values of the modules that were read, by their names in the file.
  local held: mut {string: Json.Value} = {}
  --- Returns the values of the file that has the name `name` here.
  local function values_of(name: string): Json.Value?
    if held[name] ~= nil then return held[name] end
    local module = modules[name]!
    local its = module:match("^original%.(.+)$")
    if its == nil then
      refused("`" .. module .. "` is no original. Take in a file of " .. Own.CAME .. "/original, such as `require(\"original.theme\")`")
      return nil
    end
    local path = Own.CAME .. "/original/" .. its:gsub("%.", "/") .. ".tl"
    local more, why = Fs.read(path)
    if more == nil then
      refused(tostring(why))
      return nil
    end
    local files: mut {string} = { path }
    for _, one in ipairs(inside or {}) do
      if one == path then
        refused(path .. " takes in itself")
        return nil
      end
      files[#files + 1] = one
    end
    local read = Data.read(more, nil, files)
    if read.fault ~= nil then refused(path .. ":" .. read.fault) end
    if read.value ~= nil then held[name] = read.value end
    return read.value
  end
  --- Reads `came`, or a value in it, such as `came.colors!`. Returns nil if no name of a module is next, or after an error.
  local function taken(): Json.Value?
    local name = text:match("^[%a_][%w_]*", at)
    if name == nil or modules[name] == nil then return nil end
    at = at + #name
    local out = values_of(name)
    while fault == nil do
      local _, last, field = text:find("^!?%.([%a_][%w_]*)", at)
      if last == nil or not (field is string) then break end
      out = (Json.object_of(out) or {})[field]
      if out == nil then
        refused("`" .. modules[name]! .. "` has no value `" .. field .. "` there")
      end
      at = last + 1
    end
    if fault == nil then local _ = took("!") end
    return if fault == nil then out else nil end
  end

  -- The two functions below call each other.
  local record Walk
    fields: function(path: string): Json.Value?
    value: function(path: string): Json.Value?
  end
  function Walk.fields(path: string): Json.Value?
    local named: mut {string: Json.Value} = {}
    local listed: mut {Json.Value} = {}
    --- The values that `...` takes in.
    local came: {string: Json.Value}? = nil
    while true do
      skip()
      if took("}") then break end
      if took("...") then
        if came ~= nil or next(named) ~= nil or #listed > 0 then
          refused("write `...` once, and first in its table")
          return nil
        end
        skip()
        local from = at
        lines[(if path == "" then "" else path .. "." end) .. "..."] = line_of(at)
        local value = taken()
        came = Json.object_of(value)
        if came == nil and value ~= nil then
          refused("`...` takes in only a table whose values have names. Write the whole list here. In plumbing.tl, write `{ rules = came },`")
          return nil
        elseif came == nil then
          refused("after `...`, write what `local came = require(\"original.NAME\")` gives, such as `came` or `came.colors!`")
          return nil
        end
        takes[path], took_to[path] = text:sub(from, at - 1), at - 1
        skip()
        if not took(",") and not took(";") and text:sub(at, at) ~= "}" then
          refused("write a comma after `..." .. takes[path]! .. "`")
          return nil
        end
        continue
      end
      local name = text:match("^([%a_][%w_]*)%s*=", at)
      local begins = at
      if name ~= nil then
        at = text:find("=", at, true)! + 1
      elseif took("[") then
        skip()
        if text:find("^[\"']", at) == nil then
          refused("write the name of a value in quotes, as in [\"name\"]")
          return nil
        end
        name = quoted()
        skip()
        if name ~= nil and not took("]") then refused("a ] is missing") end
        skip()
        if fault == nil and not took("=") then refused("a = is missing") end
      end
      if fault ~= nil then return nil end
      local its = (if path == "" then "" else path .. "." end) .. (name or tostring(#listed + 1))
      lines[its] = line_of(begins)
      if name ~= nil and named[name] ~= nil then
        refused("`" .. its .. "` is there twice")
        return nil
      end
      skip()
      froms[its] = at
      local one = Walk.value(its)
      if one == nil then return nil end
      lasts[its] = at - 1
      if name ~= nil then named[name] = one else listed[#listed + 1] = one end
      if (next(named) ~= nil or came ~= nil) and #listed > 0 then
        refused("this table has values with a name and values without one")
        return nil
      end
      skip()
      if not took(",") and not took(";") and text:sub(at, at) ~= "}" then
        refused("write a comma after the value of `" .. its .. "`")
        return nil
      end
    end
    if came ~= nil then
      for name, one in pairs(came) do
        if named[name] == nil then named[name] = one end
      end
    end
    return if #listed > 0 then Json.array(listed) else named end
  end
  function Walk.value(path: string): Json.Value?
    if text:find("^[\"']", at) ~= nil then return quoted() end
    if took("{") then return Walk.fields(path) end
    if text:find("^%[=*%[", at) ~= nil then
      refused("write this string in quotes")
      return nil
    end
    local word = text:match("^%-?[%w_.]+[eEpP][+-]%d+", at) or text:match("^%-?[%w_.]+", at) or text:match(utf8.charpattern, at) or ""
    local number = if word:find("^%-?%.?%d") ~= nil then tonumber(word) else nil end
    if names ~= nil and path:match("[^.]*$") == names and modules[word] ~= nil then
      at = at + #word
      return modules[word]
    end
    if modules[text:match("^[%a_][%w_]*", at) or ""] ~= nil then return taken() end
    if number == nil and word ~= "true" and word ~= "false" then
      refused((if word == "" then "a value is missing" else "`" .. word .. "` is no value" end) .. ". This file can hold only strings, numbers, true, false and tables")
      return nil
    end
    at = at + #word
    if number ~= nil then return number end
    return word == "true"
  end

  --- Goes past the words that `pattern` finds here, and returns its capture.
  local function words(pattern: string): string?
    skip()
    local _, last = text:find("^" .. pattern, at)
    if last == nil then return nil end
    local found = text:sub(at, last):match(pattern)
    at = last + 1
    return found
  end
  -- What is not UTF-8 could not go to the host.
  local _, wrong = utf8.len(text)
  if wrong ~= nil then
    at = wrong
    refused("this is not UTF-8")
    return { lines = lines, fault = fault, froms = froms, lasts = lasts, takes = takes, took = took_to, text = text }
  end
  local const, is = "%s*<const>", "%s*=%s*require%s*%(%s*[\"'][%w_.]+[\"']%s*%)"
  while true do
    skip()
    local from = at
    if (words("(local)%s+[%a_][%w_]*" .. is) or words("(local)%s+[%a_][%w_]*" .. const .. is)) == nil then
      break
    end
    local name, module = text:sub(from, at - 1):match("^local%s+([%w_]+).-[\"']([%w_.]+)[\"']%s*%)$")
    if name ~= nil and module ~= nil then modules[name] = module end
  end
  local its = "%s*:%s*[%a_{][%w_.:%s}]*="
  local name = words("local%s+([%a_][%w_]*)" .. its) or words("local%s+([%a_][%w_]*)" .. const .. its)
  local out: Json.Value? = nil
  if name == nil then
    refused("write `local NAME: TYPE = {` and the values. This file can hold only one table of values")
  else
    skip()
    if text:sub(at, at) ~= "{" then refused("write a table, which begins with {") end
    froms[""] = at
    if fault == nil then out = Walk.value("") end
    lasts[""] = at - 1
    if out ~= nil and words("return%s+([%a_][%w_]*)") ~= name then
      refused("end with `return " .. name .. "`, and nothing else after the table")
    end
    skip()
    if at <= #text then refused("nothing can come after `return " .. name .. "`") end
  end
  return { value = if fault == nil then out else nil end, lines = lines, fault = fault, froms = froms, lasts = lasts, takes = takes, took = took_to, text = text }
end

--- Reads the file `name` with the content `text`, and checks that it holds what `spec` says. `names` is that of [`Data.read`].
function Data.file<T>(name: string, text: string, spec: Shape.Spec<T>, names?: string): Data.File
  local read = Data.read(text, names)
  local value = read.value
  if value == nil then
    return { name = name, values = {}, lines = read.lines, faults = { name .. ":" .. (read.fault or "") }, froms = read.froms }
  end
  local file: Checked = { name = name, values = Json.object_of(value) or {}, lines = read.lines, faults = {}, froms = read.froms }
  local all = spec.misses
  if all ~= nil then
    for _, miss in ipairs(all(value)) do
      file:fault(table.concat(miss.steps, "."), miss.message)
    end
  else
    -- Only the shape of a record knows all its errors.
    local fine, miss = spec.check(value)
    if not fine then file:fault(table.concat(miss.steps, "."), miss.message) end
  end
  return file
end

--- Returns `came` with each value of `mine` in its place. The lists of `mine` replace those of `came`.
function Data.over(came: {string: Json.Value}, mine: {string: Json.Value}): mut {string: Json.Value}
  local out: mut {string: Json.Value} = {}
  for name, value in pairs(came) do
    out[name] = value
  end
  for name, value in pairs(mine) do
    local old, new = Json.object_of(out[name]), Json.object_of(value)
    out[name] = if old ~= nil and new ~= nil then Data.over(old, new) else value end
  end
  return out
end

--- Returns the text of the file `name` after a change of the value at `steps`, such as `{ "agent", "model" }`. All else stays, also the comments. Returns
--- nil and a Failure if `text` has an error.
function Data.set(name: string, text: string, steps: {string}, value: string | integer): (string) | (nil, Failure)
  local read = Data.read(text)
  if read.fault ~= nil then return nil, Failure.new(name .. ":" .. read.fault) end
  local new = if value is string then '"' .. value:gsub('[\\"\n\t\r]', { ["\\"] = "\\\\", ['"'] = '\\"', ["\n"] = "\\n", ["\t"] = "\\t", ["\r"] = "\\r" }) .. '"' else tostring(value) end
  local path = table.concat(steps, ".")
  local from, last = read.froms[path], read.lasts[path]
  if from ~= nil and last ~= nil then
    return read.text:sub(1, from - 1) .. new .. read.text:sub(last + 1)
  end
  --- Returns the value at the first `count` of `steps`.
  local function value_at(count: integer): Json.Value?
    local its = read.value
    for i = 1, count do
      its = (Json.object_of(its) or {})[steps[i]!]
    end
    return its
  end
  -- The value is not there yet. It begins the innermost table that is, after what that table takes in.
  for depth = #steps - 1, 0, -1 do
    local brace = read.froms[table.concat(steps, ".", 1, depth)]
    if brace ~= nil then
      local at_depth = table.concat(steps, ".", 1, depth)
      local takes, last_taken = read.takes[at_depth], read.took[at_depth]
      local last_byte = read.lasts[at_depth]
      -- A table that the file took in as it is, such as `came.agent!`. The new table takes it in, and adds the value.
      local whole = read.text:sub(brace, brace) ~= "{"
      if whole then
        if Json.object_of(value_at(depth)) == nil or last_byte == nil then break end
        takes = read.text:sub(brace, last_byte):gsub("!$", "") .. "!"
      end
      for i = #steps, depth + 2, -1 do
        -- The table that this makes replaces one that the file took in, so it takes in that one.
        local taking = if takes ~= nil and Json.object_of(value_at(i - 1)) ~= nil then "..." .. takes .. "." .. table.concat(steps, "!.", depth + 1, i - 1) .. "!, " else "" end
        new = "{ " .. taking .. steps[i]! .. " = " .. new .. " }"
      end
      if whole and takes ~= nil and last_byte ~= nil then
        return read.text:sub(1, brace - 1) .. "{ ..." .. takes .. ", " .. steps[depth + 1]! .. " = " .. new .. " }" .. read.text:sub(last_byte + 1)
      end
      if last_taken ~= nil then
        return read.text:sub(1, last_taken) .. ", " .. steps[depth + 1]! .. " = " .. new .. read.text:sub(last_taken + 1)
      end
      return read.text:sub(1, brace) .. " " .. steps[depth + 1]! .. " = " .. new .. "," .. read.text:sub(brace + 1)
    end
  end
  return nil, Failure.new(name .. ": " .. path .. " needs a table")
end

return Data
