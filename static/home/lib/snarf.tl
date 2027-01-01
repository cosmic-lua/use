--- The clipboard of the person's computer as files. /dev/snarf is its text, as in Plan 9. /mnt/snarf has all its forms: one copy can be a text, the same
--- text with its format, and an image. The folder and the name of a form are its type, such as `text/html` and `image/png`. The file `README` there lists the files.
---
--- The program of the windows (apps/windows/main.tl) serves these files, because only its host can use the clipboard. Each read asks the host, and each
--- write goes there. So the files have what the person copied in any program, and what is written here can be pasted in any program.
---
--- The folder also has the history, which lib/snarfs.tl stores: `log`, `event`, and a folder for each copy, by its id. The host sends what the person copies,
--- cuts and pastes in the windows as a write to `page/copied`: JSON with `how`, which is `copy` or `paste`, and `forms`, the bytes in base64 by type.
---
--- A question is the message `snarf` of lib/host.tl. The host writes the answer to `page/snarf`.

local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Codec = require("cosmic.codec")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Service = require("cosmic.service")
local Snarfs = require("lib.snarfs")
local String = require("cosmic.string")

--- The file `README`, which lists the files.
local README <const> = [[
The clipboard of your computer as files: its text, its other forms, and the history of what you copied.

The file /dev/snarf is the clipboard of your computer. What you copy in any program is there, and what you write there can be pasted in any program. The name is that of the clipboard in Plan 9.

```sh
cat /dev/snarf                     # prints what you copied
wc -l plan.md > /dev/snarf         # copies the output of a command
sort /dev/snarf > sorted.txt
```

## text with a format, and images

One copy can have several forms of the same thing. If you copy words from a page of the web, the clipboard has them as plain text and as HTML. The program where you paste takes the form that it likes best. The folder /mnt/snarf has all forms, and the path of each one is its type:

```sh
cd /mnt/snarf
cat index                          # the types that the clipboard has now, as lines of JSON
cat text/html
cp image/png ~/shot.png
cp ~/shot.png image/png            # copies an image
```

- `text/plain`, `text/html` and `image/png` work everywhere. A listing always shows these three, and `index` says which ones are there. The apps for the Mac and the iPhone take other types too, such as `text/csv`. A browser can refuse them, or keep them for other pages.
- A write to one form is a new copy with that form alone.
- `all` has the whole copy as one JSON object. Write to it to copy several forms at once. A program for plain text cannot paste HTML, so give both:

  ```sh
  echo '{"text/plain": "two cups", "text/html": "<b>two</b> cups"}' > /mnt/snarf/all
  ```

  Bytes that are not text are `{"base64": "…"}`.
- Another kind of image, such as `image/jpeg`, is copied as PNG. An image or a formatted text that a program of your computer copied in a form of its own is there as PNG or HTML.
- Files that you copied in the Finder are not there. Paste them in a window.

## the history

The folder also has the history of this machine: what you copied, cut or pasted in its windows, and what its programs copied. What you copied in another program is only there if you pasted it here. What you only pasted here is deleted after one day, because it can be a password. All other copies stay until you delete them. The app for the Mac also leaves out what a password manager marked as secret, but not all of them do that. A page in a browser cannot see this mark. What you copy in a window is kept as plain text. A form of more than 44 MiB is not kept, and the apps for the Mac and the iPhone leave out the fields of one line, such as those of a form.

```sh
cd /mnt/snarf
tail -n 5 log                      # the last copies, as lines of JSON with their ids
grep -i invoice log
cat k3x9a7bq/text/plain            # one copy, by its id
cat k3x9a7bq/all > all             # copies it again
rm -r k3x9a7bq                     # deletes it from the history
head -n 1 event                    # waits for the next copy
```

The folder of a copy has the same files as the clipboard, but only to read. The same content is in the history once. If you copy it again, it moves to the end of the log and keeps its id. A window can show `log`, the texts of a copy and this `README`.

Every program and every agent in this machine can read and write the clipboard, and read the history. The answer to a hidden question, such as a key, is not kept. Your browser can ask you first, or want a press: then a button at the top right of the page says so. A window cannot show the clipboard itself, so use it with a command.
]]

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

--- The programs that wait for the next copy in `event`.
local followers: mut {Channel.Queue<string>} = {}

--- Tells the person that the history cannot keep a copy.
local failed: function(text: string) = function(_: string) end

--- Adds `forms`, the bytes by type, to the history. If that fails, the person learns it, and what they or the program did goes on.
function Snarf.keep(how: Snarfs.How, forms: {string: string})
  local some = false
  for _, data in pairs(forms) do
    some = some or data ~= ""
  end
  if not some then return end
  local line, why = Snarfs.add(how, forms)
  if line == nil then
    return failed("the history of the clipboard cannot keep this copy: " .. tostring(why))
  end
  if line == false then return end
  for _, queue in ipairs(followers) do
    local _, _ = queue:send(line)
  end
end

--- The task that keeps the newest copy. It ends after those of the copies before.
local keeping: Poll.Task? = nil

--- Does [`Snarf.keep`] in a task of its own, in the order of the calls. What the person types next does not wait for a slow disk.
function Snarf.kept(how: Snarfs.How, forms: {string: string})
  keeping = Poll.spawn(function() Snarf.keep(how, forms) end)
end

--- Adds what the person copied or pasted in a window to the history. `text` is what the host writes to `page/copied`.
function Snarf.copied(text: string): (true) | (nil, Failure)
  local said, why = Json.decode_object(text)
  if said == nil then return nil, why end
  local forms, broken = forms_of(said)
  if forms == nil then return nil, broken end
  Snarf.kept(if said["how"] == "paste" then "paste" else "copy" end, forms)
  return true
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
  Snarf.keep("program", forms)
  return true
end

--- Returns the file of one form. A write to it is a new copy, with this form alone.
local function form(ask: Ask, name: string): Directory.File
  return {
    read = function(): (string) | (nil, Failure) return read(ask, name) end,
    write = function(data: string): (true) | (nil, Failure) return copy(ask, { [name] = data }) end,
  }
end

--- Returns the text of `index`: a line of JSON for each type.
local function index_text(types: {string}): string
  local out: mut {string} = {}
  for i, name in ipairs(types) do
    out[i] = assert(Json.encode({ type = name })) .. "\n"
  end
  return table.concat(out)
end

--- Returns the text of `all`: a JSON object with each form by its type. A text is a string, and other bytes are `{"base64": "…"}`.
local function all_text(forms: {string: string}): (string) | (nil, Failure)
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

--- Returns the names in the folder `path` of the copy `id`, whose own folder is "".
local function old_names(id: string, path: string): ({string}) | (nil, Failure)
  local types, why = Snarfs.types(id)
  if types == nil then return nil, why end
  local names: mut {string} = if path == "" then { "all", "index" } else {} end
  for _, name in ipairs(types) do
    local folder, form_name = name:match("^([^/]*)/(.*)$")
    local one = if path == "" then folder elseif path == folder then form_name else nil end
    if one ~= nil and names[#names] ~= one then names[#names + 1] = one end
  end
  return names
end

--- Returns what is at `path` in the folder of the copy `id`. Its files are those of the clipboard, but only to read.
local function old(id: string, path: string): Directory.File?
  if path == "all" then
    return { read = function(): (string) | (nil, Failure)
      local forms, why = Snarfs.forms(id)
      if forms == nil then return nil, why end
      return all_text(forms)
    end }
  end
  if path == "index" then
    return { read = function(): (string) | (nil, Failure)
      local types, why = Snarfs.types(id)
      if types == nil then return nil, why end
      return index_text(types)
    end }
  end
  if path == "" then
    return { names = function(): ({string}) | (nil, Failure) return old_names(id, "") end }
  end
  local types, _ = Snarfs.types(id)
  for _, name in ipairs(types or {}) do
    if name == path then
      return { read = function(): (string) | (nil, Failure)
        local forms, why = Snarfs.forms(id, name)
        if forms == nil then return nil, why end
        if forms[name] == nil then return nil, Failure.new("this copy was deleted") end
        return forms[name]!
      end }
    end
  end
  local names, _ = old_names(id, path)
  return if names ~= nil and #names > 0 then { names = function(): {string} return names end } else nil end
end

--- Returns what is at a path in /mnt/snarf, or nil if nothing is there.
local function at(ask: Ask, path: string): Directory.File?
  if path == "" then
    return {
      names = function(): ({string}) | (nil, Failure)
        local ids, why = Snarfs.ids()
        if ids == nil then return nil, why end
        return { "README", "all", "event", "image", "index", "log", "text", table.unpack(ids) }
      end,
      remove = function(name: string): (true) | (nil, Failure)
        if not Snarfs.has(name) then
          return nil, Failure.new(name .. ": only a copy of the history can be deleted")
        end
        return Snarfs.remove(name)
      end,
    }
  end
  if path == "README" then return Service.readme(README)("", "") end
  if path == "log" then return { read = Snarfs.log } end
  if path == "event" then
    return { open = function(_: Directory.How): Directory.Open
      local queue: Channel.Queue<string> = Channel.new({ capacity = 1024, overflow = "close" })
      followers[#followers + 1] = queue
      return {
        read = function(_: integer, _: integer): (string) | (nil, Failure)
          local line, why = queue:receive()
          if line == nil then return nil, why end
          return if line == false then "" else line end
        end,
        close = function(_: boolean): true
          queue:close()
          for i, one in ipairs(followers) do
            if one == queue then
              table.remove(followers, i)
              break
            end
          end
          return true
        end,
      }
    end }
  end
  if path == "all" then
    return {
      read = function(): (string) | (nil, Failure)
        local answer, why = ask("read")
        if answer == nil then return nil, why end
        local forms, broken = forms_of(answer)
        if forms == nil then return nil, broken end
        return all_text(forms)
      end,
      write = function(data: string): (true) | (nil, Failure) return copy_all(ask, data) end,
    }
  end
  if path == "index" then
    return { read = function(): (string) | (nil, Failure)
      local answer, why = ask("types")
      if answer == nil then return nil, why end
      return index_text(types_of(answer))
    end }
  end
  local id, rest = path:match("^([^/]+)/?(.*)$")
  if id ~= nil and Snarfs.has(id) then return old(id, rest or "") end
  -- A program that opens the form of another type looks up its folder first.
  if path:find("^[%w.+-]+$") ~= nil then
    return { names = function(): {string} return KNOWN[path] or {} end }
  end
  if path:find("^[%w.+-]+/[%w.+-]+$") ~= nil then return form(ask, path) end
  return nil
end

--- Returns whether a window cannot show the file `path`, because it would wait for the host or for the next copy. It can show the history and the `README`.
function Snarf.waits(path: string): boolean
  if path == Snarf.TEXT then return true end
  if not String.starts_with(path, Snarf.AT .. "/") then return false end
  local rest = path:sub(#Snarf.AT + 2)
  return rest ~= "log" and rest ~= "README" and not Snarfs.has(rest:match("^[^/]*") or "")
end

--- Serves both paths, in a task of [`Poll.run`]. `tell` sends a message to the host. The task that calls this must be the one that takes the lines of the
--- host: it cannot wait for an answer that it must take itself, so it cannot use the clipboard. `trouble` shows a text to the person.
function Snarf.serve(tell: function(message: Host.Message), trouble: function(text: string)): (Snarf.Served) | (nil, Failure)
  failed = trouble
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
  -- A paste also leaves the disk when nobody looks at the history.
  local pruning = Poll.spawn(function()
    local told = false
    while Clock.sleep(Clock.seconds(60)) ~= nil do
      local ok, why = Snarfs.prune()
      if ok == nil and not told then
        trouble("the history of the clipboard cannot delete old pastes: " .. tostring(why))
      end
      told = ok == nil
    end
  end)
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
      pruning:cancel()
      if keeping ~= nil then local _, _ = keeping!:join() end
      Snarfs.close()
    end,
  }
end

return Snarf
