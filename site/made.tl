--- Makes what the site needs from cosmic: the parts of cosmic that the page runs, and the pages of the documentation.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Files = require("site.files")
local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")
local Pages = require("site.pages")
local Proc = require("cosmic.proc")

local record Made
end

--- The file that says from what [`Files.OUT`] was made.
local FROM <const> = Files.OUT .. "/from"

--- Runs this cosmic with `words` and returns its output.
local function ran(words: {string}): string
  local result = assert(Child.run({ assert(Proc.executable()), table.unpack(words) }, { stdout = "capture", timeout_ns = Clock.seconds(120), capture_limit = 64 << 20 }))
  assert(Child.shell_status(result) == 0, "cosmic " .. table.concat(words, " ") .. " failed")
  return result.stdout or ""
end

--- Returns what [`Files.OUT`] depends on: this cosmic, and the modules that write it.
local function from(): string
  return ran({ "--version" }) .. Hash.hex_sha256(assert(Fs.read("site/made.tl")) .. assert(Fs.read("site/pages.tl"))) .. "\n"
end

--- Makes all of it in [`Files.OUT`].
function Made.make()
  -- A run that fails keeps what an earlier one made.
  local making = Files.OUT .. ".making"
  assert(Fs.remove_tree(making))
  assert(Fs.mkdirs(making))
  ran({ "pack", "--page", making .. "/page" })
  -- Only a page that offers itself as a download needs the launcher.
  assert(Fs.remove(making .. "/page/launcher.bin"))
  local book = assert(Pages.read(ran({ "docs", "--book" })))
  print(assert(Pages.write(book, making .. "/pages")), "pages of documentation")
  assert(Fs.write(making .. "/from", from()))
  assert(Fs.remove_tree(Files.OUT))
  assert(Fs.rename(making, Files.OUT))
end

--- Returns when [`Files.OUT`] was made, in seconds, or nil if it is missing or was made from something else.
function Made.at(): integer?
  if Fs.read(FROM) ~= from() then return nil end
  local found = assert(Fs.stat(FROM))
  return found.mtime
end

return Made
