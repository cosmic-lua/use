--- Makes the style sheet theme.css from the theme that comes with cosmic (static/home/theme.tl). The pages of the documentation use it, and the page
--- until its program runs. Later themes come from the program (static/home/lib/theme.tl), and page/theme.js makes the same variables of them.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Files = require("site.files")
local Proc = require("cosmic.proc")
local Shape = require("cosmic.shape")

local record Theme
  --- The files that make it.
  FROM: {string}
  --- What the style sheet needs of a theme: `Host.Theme`, whose own names are in the tree of the home folder.
  record File
    scheme: string
    colors: {string: string}
    night?: {string: string}
    sans: {string}
    mono: {string}
    sizes: {string: number}
    rendered: {string: number}
    tags: string
  end
end

local HOME <const> = Files.UI .. "/home"
Theme.FROM = { "site/theme.tl", HOME .. "/theme.tl", HOME .. "/lib/theme.tl", HOME .. "/lib/data.tl", HOME .. "/lib/host.tl" }

local SHAPE <const> = Shape.record_of("Theme.File")
--- The units of the sizes that are not points.
local UNITS <const>: {string: string} = { spacing = "", width = "rem", column_width = "rem" }
--- Prints the theme as the program sends it. It runs in the home folder.
local PRINTS <const> = [[
local Fs, Json, Theme = require("cosmic.fs"), require("cosmic.json"), require("lib.theme")
local text = assert(Fs.read("theme.tl"))
local read = Theme.read(text, text)
assert(#read.faults == 0, table.concat(read.faults, "\n"))
print(assert(Json.encode_any(read.theme)))
]]

--- Returns the theme that comes with cosmic.
function Theme.came(): Theme.File
  local env = Env.all()
  env["COSMIC_TREE"] = "."
  local result = assert(Child.run({ assert(Proc.executable()), "-e", PRINTS }, { cwd = HOME, env = env, stdout = "capture", timeout_ns = Clock.seconds(120) }))
  assert(Child.shell_status(result) == 0, "theme.tl was refused")
  return (assert(SHAPE:decode_into(result.stdout or "")))
end

--- Returns the style sheet for `theme`, with a variable for each value.
function Theme.css(theme: Theme.File): string
  local out: mut {string} = {}
  local function add(name: string, value: string)
    out[#out + 1] = "  --" .. name:gsub("_", "-") .. ": " .. value .. ";\n"
  end
  local night = theme.night
  for name, day in pairs(theme.colors) do
    add(name, if night ~= nil then "light-dark(" .. day .. ", " .. night[name]! .. ")" else day end)
  end
  for name, size in pairs(theme.sizes) do
    add(name, string.format("%g", size) .. (UNITS[name] or "px"))
  end
  for name, size in pairs(theme.rendered) do
    add("rendered_" .. name, string.format("%g", size))
  end
  for name, fonts in pairs({ sans = theme.sans, mono = theme.mono }) do
    local all: mut {string} = {}
    for _, font in ipairs(fonts) do
      all[#all + 1] = if font:find("^[a-z-]+$") ~= nil then font else '"' .. font .. '"' end
    end
    add(name, table.concat(all, ", "))
  end
  add("tag-side", if theme.tags == "bottom" then "1" else "0" end)
  table.sort(out)
  return "/* Made from home/theme.tl by site/theme.tl. */\n:root {\n  color-scheme: " .. (if night ~= nil then "light dark" else theme.scheme end) .. ";\n" .. table.concat(out) .. "}\n"
end

return Theme
