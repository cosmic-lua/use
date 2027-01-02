--- The fields that every app shows as they are: signs of columns and windows, what a link does, and the field for a key.

local Desk = require("tests.desk")
local Host = require("lib.host")
local Shown = require("lib.shown")
local Signs = require("lib.signs")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local function same(is: string, wanted: string)
  assert(is == wanted, " is     " .. is .. "\n wanted " .. wanted)
end

local function test_a_column_has_the_most_urgent_sign_of_its_windows()
  local all = Signs.of({
    { id = "c1", windows = { { id = "w1", name = "a.txt", state = "" }, { id = "w2", name = "+Demo", state = "done" }, { id = "w3", name = "+make", state = "failed" } } },
    { id = "c2", windows = { { id = "w4", name = "", state = "idle" } } },
    { id = "c3", windows = {} },
  })
  local function sign(id: string): string
    local one = all[id]!
    return one.about .. " [" .. (one.state or "") .. "]"
  end
  same(sign("c1"), "1: a.txt, +Demo is done, +make failed [failed]")
  same(sign("w1"), "a: a.txt []")
  same(sign("w3"), "c: +make failed [failed]")
  same(sign("c2"), "2: a window without a name []")
  same(sign("w4"), "a: a window without a name []")
  same(sign("c3"), "3: empty []")
end

local function test_a_link_says_what_a_click_does()
  local function does(text: string, wanted: string)
    for _, html in ipairs({ Shown.line(text), Shown.html(text) }) do
      local out: mut {string} = {}
      for name, value in html:gmatch(' data%-(%l+)="([^"]*)"') do
        out[#out + 1] = name .. " " .. value
      end
      same(table.concat(out, "; "), wanted)
    end
  end
  does("[a](b.md)", "open b.md")
  does("[a](./my%20plan.md:3)", "open my plan.md:3")
  does("[a](100%.md)", "open 100%.md")
  does("[a](b.md#c%20d)", "open b.md#c%20d")
  does("[a](one%0A%20touch%20two)", "open one touch two")
  does("[a](https://example.com/a%20b?c=1&d=2)", "open https://example.com/a%20b?c=1&amp;d=2")
  does("[a](<!Look one \"two\">)", "press Look one &quot;two&quot;")
  does("[a](<!date +%H:%M>)", "press date +%H:%M")
  -- An address in the text is a link in a page only.
  assert(Shown.html("see a.md:3"):find('data-open="a.md:3"', 1, true) ~= nil)
  same(Shown.pressed("Complete 2"), '<a href="!Complete 2" data-press="Complete 2">')
end

local function test_the_program_says_what_the_signs_show()
  Desk.run(function(desk)
    desk:starts("sh job.sh", 3)
    desk:text("+sh", "begins\n")
    local id = desk:window("+sh").id
    local function shows(state: string?, about: string)
      desk:wait(about, function(): true?
        for i = #desk.said, 1, -1 do
          local its = desk.said[i]!.signs
          if its ~= nil then
            local window, column = its[id], its[desk.column_ids[#desk.column_ids]!]
            return if window ~= nil and column ~= nil and window.state == state and column.state == state and window.about == "a: " .. about and column.about == tostring(#desk.columns) .. ": " .. about then true else nil end
          end
        end
        return nil
      end)
    end
    shows("waits", "+sh waits for you")
    -- A page that loads again gets them again.
    local before = #desk.said
    desk:write("page/again", "")
    desk:heard("signs", function(): boolean return true end, before)
    desk:put("go1", "")
    shows("done", "+sh is done")
    desk:over("+sh")
    desk:ctl("+sh", "seen")
    shows(nil, "+sh")
    assert(desk:row("+sh").letter == "a")
    local words = desk:heard("words", function(one: Host.Message): boolean return one.id == id end)
    assert(words.prints == true)
  end, { files = { ["job.sh"] = "echo begins\necho waits Which one? > /mnt/acme/$winid/status\nwhile [ ! -e go1 ]; do sleep 0.02; done\necho done > /mnt/acme/$winid/status\n" } })
end

--- A sign for short work would flash.
local function test_only_longer_work_shows()
  Desk.run(function(desk)
    local function works(from: integer): boolean
      for i = from, #desk.said do
        for _, its in pairs(desk.said[i]!.signs or {}) do
          if its.state == "works" then return true end
        end
      end
      return false
    end
    desk:line("home.md", "sh job.sh 0.2")
    desk:text("+sh", "ends\n")
    desk:over("+sh")
    assert(not works(1))
    desk:line("home.md", "sh job.sh 1.2")
    desk:heard("signs", function(said): boolean
      for _, its in pairs(said.signs!) do
        if its.state == "works" then return true end
      end
      return false
    end)
  end, { files = { ["job.sh"] = "echo works > /mnt/acme/$winid/status\nsleep $1\necho idle > /mnt/acme/$winid/status\necho ends\n" } })
end

local function test_a_program_asks_for_a_key()
  Desk.run(function(desk)
    desk:ctl("home.md", "hidden api.example.com (a|b)- Type a key of Example")
    local asks = desk:window("home.md").state!.asks!
    same(asks.host .. " " .. asks.begins, "api.example.com (a|b)-")
    same(asks.prompt, "Type a key of Example. The key goes only to api.example.com")
    same(asks.wrong, "This is not a valid key. Type a key of Example. The key goes only to api.example.com")
    desk:ctl("home.md", "typed key:api.example.com")
    assert(desk:window("home.md").state!.asks == nil)
  end)
end

--- No program deletes a key: the page shows a button, and tells the program that the person pressed it.
local function test_a_program_asks_to_delete_a_key()
  Desk.run(function(desk)
    desk:ctl("home.md", "forget api.example.com")
    local asks = desk:window("home.md").state!.asks!
    assert(asks.forget == true and asks.host == "api.example.com")
    desk:ctl("home.md", "forgot key:api.example.com")
    assert(desk:window("home.md").state!.asks == nil)
  end)
end
