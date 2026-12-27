--- The plumber: it says what a press on some text means. Change it here and press Put, and the next press goes by your version, which is /home/plumb.tl.
---
--- It gets one line of JSON for each press: the `text`, the `window` with its number, the `name` of that,
--- and the `folder` that it works in, where a name begins. It prints one line for each:
---
---     open home.md:5,7    shows a file, a window or a folder, and those lines
---     browse https://…    opens a tab of the browser
---     run ls -l           runs a line by the shell

local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Stream = require("cosmic.stream")

--- What to do with `text`.
local function meant(text: string): string
  if text:match("^https?://") ~= nil or text:match("^mailto:") ~= nil then
    return "browse " .. text
  end
  -- A pull request, as #7056.
  local number = text:match("^#(%d+)$")
  if number ~= nil then return "browse https://github.com/cosmic-lua/cosmic/pull/" .. number end
  return "open " .. text
end

for line in Stream.lines(Stream.from_fd(0)):each() do
  local press = assert(Json.decode_object(line))
  assert(Fs.stdout:write(meant(Json.string_of(press["text"]) or "") .. "\n"))
end
