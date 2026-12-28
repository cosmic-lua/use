--- The plumber decides what a press on a text means. After you change it and press Put, the page uses your version.
---
--- It reads one line of JSON for each press: the `text`, the id of the `window`, its `name`, and the `folder` of the window, to which a file name is
--- relative. It prints one line for each press:
---
---     open home.md:5,7    shows a file, a window or a folder, at these lines
---     browse https://…    opens a browser tab
---     run ls -l           runs a line of the shell

local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Stream = require("cosmic.stream")

--- Returns the action for `text`.
local function meant(text: string): string
  if text:match("^https?://") ~= nil or text:match("^mailto:") ~= nil then
    return "browse " .. text
  end
  -- A pull request number, such as #7056.
  local number = text:match("^#(%d+)$")
  if number ~= nil then return "browse https://github.com/cosmic-lua/cosmic/pull/" .. number end
  return "open " .. text
end

for line in Stream.lines(Stream.from_fd(0)):each() do
  local press = assert(Json.decode_object(line))
  assert(Fs.stdout:write(meant(Json.string_of(press["text"]) or "") .. "\n"))
end
