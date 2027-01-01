--- The clipboard as files (lib/snarf.tl). The desk is the host, and its clipboard is a table.

local Codec = require("cosmic.codec")
local Desk = require("tests.desk")
local Json = require("cosmic.json")
local Sqlite = require("cosmic.sqlite")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- The number of the last line that a test ran.
local ran = 0

--- Runs lines of the shell without a window, and returns what they printed.
local function sh(desk: Desk, lines: string): string
  ran = ran + 1
  local name = "ran" .. tostring(ran)
  desk:put(name .. ".sh", lines .. "\n")
  desk:line("page", ("sh %s.sh > %s.part 2>&1; mv %s.part %s.out"):format(name, name, name, name))
  local out = desk:wait("the end of: " .. lines, function(): string?
    return desk:file(name .. ".out")
  end)
  -- The page hears of a change a moment after the program that made it goes on.
  desk:settle()
  return out
end

local function is(got: string, want: string)
  assert(got == want, "got " .. got .. "\nwant " .. want)
end

local function has(got: string, want: string)
  assert(got:find(want, 1, true) ~= nil, "got " .. got .. "\nwant " .. want)
end

local function test_the_text_is_one_file()
  Desk.run(function(desk)
    is(sh(desk, "cat /dev/snarf"), "")
    is(sh(desk, "printf 'heron\\n  übër\\n' > /dev/snarf; cat /dev/snarf"), "heron\n  übër\n")
    is(assert(Codec.unbase64(desk.board["text/plain"]!)), "heron\n  übër\n")
    -- What was copied elsewhere since.
    desk.board = { ["text/plain"] = Codec.base64("wren") }
    is(sh(desk, "tr a-z A-Z < /dev/snarf > /dev/snarf; cat /dev/snarf"), "WREN")
    is(sh(desk, "echo ' two' >> /dev/snarf; cat /dev/snarf"), "WREN two\n")
    has(sh(desk, "printf '\\377' > /dev/snarf || echo refused"), "refused\n")
    is(sh(desk, "cat /dev/snarf"), "WREN two\n")
  end)
end

local function test_a_copy_has_several_forms()
  Desk.run(function(desk)
    desk.board = { ["text/plain"] = Codec.base64("hi"), ["text/html"] = Codec.base64("<b>hi</b>"), ["image/png"] = Codec.base64("\137PNG\0") }
    is(sh(desk, "ls /mnt/snarf /mnt/snarf/text"), "/mnt/snarf:\nREADME\nall\nevent\nimage\nindex\nlog\ntext\n\n/mnt/snarf/text:\nhtml\nplain\n")
    is(sh(desk, "cat /mnt/snarf/index"), '{"type":"image/png"}\n{"type":"text/html"}\n{"type":"text/plain"}\n')
    is(sh(desk, "cat /mnt/snarf/text/html"), "<b>hi</b>")
    sh(desk, "cp /mnt/snarf/image/png shot.png")
    is(assert(desk:file("shot.png")), "\137PNG\0")
    is(sh(desk, "cat /mnt/snarf/all"), '{"image/png":{"base64":"iVBORwA="},"text/html":"<b>hi</b>","text/plain":"hi"}\n')
    -- One form is a new copy, so nothing old stays beside it.
    sh(desk, "cp shot.png /mnt/snarf/image/png")
    is(sh(desk, "cat /mnt/snarf/index"), '{"type":"image/png"}\n')
    has(sh(desk, "cat /dev/snarf"), "the clipboard has no text/plain. It has image/png")
    sh(desk, [[echo '{"text/plain":"a","text/html":"<i>a</i>","image/png":{"base64":"iVBORwA="}}' > /mnt/snarf/all]])
    is(sh(desk, "cat /dev/snarf /mnt/snarf/text/html"), "a<i>a</i>")
    sh(desk, "echo pages > /mnt/snarf/application/pdf")
    is(sh(desk, "cat /mnt/snarf/application/pdf; cat /mnt/snarf/index"), 'pages\n{"type":"application/pdf"}\n')
    sh(desk, "echo '{\"text/plain\":\"a\"}' > /mnt/snarf/all")
    -- What is refused changes nothing.
    for _, line in ipairs({ "{}", "[1]", '{"text":"a"}', '{"image/png":{"base64":"?"}}', '{"image/png":3}' }) do
      has(sh(desk, "echo '" .. line .. "' > /mnt/snarf/all || echo refused"), "refused\n")
    end
    is(sh(desk, "cat /dev/snarf"), "a")
  end)
end

local function test_a_program_learns_why_it_failed()
  Desk.run(function(desk)
    desk.no_board = "this browser says no"
    has(sh(desk, "cat /dev/snarf"), "this browser says no")
    has(sh(desk, "echo hi > /dev/snarf || echo refused"), "this browser says no")
  end)
end

local function test_a_window_does_not_wait_for_the_clipboard()
  Desk.run(function(desk)
    desk:line("home.md", "plumb /mnt/snarf/")
    desk:text("/mnt/snarf/", "index")
    desk:line("home.md", "echo listed")
    desk:text("+echo", "listed")
    assert(desk:has("/mnt/snarf/+Errors") == nil and desk:has("+Errors") == nil, desk:picture())
    for _, path in ipairs({ "/dev/snarf", "/mnt/snarf/text/html" }) do
      desk:line("home.md", "plumb " .. path)
      desk:text("+Errors", path .. ": a window cannot show this file. Read it with a command, such as cat")
    end
    for _, said in ipairs(desk.said) do
      assert(said.kind ~= "snarf", "a window asked for the clipboard")
    end
  end)
end

--- Returns the lines of the log.
local function log(desk: Desk): {{string: Json.Value}}
  local out: mut {{string: Json.Value}} = {}
  for line in sh(desk, "cat /mnt/snarf/log"):gmatch("[^\n]+") do
    out[#out + 1] = assert(Json.decode_object(line))
  end
  return out
end

--- Does what a host does when the person copies or pastes in a window.
local function person(desk: Desk, how: string, forms: {string: string})
  local coded: mut {string: string} = {}
  for name, data in pairs(forms) do
    coded[name] = Codec.base64(data)
  end
  desk:write("page/copied", assert(Json.encode({ how = how, forms = coded })))
end

local function test_the_history()
  Desk.run(function(desk)
    is(sh(desk, "cat /mnt/snarf/log"), "")
    person(desk, "copy", { ["text/plain"] = "\n  heron\ntwo" })
    -- A paste of the newest copy adds nothing. A paste from another program does.
    person(desk, "paste", { ["text/plain"] = "\n  heron\ntwo", ["text/html"] = "<p>heron</p>" })
    person(desk, "paste", { ["text/plain"] = "wren", ["text/html"] = "<b>wren</b>" })
    sh(desk, "printf finch > /dev/snarf")
    local all = log(desk)
    assert(#all == 3, tostring(#all))
    for i, want in ipairs({ { "copy", "heron", "text/plain" }, { "paste", "wren", "text/html text/plain" }, { "program", "finch", "text/plain" } }) do
      local one = all[i]!
      local types: mut {string} = {}
      for _, name in ipairs(assert(Json.array_of(one["types"]))) do
        types[#types + 1] = assert(Json.string_of(name))
      end
      is(("%s %s %s"):format(tostring(one["how"]), tostring(one["text"]), table.concat(types, " ")), table.concat(want, " "))
    end
    local heron, wren = assert(Json.string_of(all[1]!["id"])), assert(Json.string_of(all[2]!["id"]))
    is(sh(desk, "cd /mnt/snarf/" .. wren .. "; ls . text; cat index text/html"), '.:\nall\nindex\ntext\n\ntext:\nhtml\nplain\n{"type":"text/html"}\n{"type":"text/plain"}\n<b>wren</b>')
    has(sh(desk, "echo x > /mnt/snarf/" .. wren .. "/text/html || echo refused"), "refused\n")
    -- An old copy becomes the current one, and the newest. It keeps its id.
    sh(desk, "cat /mnt/snarf/" .. wren .. "/all > /mnt/snarf/all")
    is(sh(desk, "cat /dev/snarf /mnt/snarf/text/html"), "wren<b>wren</b>")
    all = log(desk)
    assert(#all == 3 and all[3]!["id"] == wren and all[3]!["how"] == "program")
    -- A window shows the history.
    desk:line("home.md", "plumb /mnt/snarf/" .. heron .. "/text/plain")
    desk:text("/mnt/snarf/" .. heron .. "/text/plain", "  heron\ntwo")
    is(sh(desk, "rm -r /mnt/snarf/" .. heron .. " && ls /mnt/snarf | grep -c " .. heron), "0\n")
    has(sh(desk, "rm -r /mnt/snarf/text || echo refused"), "refused\n")
    assert(#log(desk) == 2)
    -- A pasted image is a file in a window and a copy.
    desk:write("page/drop", assert(Json.encode({ name = "shot.png", type = "image/png", data = Codec.base64("\137PNG\0") })))
    desk:window("shot.png")
    all = log(desk)
    assert(#all == 3 and all[3]!["text"] == nil and all[3]!["how"] == "paste", sh(desk, "cat /mnt/snarf/log"))
  end)
end

local function test_a_program_waits_for_the_next_copy()
  Desk.run(function(desk)
    desk:line("page", "sh -c 'head -n 1 /mnt/snarf/event > next.part; mv next.part next'")
    desk:wait("a copy that the program sees", function(): true?
      person(desk, "copy", { ["text/plain"] = "copy " .. tostring(desk.sent) })
      desk:settle()
      return if desk:file("next") ~= nil then true else nil end
    end)
    has(assert(desk:file("next")), '"text":"copy ')
  end)
end

local function test_a_broken_history_does_not_stop_a_copy()
  Desk.run(function(desk)
    sh(desk, "mkdir -p .local/share/cosmic; seq 1 2000 > .local/share/cosmic/snarf.db")
    is(sh(desk, "printf heron > /dev/snarf && cat /dev/snarf"), "heron")
    desk:wait("the reason", function(): true?
      return if desk:picture():find("the history of the clipboard cannot keep this copy", 1, true) ~= nil then true else nil end
    end)
  end)
end

local function test_a_paste_stays_for_a_day()
  Desk.run(function(desk)
    person(desk, "copy", { ["text/plain"] = "mine" })
    person(desk, "paste", { ["text/plain"] = "password" })
    -- What the person copied here stays a copy, also if it is pasted later.
    person(desk, "paste", { ["text/plain"] = "mine" })
    person(desk, "paste", { ["text/plain"] = "both" })
    person(desk, "copy", { ["text/plain"] = "both" })
    person(desk, "paste", { ["text/plain"] = "new" })
    local function texts(): string
      local out: mut {string} = {}
      for _, one in ipairs(log(desk)) do
        out[#out + 1] = tostring(one["how"]) .. " " .. tostring(one["text"])
      end
      return table.concat(out, ", ")
    end
    is(texts(), "paste password, copy mine, copy both, paste new")
    local path <const> = ".local/share/cosmic/snarf.db"
    local db = assert(Sqlite.open(desk.home .. "/" .. path, { writable = true, create = false }))
    assert(db:run("UPDATE copy SET at = at - ?1 WHERE digest <> (SELECT digest FROM copy ORDER BY n DESC LIMIT 1)", { 24 * 60 * 60 }))
    assert(db:close())
    is(texts(), "copy mine, copy both, paste new")
    assert(assert(desk:file(path)):find("password", 1, true) == nil, "the password is still in the file")
  end)
end
