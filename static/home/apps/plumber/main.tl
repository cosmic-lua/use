--- The plumber decides what a press on a text means. To change it, copy its folder to ~/apps: the page uses your version at once.
---
--- It reads one line of JSON for each press: the `text`, the id of the `window`, its `name`, and the `folder` of the window, to which a file name is
--- relative. `word` is the name at the mouse, such as [`Fs.read`] in `assert(Fs.read(path))`. It prints one line for each press:
---
---     open home.md:5,7    shows a file, a window or a folder, at these lines
---     browse https://…    opens a browser tab
---     run ls -l           runs a line of the shell, in a window of its own

local Docs = require("lib.docs")
local Fs = require("cosmic.fs")
local Help = require("lib.help")
local Json = require("cosmic.json")
local Pulls = require("lib.pulls")
local Stream = require("cosmic.stream")

Help.answer()

--- The addresses of the names that cosmic documents, once the page has written them.
local addresses: mut {string: string} = {}
local known = false

--- Returns the address of the documentation of `name`: a name with a dot, such as [`Fs.read`] or [`cosmic.fs`], or the code of an error.
local function documented(name: string): string?
  if name:find("^[%w_]+%.[%w_.]+$") == nil and name:find("^%l+_[%l_]+$") == nil then return nil end
  if not known then
    for _, one in ipairs(Docs.names() or {}) do
      known = true
      addresses[one.name] = one.address
    end
  end
  local address = addresses[name]
  if address == nil or address == "" or (name:find(".", 1, true) == nil and address:find("/errors/", 1, true) == nil) then
    return nil
  end
  return address
end

--- Returns the action for `text`. `word` is the name at the mouse, and `folder` is the folder of the window.
local function meant(text: string, word: string, folder: string): string
  if text:match("^https?://") ~= nil or text:match("^mailto:") ~= nil then
    return "browse " .. text
  end
  -- A pull request number, such as #7056 or cosmic-lua/use#266. In a folder of /mnt/github it is one of that repository.
  if text:find("^[%w_./-]*#%d+$") ~= nil and Pulls.place(text, folder) ~= nil then
    return "run Pulls '" .. text .. "'"
  end
  if text:find("%s") == nil and Fs.stat(if text:sub(1, 1) == "/" then text else folder .. "/" .. text end) == nil then
    local address = documented(text) or documented(word)
    if address ~= nil then return "open " .. address end
  end
  return "open " .. text
end

for line in Stream.lines(Stream.from_fd(0)):each() do
  local press = assert(Json.decode_object(line))
  assert(Fs.stdout:write(meant(Json.string_of(press["text"]) or "", Json.string_of(press["word"]) or "", Json.string_of(press["folder"]) or "") .. "\n"))
end
