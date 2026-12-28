--- The guide (~/guide): its links lead to files, its programs compile and run, and its parts open in one window.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.txt", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.txt", letters = "r" }, { path = "shortcuts.txt", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "style.css", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.txt", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Returns the paths of home.md and of all parts of the guide.
local function pages(): {string}
  local out: mut {string} = { "home.md" }
  for _, name in ipairs(assert(Fs.list("guide"))) do
    out[#out + 1] = "guide/" .. name
  end
  return out
end

--- Returns the first program in Teal of the page `path`.
local function program(path: string): string
  return (assert(assert(Fs.read(path)):match("```tl\n(.-)```"), path))
end

local function test_each_link_of_the_guide_leads_to_a_file()
  local dead: mut {string} = {}
  for _, page in ipairs(pages()) do
    for to in assert(Fs.read(page)):gmatch("%]%(([^)<]+)%)") do
      -- Buttons, other sites and the documentation, which is not in the home folder.
      if String.starts_with(to, "!") or String.starts_with(to, "/") or to:find("://", 1, true) ~= nil or to == "plan.png" then
        continue
      end
      local path = if String.starts_with(to, "~/") then to:sub(3) else Fs.dirname(page) .. "/" .. to end
      if Fs.stat(if path == "" then "." else path end) == nil then
        dead[#dead + 1] = page .. ": " .. to
      end
    end
  end
  assert(#dead == 0, table.concat(dead, "\n"))
end

local function test_the_parts_of_the_guide_open_in_one_window()
  Desk.run(function(desk)
    desk:follow("home.md", "Windows")
    local id = desk:window("guide/01-windows.md").id
    local count = #desk:ids()
    desk:follow("guide/01-windows.md", "Files")
    assert(desk:window("guide/02-files.md").id == id and #desk:ids() == count, desk:picture())
    -- Other files get a window of their own, and so does a part that is opened with Cmd.
    desk:follow("guide/02-files.md", "practice/plan.md")
    assert(desk:window("practice/plan.md").id ~= id, desk:picture())
    desk:follow("guide/02-files.md", "Selecting and finding", true)
    assert(desk:window("guide/03-selecting.md").id ~= id and desk:window("guide/02-files.md").id == id, desk:picture())
  end)
end

local function test_a_new_file_in_the_folder_of_the_guide_keeps_the_page()
  Desk.run(function(desk)
    desk:follow("home.md", "Files")
    local id = desk:window("guide/02-files.md").id
    desk:line("guide/02-files.md", "New list.md")
    assert(desk:window("guide/list.md").id ~= id and desk:window("guide/02-files.md").id == id, desk:picture())
  end)
end

local function test_a_field_for_a_key_goes_with_its_page()
  Desk.run(function(desk)
    desk:follow("home.md", "Connections")
    desk:follow("guide/12-connections.md", "Add a key for api.example.com")
    desk:wait("the field for the key", function(): true?
      return if desk:window("guide/12-connections.md").state!.hidden ~= "" then true else nil end
    end)
    desk:follow("guide/12-connections.md", "all commands and keys")
    desk:wait("the page without the field", function(): true?
      return if desk:window("guide/commands.md").state!.hidden == "" then true else nil end
    end)
  end)
end

local function test_the_programs_of_the_guide_run()
  Desk.run(function(desk)
    desk:follow("home.md", "Programs")
    desk:line("guide/09-programs.md", "cd ~/practice; cosmic bring.tl")
    desk:text("practice/+cosmic", "Things to bring: 4")
    desk:line("guide/09-programs.md", "Dice")
    desk:follow("guide/+Dice", "Roll")
    desk:text("guide/+Dice", "You rolled")
  end, { files = { ["practice/bring.tl"] = program("guide/09-programs.md"), ["apps/Dice/main.tl"] = program("guide/10-apps.md") } })
end
