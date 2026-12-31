--- The clipboard of the person's computer as files. /dev/snarf is its text, as in Plan 9. /mnt/snarf has all its forms: one copy can be a text, the same
--- text with its format, and an image. The folder and the name of a form are its type, such as `text/html` and `image/png`. guide/clipboard.md lists the files.
---
--- The program of the windows (apps/windows/main.tl) serves these files, because only its host can use the clipboard. Nothing is kept here: each read asks
--- the host, and each write goes there. So the files have what the person copied in any program, and what is written here can be pasted in any program.
---
--- A question is the message `snarf` of lib/host.tl. The host writes the answer to `page/snarf`.

local Codec = require("cosmic.codec")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")

local record Snarf
  --- The path of the text, and the folder with all forms.
  TEXT: string
  AT: string

  --- What [`Snarf.serve`] returns.
  record Served
    --- Takes the answer of the host to a question.
    answers: function(text: string)
    --- Ends the files.
    close: function()
  end
end

Snarf.TEXT, Snarf.AT = "/dev/snarf", "/mnt/snarf"

--- The forms that a listing shows, because all hosts know them. A listing does not ask what the clipboard has: some browsers ask the person at each look.
local KNOWN <const>: {string: {string}} = { text = { "html", "plain" }, image = { "png" } }

--- The time that an answer can take, in seconds. If the browser wants a press, the page waits less for it (static/snarf.js).
local PATIENCE <const> = 90

--- A question that waits for its answer.
local record Asked
  mut answer?: {string: Json.Value}
  came: Poll.Notifier
end

--- Asks the host, and returns its answer. `how`, `name` and `forms` are those of the message.
local type Ask = function(how: string, name?: string, forms?: {string: string}): ({string: Json.Value}) | (nil, Failure)

--- Returns the types that an answer names.
local function types_of(answer: {string: Json.Value}): {string}
  local out: mut {string} = {}
  for _, one in ipairs(Json.array_of(answer["types"]) or {}) do
    out[#out + 1] = assert(Json.string_of(one))
  end
  return out
end

--- Returns the bytes of the forms in an answer, by type.
local function forms_of(answer: {string: Json.Value}): ({string: string}) | (nil, Failure)
  local out: mut {string: string} = {}
  for name, data in pairs(Json.object_of(answer["forms"]) or {}) do
    local bytes, why = Codec.unbase64(Json.string_of(data) or "")
    if bytes == nil then return nil, why end
    out[name] = bytes
  end
  return out
end

--- Returns the form `name` of the clipboard. An empty clipboard has an empty text.
local function read(ask: Ask, name: string): (string) | (nil, Failure)
  local answer, why = ask("read", name)
  if answer == nil then return nil, why end
  local forms, broken = forms_of(answer)
  if forms == nil then return nil, broken end
  local data, types = forms[name], types_of(answer)
  if data ~= nil then return data end
  if #types == 0 then
    if name == "text/plain" then return "" end
    return nil, Failure.new("the clipboard is empty")
  end
  return nil, Failure.new(("the clipboard has no %s. It has %s"):format(name, table.concat(types, ", ")))
end

--- Makes `forms` the whole content of the clipboard.
local function copy(ask: Ask, forms: {string: string}): (true) | (nil, Failure)
  local coded: mut {string: string} = {}
  for name, data in pairs(forms) do
    if String.starts_with(name, "text/") and String.as_utf8(data) ~= data then
      return nil, Failure.new(name .. ": this is not text in UTF-8")
    end
    coded[name] = Codec.base64(data)
  end
  local answer, why = ask("copy", nil, coded)
  if answer == nil then return nil, why end
  return true
end

--- Returns the file of one form. A write to it is a new copy, with this form alone.
local function form(ask: Ask, name: string): Directory.File
  return {
    read = function(): (string) | (nil, Failure) return read(ask, name) end,
    write = function(data: string): (true) | (nil, Failure) return copy(ask, { [name] = data }) end,
  }
end

--- Returns the JSON of `all`: an object with each form by its type. A text is a string, and other bytes are `{"base64": "…"}`.
local function all_text(ask: Ask): (string) | (nil, Failure)
  local answer, why = ask("read")
  if answer == nil then return nil, why end
  local forms, broken = forms_of(answer)
  if forms == nil then return nil, broken end
  local out: mut {string: Json.Value} = {}
  for name, data in pairs(forms) do
    out[name] = if String.starts_with(name, "text/") and String.as_utf8(data) == data then data else { base64 = Codec.base64(data) } end
  end
  local text, unwritten = Json.encode(out)
  if text == nil then return nil, unwritten end
  return text .. "\n"
end

--- Copies the forms in such a JSON.
local function copy_all(ask: Ask, text: string): (true) | (nil, Failure)
  local given, why = Json.decode_object(text)
  if given == nil then return nil, why end
  local forms: mut {string: string} = {}
  for name, value in pairs(given) do
    if name:find("^[%w.+-]+/[%w.+-]+$") == nil then
      return nil, Failure.new(name .. ": this is not a type, such as text/html")
    end
    local data = Json.string_of(value)
    if data == nil then
      local coded = Json.string_of((Json.object_of(value) or {})["base64"])
      if coded == nil then
        return nil, Failure.new(name .. [[: write a string, or {"base64": "…"}]])
      end
      local bytes, broken = Codec.unbase64(coded)
      if bytes == nil then return nil, broken end
      data = bytes
    end
    forms[name] = data
  end
  if next(forms) == nil then
    return nil, Failure.new([[write at least one form, such as {"text/plain": "hello"}]])
  end
  return copy(ask, forms)
end

--- Returns what is at a path in /mnt/snarf, or nil if nothing is there.
local function at(ask: Ask, path: string): Directory.File?
  if path == "" then
    return { names = function(): {string} return { "all", "image", "index", "text" } end }
  end
  if path == "all" then
    return {
      read = function(): (string) | (nil, Failure) return all_text(ask) end,
      write = function(data: string): (true) | (nil, Failure) return copy_all(ask, data) end,
    }
  end
  if path == "index" then
    return { read = function(): (string) | (nil, Failure)
      local answer, why = ask("types")
      if answer == nil then return nil, why end
      local out: mut {string} = {}
      for i, name in ipairs(types_of(answer)) do
        out[i] = assert(Json.encode({ type = name })) .. "\n"
      end
      return table.concat(out)
    end }
  end
  -- A window looks for the marks on its text here (lib/sheet.tl).
  if String.ends_with(path, ".marks.svg") then return nil end
  -- A program that opens the form of another type looks up its folder first.
  if path:find("^[%w.+-]+$") ~= nil then
    return { names = function(): {string} return KNOWN[path] or {} end }
  end
  if path:find("^[%w.+-]+/[%w.+-]+$") ~= nil then return form(ask, path) end
  return nil
end

--- Returns whether a window cannot show the file `path`, because it would wait for the host.
function Snarf.waits(path: string): boolean
  return path == Snarf.TEXT or String.starts_with(path, Snarf.AT .. "/")
end

--- Serves both paths, in a task of [`Poll.run`]. `tell` sends a message to the host. The task that calls this must be the one that takes the lines of the
--- host: it cannot wait for an answer that it must take itself, so it cannot use these files.
function Snarf.serve(tell: function(message: Host.Message)): (Snarf.Served) | (nil, Failure)
  local takes = coroutine.running()
  local waiting: mut {integer: Asked} = {}
  local last = 0
  local function ask(how: string, name?: string, forms?: {string: string}): ({string: Json.Value}) | (nil, Failure)
    if coroutine.running() == takes then
      return nil, Failure.new("a window cannot wait for the clipboard. Use a command, such as cat /dev/snarf")
    end
    last = last + 1
    local n = last
    local asked: Asked = { answer = nil, came = Poll.notifier() }
    waiting[n] = asked
    tell({ kind = "snarf", n = n, how = how, name = name, forms = forms })
    local came, why = asked.came:wait(PATIENCE * 1000000000)
    waiting[n] = nil
    local answer = asked.answer
    if answer == nil then
      if came == nil and why.kind == "cancelled" then return nil, why end
      return nil, Failure.new("the page did not answer for the clipboard")
    end
    local refused = Json.string_of(answer["error"])
    if refused ~= nil then return nil, Failure.new(refused) end
    return answer
  end
  local text, untexted = Directory.serve(Snarf.TEXT, function(path: string): Directory.File?
    return if path == "" then form(ask, "text/plain") else nil end
  end)
  if text == nil then return nil, untexted end
  local forms, unformed = Directory.serve(Snarf.AT, function(path: string): Directory.File?
    return at(ask, path)
  end)
  if forms == nil then
    text:close()
    return nil, unformed
  end
  return {
    answers = function(line: string)
      local answer, _ = Json.decode_object(line)
      if answer == nil then return end
      local asked = waiting[Json.integer_of(answer["n"]) or 0]
      if asked == nil then return end
      asked.answer = answer
      asked.came:notify_all()
    end,
    close = function()
      text:close()
      forms:close()
    end,
  }
end

return Snarf
