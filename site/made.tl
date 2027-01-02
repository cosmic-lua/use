--- Makes what the site needs from cosmic: the parts of cosmic that the page runs, and the pages of the documentation.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Files = require("site.files")
local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")
local Pages = require("site.pages")
local Proc = require("cosmic.proc")
local Theme = require("site.theme")

local record Made
end

--- The modules of cosmic that the programs of a start use, beside its main module. A browser loads them, with what they require, before the start and
--- all at once. It loads any other part of cosmic when a program reads it, and the program waits for it. tests/start_test.tl counts those waits.
local FIRST <const>: {string} = {
  "cmd.cosmic.machine", "cmd.cosmic.sh", "cmd.cosmic.verb_list", "cosmic.agent.keys", "cosmic.agent.models", "cosmic.directory", "cosmic.factotum.page", "cosmic.factotum.srv", "cosmic.highlight", "cosmic.markdown", "cosmic.measure", "cosmic.net", "cosmic.net.srv", "cosmic.regex",
  "cosmic.removed", "cosmic.shape", "cosmic.tailnet.member", "cosmic.time", "cosmic.volume.srv", "cosmic.watch", "cosmic.xml", "internal.build.clock", "internal.build.code_identity", "internal.build.exit_status", "internal.build.fresh_tool", "internal.build.help_source", "internal.build.link_index", "internal.build.load_module", "internal.build.page_tool",
  "internal.build.program_folder", "internal.build.run_stamp", "internal.build.standalone", "internal.build.stale_reason", "internal.build.tree", "internal.build.work", "internal.cosmic.machine_keys", "internal.cosmic.machine_services", "internal.cosmic.measure_tables", "internal.cosmic.volume_server", "internal.shell.commands_files", "internal.shell.session",
  "lang.chunk_requires",
}
--- The file that says from what [`Files.OUT`] was made.
local FROM <const> = Files.OUT .. "/from"

--- Runs this cosmic with `words` and returns its output.
local function ran(words: {string}): string
  local result = assert(Child.run({ assert(Proc.executable()), table.unpack(words) }, { stdout = "capture", timeout_ns = Clock.seconds(120), capture_limit = 64 << 20 }))
  assert(Child.shell_status(result) == 0, "cosmic " .. table.concat(words, " ") .. " failed")
  return result.stdout or ""
end

--- Writes the parts of cosmic to the folder `to`, as `cosmic pack --page` does with these other `words`.
function Made.pack(to: string, words: {string})
  ran({ "pack", "--page", to, "--first", table.concat(FIRST, ","), table.unpack(words) })
  -- Only a page that offers itself as a download needs the launcher.
  assert(Fs.remove(to .. "/launcher.bin"))
end

--- Returns what [`Files.OUT`] depends on: this cosmic, the modules that write it, and the theme.
local function from(): string
  local all: mut {string} = { assert(Fs.read("site/made.tl")), assert(Fs.read("site/pages.tl")) }
  for _, path in ipairs(Theme.FROM) do
    all[#all + 1] = assert(Fs.read(path))
  end
  return ran({ "--version" }) .. Hash.hex_sha256(table.concat(all)) .. "\n"
end

--- Makes all of it in [`Files.OUT`].
function Made.make()
  -- A run that fails keeps what an earlier one made.
  local making = Files.OUT .. ".making"
  assert(Fs.remove_tree(making))
  assert(Fs.mkdirs(making))
  -- This is read first: if cosmic changes meanwhile, the parts count as old.
  local made_from = from()
  Made.pack(making .. "/page", {})
  assert(Fs.write(making .. "/page/theme.css", Theme.css(Theme.came())))
  local book = assert(Pages.read(ran({ "docs", "--book" })))
  print(assert(Pages.write(book, making .. "/pages")), "pages of documentation")
  assert(Fs.write(making .. "/from", made_from))
  assert(Fs.remove_tree(Files.OUT))
  assert(Fs.rename(making, Files.OUT))
end

--- Returns true if [`Files.OUT`] is there and nothing that it depends on has changed.
function Made.current(): boolean
  return Fs.read(FROM) == from()
end

return Made
