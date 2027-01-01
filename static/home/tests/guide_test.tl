--- The guide (/use/guide): its links lead to files and its programs compile and run.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Returns the paths of home.md and of all parts of the guide.
local function pages(): {string}
  local out: mut {string} = { "home.md" }
  for _, name in ipairs(assert(Fs.list("guide"))) do
    out[#out + 1] = "guide/" .. name
  end
  return out
end

--- Returns the first program in Teal of the page `path`, or the first one after the word `after`.
local function program(path: string, after?: string): string
  local text = assert(Fs.read(path))
  local from = if after ~= nil then assert(text:find("`" .. after .. " ", 1, true), after) else 1 end
  return (assert(text:match("```tl\n(.-)```", from), path))
end

local function test_each_link_of_the_guide_leads_to_a_file()
  local dead: mut {string} = {}
  for _, page in ipairs(pages()) do
    for to in assert(Fs.read(page)):gsub("%]%(#[%w-]+%)", ""):gmatch("%]%(([^)<]+)%)") do
      -- Buttons, other sites, the documentation and the services, which are not in the home folder.
      if String.starts_with(to, "!") or (String.starts_with(to, "/") and not String.starts_with(to, "/use/")) or to:find("://", 1, true) ~= nil or to == "plan.png" then
        continue
      end
      -- The home folder has only these at the start.
      local own = to == "~/" or to == "~/home.md" or String.starts_with(to, "~/practice/") or to == "~/apps/" or to == "~/views/"
      local path = if own then to:sub(3) elseif String.starts_with(to, "/use/") then to:sub(6) else Fs.dirname(page) .. "/" .. to end
      if Fs.stat(if path == "" then "." else path end) == nil then
        dead[#dead + 1] = page .. ": " .. to
      end
    end
  end
  assert(#dead == 0, table.concat(dead, "\n"))
end

--- Waits until the state of a window has this value, which the page can get after the text.
local function shows(desk: Desk, name: string, what: "rendered" | "changed", wanted: boolean)
  desk:wait(name .. " " .. what .. ": " .. tostring(wanted), function(): true?
    local state = desk:window(name).state
    if state == nil then return nil end
    return if (if what == "rendered" then state.rendered else state.changed end) == wanted then true else nil end
  end)
end

local function test_the_programs_of_the_guide_run()
  Desk.run(function(desk)
    desk:follow("home.md", "Programs")
    desk:line("/use/guide/09-programs.md", "cd ~/practice; cosmic bring.tl")
    desk:text("practice/+cosmic", "Things to bring: 4")
    desk:line("/use/guide/09-programs.md", "Dice")
    desk:follow("/use/guide/+Dice", "Roll")
    desk:text("/use/guide/+Dice", "You rolled")
    local called = "/use/guide/08-several-agents.md"
    -- The command `Here` shows another file in the window of its line.
    local id = desk:window("/use/guide/09-programs.md").id
    desk:line("/use/guide/09-programs.md", "Here /use/guide/08-several-agents.md")
    desk:text("/use/guide/08-several-agents.md", "# 8. ")
    assert(desk:window("/use/guide/08-several-agents.md").id == id, desk:picture())
    -- `Undo` brings back the old text with its name.
    desk:press("/use/guide/08-several-agents.md", "Undo")
    desk:text("/use/guide/09-programs.md", "# 9. ")
    assert(desk:window("/use/guide/09-programs.md").id == id, desk:picture())
    shows(desk, "/use/guide/09-programs.md", "changed", false)
    desk:press("/use/guide/09-programs.md", "Redo")
    desk:text("/use/guide/08-several-agents.md", "# 8. ")
    -- Files with the same text, and a folder without its slash.
    for _, name in ipairs({ "a.md", "b.md", "practice" }) do
      desk:line(called, "Here " .. name)
      called = if name == "practice" then "practice/" else name end
      desk:wait(called, function(): true?
        local window = desk:has(called)
        return if window ~= nil and window.id == id and window.tag:find(" Undo ", 1, true) ~= nil then true else nil end
      end)
    end
    shows(desk, "practice/", "rendered", true)
    for _, name in ipairs({ "b.md", "a.md", "/use/guide/08-several-agents.md" }) do
      desk:press(called, "Undo")
      called = name
      desk:wait(called, function(): true?
        return if desk:has(called) ~= nil then true else nil end
      end)
    end
    -- In the window of an output.
    desk:line("home.md", "echo hello")
    desk:text("+echo", "hello")
    desk:line("+echo", "Here a.md")
    desk:text("a.md", "same")
    shows(desk, "a.md", "rendered", true)
    desk:press("a.md", "Undo")
    desk:window("+echo")
    -- Letters that the person types in the name are not files.
    local typed = desk:window("+echo").id
    for _, name in ipairs({ "b", "b.", "b.m", "b.md" }) do
      desk:write(typed .. "/tag", name .. " Get Del Undo |")
    end
    desk:press(typed, "Get")
    desk:text("b.md", "same")
    desk:press(typed, "Undo")
    assert(desk:window("+echo").id == typed, desk:picture())
  end, { files = { ["a.md"] = "same", ["b.md"] = "same", ["practice/bring.tl"] = program("guide/09-programs.md"), ["apps/Dice/main.tl"] = program("guide/10-apps.md"), ["apps/Here/main.tl"] = program("guide/10-apps.md", "Here") } })
end
