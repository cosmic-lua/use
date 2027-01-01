--- The stored state of the windows.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Returns the name of the file with the stored text of the window `id`, if there is one.
local function file_of(desk: Desk, id: string): string?
  local record, _ = Fs.read(desk.home .. "/.windows/" .. id .. ".json")
  return if record ~= nil then Json.string_of(assert(Json.decode_object(record))["text"]) else nil end
end

--- Waits until the text of the window `id` is stored, and returns the name of its file.
local function stored(desk: Desk, id: string, text: string): string
  return desk:wait("the stored text", function(): string?
    local name = file_of(desk, id)
    local now, _ = Fs.read(desk.home .. "/.windows/" .. (name or ""))
    return if now == text then name else nil end
  end)
end

local function test_output_adds_to_the_stored_text()
  Desk.run(function(desk)
    desk:line("home.md", "seq 1 9000; while ! test -e go; do sleep 0.05; done; echo more")
    local window = desk:text("+seq", "9000\n")
    local body = window.body
    local first = stored(desk, window.id, body)
    desk:put("go", "")
    desk:text("+seq", "more\n")
    assert(stored(desk, window.id, body .. "more\n") == first, "the text is written again as a whole")
    -- A text that is as long as before, or shorter, gets another file.
    local shorter = body:sub(1, -6)
    desk:write(window.id .. "/body", shorter)
    assert(stored(desk, window.id, shorter) ~= first)
    desk:write(window.id .. "/body", body .. "more\n")
    local last = stored(desk, window.id, body .. "more\n")
    local again = Desk.again(desk)
    assert(again:text("+seq", "more\n").body == body .. "more\n")
    again:write(window.id .. "/body", body .. "more\nand more\n")
    assert(stored(again, window.id, body .. "more\nand more\n") == last, "a new start writes the text again")
    again:press("+seq", "Del")
    again:wait("the end of the files", function(): true?
      for _, name in ipairs(assert(Fs.list(desk.home .. "/.windows"))) do
        if name:find(window.id, 1, true) ~= nil then return nil end
      end
      return true
    end)
    again:close()
    again:close()
  end)
end

--- The disk of an app lets other tasks run while it waits for another program. The list of a store then still has the windows of one moment.
local function test_a_store_has_all_windows()
  local WRITES <const> = "  local ok, why = Fs.write(FOLDER .. \"/\" .. name, text, 0x180)\n"
  local text = assert(Fs.read("lib/kept.tl"))
  local at = assert(text:find(WRITES, 1, true))
  -- A store waits while there is a file `hold`, and each list of windows goes to a file too.
  local slow = text:sub(1, at - 1) .. [[
  if Fs.stat(Own.HOME .. "/hold") ~= nil then assert(Fs.write(Own.HOME .. "/waits", "")) end
  while Fs.stat(Own.HOME .. "/hold") ~= nil do assert(require("cosmic.clock").sleep(1000000)) end
  if name == "page.json" and Fs.stat(Own.HOME .. "/page.json") == nil then assert(Fs.write(Own.HOME .. "/page.json", text)) end
]] .. text:sub(at)
  Desk.run(function(desk)
    for n = 1, 6 do
      desk:line("page", "New a" .. tostring(n))
      desk:window("a" .. tostring(n))
    end
    desk:close()
    assert(Fs.remove(desk.home .. "/page.json"))
    desk:put("hold", "")
    -- The first store of a start writes each window.
    local again = Desk.again(desk)
    again:line("page", "New b0")
    again:wait("a store", function(): true?
      return if again:file("waits") ~= nil then true else nil end
    end)
    for n = 1, 30 do
      again:line("page", "New b" .. tostring(n))
    end
    local late = again:window("b30").id
    assert(Fs.remove(desk.home .. "/hold"))
    local page = again:wait("the list of the windows", function(): string?
      return again:file("page.json")
    end)
    local state = assert(Json.decode_object(page))
    local listed: mut {string} = {}
    for _, id in ipairs(assert(Json.array_of(state["parts"]))) do
      listed[#listed + 1] = assert(Json.string_of(id))
    end
    -- The layout has the same windows and columns, as text in the text.
    local placed: mut {string} = {}
    for id in assert(Json.string_of(state["layout"])):gmatch('"id":"(%w+)"') do
      placed[#placed + 1] = id
    end
    table.sort(listed)
    table.sort(placed)
    assert(#listed > 6 and table.concat(listed, " ") == table.concat(placed, " "), page)
    assert(page:find(late, 1, true) == nil, page)
    again:close()
  end, { files = { ["lib/kept.tl"] = slow } })
end

--- What a version before the folder `.windows` stored: a window of output in a column.
local BEFORE <const> = [[{"began":"with Draw","tag":"Back Newcol Tidy | ","layout":"[{\"id\":\"aaaaa\",\"size\":1,\"windows\":[{\"id\":\"bbbbb\",\"size\":1}]}]",
"parts":[{"id":"aaaaa","column":true,"tag":"New | ","size":1,"body":""},{"id":"bbbbb","tag":"+echo Del | ","size":1,"ran":"echo stays","body":"stays\n"}]}]]

local function test_a_state_in_one_file_comes_back()
  Desk.run(function(desk)
    assert(desk:text("+echo", "stays\n").id == "bbbbb")
    desk:line("+echo", "echo more")
    stored(desk, desk:text("+echo", "more\n").id, "more\n")
    desk:wait("the end of the old file", function(): true?
      return if Fs.stat(desk.home .. "/.windows.json") == nil then true else nil end
    end)
  end, { files = { [".windows.json"] = BEFORE } })
end

--- `Talk` was a word of the tag, or one that the host lacked. It is neither any more. `List` left the tag later.
local function test_an_older_tag_loses_talk_and_list()
  for _, before in ipairs({ [["tag":"Back Newcol Tidy List Map Talk Draw | "]], [["lacking":["Talk"],"tag":"Back Newcol Tidy List Map Draw | "]] }) do
    Desk.run(function(desk)
      assert(desk.page_tag == "Back Newcol Tidy Map Draw | ", desk.page_tag)
    end, { files = { [".windows/page.json"] = [[{"began":"with Draw",]] .. before .. [[,"layout":"[{\"id\":\"aaaaa\",\"size\":1,\"windows\":[]}]","parts":["aaaaa"]}]],
      [".windows/aaaaa.json"] = [[{"id":"aaaaa","column":true,"tag":"New | ","size":1}]] } })
  end
end

local function test_what_counts_in_a_text_must_fit_it()
  -- The program was stopped after it had stored a longer text and before the record.
  local page = [[{"began":"with Draw","tag":"Back Newcol Tidy | ","layout":"[{\"id\":\"aaaaa\",\"size\":1,\"windows\":[{\"id\":\"bbbbb\",\"size\":1}]}]","parts":["aaaaa","bbbbb"]}]]
  Desk.run(function(desk)
    local window = desk:text("a.txt", "one two three\n")
    desk:press("a.txt", "Undo")
    assert(desk:text("a.txt", "one two three\n").id == window.id, desk:picture())
  end, { files = { [".windows/page.json"] = page, [".windows/aaaaa.json"] = [[{"id":"aaaaa","column":true,"tag":"New | ","size":1}]], [".windows/b.text"] = "one two three\n",
    [".windows/bbbbb.json"] = [[{"id":"bbbbb","tag":"a.txt Del Put Undo | ","size":1,"changed":true,"text":"b.text","counts_in":8,"steps":[{"at":4,"was":"","now":" two"}]}]] } })
end

local function test_a_refused_state_stays_in_its_folder()
  Desk.run(function(desk)
    desk:drawn("home.md", "<h1>use</h1>")
    assert(assert(Fs.read(desk.home .. "/.windows.old/page.json")) == "{}")
    assert(assert(Fs.read(desk.home .. "/.windows.old/a.text")) == "mine")
  end, { files = { [".windows/page.json"] = "{}", [".windows/a.text"] = "mine" } })
end
