local Page = require("tests.page")
local Browser = require("cosmic.browser")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- Selects all, which is `wanted`.
local function all(it: Page, wanted: Json.Value)
  it:press("Control+a")
  it:is("what is selected", "getSelection().toString()", wanted)
end

--- First the side of the bar with the cursor, then the whole tag.
local function select_all_in_a_tag(it: Page)
  for _, name in ipairs({ "home.md", "column 1", "page" }) do
    it:js("name => its.put(name, 'echo a | cat')", name)
    local text = it:get("name => its.tag(name).textContent", name)
    local left = it:get("name => its.tag(name).textContent.split('|')[0].trimEnd()", name)
    all(it, "echo a | cat")
    all(it, text)
    all(it, text)
    it:js("name => its.cursor(name, 2)", name)
    all(it, left)
    it:press("ArrowRight")
    all(it, left)
    all(it, text)
  end
  it:js("its.put('home.md', '')")
  all(it, it:get("its.tag('home.md').textContent"))
  it:js("its.put('home.md', 'one two')")
  all(it, "one two")
  it:type("new")
  it:is("typing replaces one side", "its.after('home.md')", "new")
end

--- The cursor goes to the output of a line that the person typed in a tag, unless they have typed something since.
local function the_cursor_goes_to_the_output(it: Page)
  it:line("home.md", "echo hi")
  it:text("+echo", "hi")
  it:is("the cursor", "document.activeElement === its.field('+echo')", true)
  it:js("history.back()")
  it:is("one step back", "its.current()", "home.md")
  it:line("home.md", "seq 1 3000; sleep 0.2; seq 3001 6000")
  it:text("+seq", "6000")
  it:is("the end of a long output", "(it => document.activeElement === it && it.scrollTop > 1000 && it.scrollHeight - it.scrollTop - it.clientHeight < 3)(its.field('+seq'))", true)
  it:line("home.md", "while [ ! -e go ]; do sleep 0.05; done; echo late")
  it:type("touch go")
  it:press("Enter")
  it:text("+while", "late")
  it:pause()
  it:is("the person went on in the tag", "document.activeElement === its.tag('home.md')", true)
end

--- A click on a command leaves the cursor in the text. A drag from the command selects text of the tag.
local function a_click_on_a_command_keeps_the_cursor(it: Page)
  it:put("a.txt", "one two")
  it:line("page", "New a.txt")
  it:text("a.txt", "one two")
  -- A command that comes later would move the word that is clicked.
  it:is("the tag has all its commands", "['Undo', 'Put'].every(one => its.tag('a.txt').textContent.includes(one))", true)
  local AT <const> = "[document.activeElement === its.field('a.txt'), its.field('a.txt').selectionStart]"
  it:js("its.tag('a.txt').textContent.includes('Less') || (it => { it.textContent = it.textContent.replace('|', 'Less |'); it.dispatchEvent(new Event('input')); })(its.tag('a.txt'))")
  -- The program says which words of a tag are commands. Before that, a click on a new word puts the cursor there.
  it:is("the word is a command", "!!its.command('Less')", true)
  it:js("(it => { it.focus(); it.setSelectionRange(3, 3); })(its.field('a.txt'))")
  it:is("the cursor", AT, { true, 3 })
  it:still()
  it:is("the cursor rests", AT, { true, 3 })
  local function click(what: string, wanted: Json.Value)
    it:over_tag(it:at("() => its.opener(its.tag('a.txt').parentElement)"))
    it:click(it:at("() => its.word('a.txt', 'Less')"))
    it:still()
    it:is(what, AT, wanted)
  end
  click("the cursor stays", { true, 3 })
  it:click(it:part("home.md", ".tag"))
  it:is("the cursor is elsewhere", "its.current()", "home.md")
  click("from another window it goes to the text", { true, 3 })
  it:js("its.put('a.txt', 'three')")
  click("in the tag it stays too", { false, 3 })
  it:is("behind the words", "[its.after('a.txt'), document.activeElement === its.tag('a.txt')]", { "three", true })
  local from, to = it:at("() => its.word('a.txt', 'Undo')"), it:at("() => its.word('a.txt', 'three')")
  it:drag(from, to)
  it:is("a drag selects", "/^[ndo]+ .*\\| t?h?r?$/.test(getSelection().toString())", true)
end

--- A tag opens its commands for a mouse that rests on its name, and not for one that passes. A click after the bar is for the line, also if commands come there.
local function a_tag_at_rest(it: Page)
  local RESTS <const> = "its.tag('home.md').parentElement.matches('.rests')"
  it:js("document.activeElement.blur()")
  it:is("at rest", RESTS, true)
  local name, right = it:at("() => its.opener(its.tag('home.md').parentElement)"), it:at("() => its.middle(its.tag('home.md'))")
  assert(it.page:move(name.x, name.y))
  assert(it.page:move(right.x, right.y))
  it:pause()
  it:is("the mouse passed, and is right of the bar", RESTS, true)
  it:click(right)
  it:is("the cursor is after the bar", "[document.activeElement === its.tag('home.md'), getSelection().focusOffset === its.tag('home.md').textContent.length]", { true, true })
  it:type("echo hi")
  it:is("what the person types is there", "its.after('home.md')", "echo hi")
  it:js("() => { its.put('home.md', ''); document.activeElement.blur(); }")
  assert(it.page:move(name.x, name.y))
  it:is("the mouse rests on the name", RESTS, false)
  assert(it.page:move(right.x, right.y + 300))
  it:is("the mouse went away", RESTS, true)
end

--- On a Mac Ctrl+A goes to where the row begins, also in a line that wraps, Ctrl+E to its end, and Cmd+A takes all.
local function test_the_keys_of_a_mac()
  Page.run({}, function(it: Page)
    assert(it.page:send("Page.addScriptToEvaluateOnNewDocument", { source = "Object.defineProperty(navigator, 'platform', {get: () => 'MacIntel'})" }))
    it:go()
    local function place(): integer
      return assert(Json.integer_of(it:get("getSelection().focusOffset")))
    end
    it:js("its.put('home.md', 'cho hi')")
    it:press("Control+a")
    it:type("e")
    assert(it:get("its.after('home.md')") == "echo hi")
    it:press("Control+a", 2)
    assert(place() == 0)
    assert(it:get("getSelection().isCollapsed && !its.held('home.md')") == true)
    -- A tag that wraps.
    it:js("words => its.put('home.md', words)", ("word "):rep(60))
    local bar, whole = assert(Json.integer_of(it:get("its.tag('home.md').textContent.indexOf('| ') + 2"))), place()
    it:press("Control+a")
    local row = place()
    assert(row > bar and row < whole, tostring(row))
    it:press("Control+e")
    assert(place() > row)
    it:press("Control+a")
    assert(place() == row)
    it:press("Control+a")
    assert(place() == bar)
    it:press("Control+a")
    assert(place() == 0)
    -- A text that wraps.
    it:line("home.md", "+Plan")
    it:window("+Plan")
    it:js("words => { const it = its.field('+Plan'); it.focus(); it.value = words; it.dispatchEvent(new Event('input')); it.setSelectionRange(words.length, words.length); }", "one\n" .. ("word "):rep(80))
    it:press("Control+a", 2)
    local begins = assert(Json.integer_of(it:get("its.field('+Plan').selectionStart")))
    assert(begins > 4 and begins < 400, tostring(begins))
    it:press("Control+e")
    assert(assert(Json.integer_of(it:get("its.field('+Plan').selectionStart"))) >= 403)
    it:click(it:at("() => its.middle(its.words('home.md', 'This page'))"))
    it:press("Meta+a")
    it:is("all of the text", "its.held('home.md')?.length > 1000", true)
  end)
end

--- The box of `words` in the window `name`: its left and right end, and its middle.
local function ends(it: Page, name: string, words: string): (Browser.Point, Browser.Point)
  it:still()
  local box = assert(Json.object_of(it:get("(name, words) => its.box(its.words(name, words))", name, words)))
  local y = assert(Json.number_of(box["y"]))
  return { x = assert(Json.number_of(box["left"])) + 1, y = y }, { x = assert(Json.number_of(box["right"])), y = y }
end

local function a_selection_stays_in_one_window(it: Page)
  it:put("two.md", "# Two\n\nThe second text here.\n\nLast words.\n")
  it:line("home.md", "plumb two.md")
  it:is("the text", "!!its.words('two.md', 'Last')", true)
  local from = ends(it, "home.md", "This page shows")
  it:drag(from, { x = 300, y = 690 }, function()
    local seen = assert(Json.string_of(it:get("getSelection().toString()")))
    assert(seen:find("This page shows", 1, true) ~= nil and seen:find("second text", 1, true) == nil, seen)
  end)
  it:is("the window of the selection", "[!!its.held('home.md'), !!its.held('two.md'), document.activeElement.className]", { true, false, "body" })
  -- A comment on a part of a line, which a copy has, too.
  local first, last = ends(it, "two.md", "second text")
  it:drag(first, last)
  it:is("the selection", "its.held('two.md')", "second text")
  it:js("addEventListener('copy', event => { globalThis.copied = event.clipboardData.getData('text/plain') || getSelection().toString(); }, {once: true})")
  -- The keys of a copy differ between machines.
  it:js("document.execCommand('copy')")
  it:is("the copy", "globalThis.copied", "second text")
  it:press("Control+Alt+m")
  it:is("the cursor is in a comment", "document.activeElement.className", "draft")
  it:type("why second")
  it:press("Enter")
  it:is("the comment", "its.window('two.md').querySelector('.remark')?.title", "you: why second")
  -- All, a word, a paragraph, and more with Shift.
  it:click(it:at("() => its.middle(its.words('two.md', 'Last'))"))
  it:press("Control+a")
  it:is("all", "its.held('two.md')?.replace(/\\s+/g, ' ')", "TwoThe second text here.Last words.")
  local word = it:at("() => its.middle(its.words('two.md', 'second'))")
  it:click(word)
  it:is("nothing", "its.held('two.md')", Json.null)
  it:click(word, { count = 2 })
  it:is("a word", "its.held('two.md')", "second")
  -- A program reads what the person has selected, also if they did nothing with it yet.
  assert(it:sh("cat " .. it:files("two.md") .. "/rdsel") == "second")
  it:click(it:at("() => its.middle(its.words('two.md', 'here'))"), nil, { "Shift" })
  it:is("more", "its.held('two.md')?.startsWith('second text h')", true)
  it:click(word, { count = 3 })
  it:is("a paragraph", "its.held('two.md')", "The second text here.")
end

--- A click with Option runs the word, and with Shift too, it follows the word. On a selection it runs that, and after a drag the words of the drag.
local function option_click_runs(it: Page)
  it:put("a.md", "# T\n\nRun `pwd`, or say hello there. Then whoami. See [home](home.md).\n")
  it:put("a.txt", "uname\nseq 3 5\n")
  it:line("home.md", "a.md")
  it:is("the text", "!!its.words('a.md', 'pwd')", true)
  local function spot(word: string): Browser.Point
    return it:at("word => its.middle(its.words('a.md', word))", word)
  end
  it:click(spot("pwd"), nil, { "Alt" })
  it:window("+pwd")
  it:click(spot("whoami"), { count = 2 })
  it:is("selected", "its.held('a.md')", "whoami")
  it:click(spot("whoami"), nil, { "Alt" })
  it:window("+whoami")
  it:click(spot("home"), nil, { "Alt", "Shift" })
  it:is("it follows the word", "its.current()", "home.md")
  it:line("home.md", "a.txt")
  it:text("a.txt", "uname")
  local LINE <const> = [[(x, line) => { const it = its.field('a.txt'), box = it.getBoundingClientRect(), how = getComputedStyle(it);
    return {x: box.x + parseFloat(how.paddingLeft) + x, y: box.y + parseFloat(how.paddingTop) + parseFloat(how.lineHeight) * (line + 0.5)}; }]]
  it:click(it:at(LINE, 12, 0), nil, { "Alt" })
  it:window("+uname")
  local from, to = it:at(LINE, 1, 1), it:at(LINE, 200, 1)
  assert(it.page:key_down("Alt"))
  it:drag(from, to)
  assert(it.page:key_up("Alt"))
  it:text("+seq", "3\n4\n5")
  it:put("b.txt", "first\n\nhome.md\n")
  it:line("home.md", "b.txt")
  it:text("b.txt", "first")
  it:is("the current window", "its.current()", "b.txt")
  it:click(it:at(LINE:gsub("a%.txt", "b.txt"), 12, 2), nil, { "Alt", "Shift" })
  it:is("it follows the word under the mouse", "its.current()", "home.md")
end

--- While the button that selects is down, Option cuts and Cmd pastes.
local function test_cut_and_paste_with_the_button_down()
  Page.run({}, function(it: Page)
    local about = assert(it.page:send("Target.getTargetInfo"))
    local context = assert(Json.object_of(about["targetInfo"]))["browserContextId"]!
    assert(it.page:send("Browser.grantPermissions", { browserContextId = context, permissions = { "clipboardReadWrite", "clipboardSanitizedWrite" } }))
    it:put("a.txt", "one two\nthree\n")
    it:put("a.md", "# T\n\nRendered words.\n")
    it:line("home.md", "a.txt")
    it:text("a.txt", "three")
    local VALUE <const> = "its.field('a.txt').value"
    local PICKED <const> = "(it => it.value.slice(it.selectionStart, it.selectionEnd))(its.field('a.txt'))"
    local LINE <const> = [[(x, line) => { const it = its.field('a.txt'), box = it.getBoundingClientRect(), how = getComputedStyle(it);
      return {x: box.x + parseFloat(how.paddingLeft) + x, y: box.y + parseFloat(how.paddingTop) + parseFloat(how.lineHeight) * (line + 0.5)}; }]]
    -- The page is that of a machine that is no Mac, where Ctrl is Cmd.
    local from, to = it:at(LINE, 0, 0), it:at(LINE, 400, 0)
    it:drag(from, to, function()
      it:press("Alt")
      it:is("cut", VALUE, "\nthree\n")
      assert(it.page:move(to.x - 50, to.y + 20, 2))
    end)
    it:is("the cursor stays", "its.field('a.txt').selectionEnd", 0)
    it:is("the program has the text", "its.tag('a.txt').textContent.includes('Undo')", true)
    it:drag(it:at(LINE, 0, 1), it:at(LINE, 400, 1), function()
      it:press("Control")
      it:is("paste", VALUE, "\none two\n")
    end)
    it:is("the pasted text is selected", PICKED, "one two")
    -- Both, one after the other, copy. A press on the selection itself would move its text, so a click removes it first.
    it:click(it:at(LINE, 300, 1))
    it:drag(it:at(LINE, 0, 1), it:at(LINE, 400, 1), function()
      it:press("Alt")
      it:is("cut", VALUE, "\n\n")
      -- The mouse moves before the next key.
      assert(it.page:move(from.x, from.y, 2))
      it:press("Control")
      it:is("back again", VALUE, "\none two\n")
    end)
    -- Two clicks select a word, and the program answers with it.
    local word = it:at(LINE, 8, 1)
    it:click(word)
    assert(it.page:send("Input.dispatchMouseEvent", { type = "mousePressed", x = word.x, y = word.y, button = "left", buttons = 1, clickCount = 2 }))
    it:is("a word", PICKED, "one")
    it:press("Alt")
    it:is("cut", VALUE, "\n two\n")
    assert(it.page:send("Input.dispatchMouseEvent", { type = "mouseReleased", x = word.x, y = word.y, button = "left", buttons = 0, clickCount = 2 }))
    it:pause()
    it:is("nothing is selected", PICKED, "")
    -- A key without the button changes nothing.
    it:press("Alt")
    it:press("Control")
    it:pause()
    it:is("the text stays", VALUE, "\n two\n")
    -- A press on the handle leaves the cursor in the text, but the keys are not for it.
    it:js("its.field('a.txt').setSelectionRange(1, 5)")
    it:drag(it:at("() => { const {x, y, width, height} = its.window('a.txt').querySelector('.handle').getBoundingClientRect(); return {x: x + width / 2, y: y + height / 2}; }"), it:at(LINE, 100, 3), function()
      it:press("Alt")
      it:pause()
      it:is("the text stays", VALUE, "\n two\n")
    end)
    it:line("home.md", "a.md")
    it:is("the rendered text", "!!its.words('a.md', 'words')", true)
    it:drag(it:at("() => { const {left, y} = its.box(its.words('a.md', 'Rendered')); return {x: left + 1, y}; }"), it:at("() => { const {right, y} = its.box(its.words('a.md', 'Rendered')); return {x: right, y}; }"), function()
      it:press("Alt")
      it:is("a copy", "await navigator.clipboard.readText()", "Rendered")
    end)
    it:is("the text is whole", "!!its.words('a.md', 'Rendered words.')", true)
  end)
end

--- A selection in a rendered text is the same words in the source, also if the text has them several times.
local function the_source_of_a_selection(it: Page)
  local TEXT <const> = "See [one](two.md) two.\n\n- two\n- `two`\n\n| two |\n|---|\n| two |\n"
  it:put("a.md", TEXT)
  it:line("home.md", "a.md")
  it:is("the text", "!!its.words('a.md', 'two')", true)
  local from = 1
  for n = 1, 5 do
    -- The first one in the source is the address of a link.
    if n == 1 then from = assert(TEXT:find("two", 1, true)) + 1 end
    from = assert(TEXT:find("two", from, true)) + 1
    it:js([[n => { const walk = document.createTreeWalker(its.window('a.md').querySelector('.body'), NodeFilter.SHOW_TEXT); let k = 0;
      for (let node; (node = walk.nextNode());) { const at = node.data.indexOf('two'); if (at < 0 || ++k < n) continue; const range = new Range(); range.setStart(node, at); range.setEnd(node, at + 3); getSelection().removeAllRanges(); getSelection().addRange(range); return; } }]], n)
    it:is("the words", "its.held('a.md')", "two")
    it:command("a.md", "Source")
    it:is("their place " .. tostring(n), "(it => it && it.checkVisibility({visibilityProperty: true}) && [it.selectionStart, it.selectionEnd])(its.field('a.md'))", { from - 2, from + 1 })
    if n == 5 then assert(it:sh("cat " .. it:files("a.md") .. "/rdsel") == "two") end
    it:command("a.md", "View")
    it:is("the rendered text again", "its.window('a.md').querySelector('.body').hidden", false)
  end
end

--- The colored text below the field of a source stays at the same place as the field, and the browser's own find skips it.
local function the_colored_text_follows_the_field(it: Page)
  it:sh("i=0; while [ $i -lt 200 ]; do i=$((i+1)); echo \"The line $i.\"; echo; done > long.md; plumb long.md")
  it:command("long.md", "Source")
  it:is("the field", "!!its.window('long.md').querySelector('.colored .typed')", true)
  it:is("the find of the browser", "(getSelection().removeAllRanges(), [find('The line 3.', false, false, true), its.window('long.md').querySelector('.under').contains(getSelection().anchorNode)])", { true, false })
  local TOPS <const> = "['.typed', '.under'].map(it => its.window('long.md').querySelector(it).scrollTop)"
  it:js("its.window('long.md').querySelector('.under').scrollTop = 1234")
  it:is("the field", TOPS, { 1234, 1234 })
  it:js("its.window('long.md').querySelector('.typed').scrollTop = 300")
  it:is("the colored text", TOPS, { 300, 300 })
end

--- A selection over a table has no gaps between its cells. A part of a cell is only as wide as its words.
local function a_selection_over_a_table(it: Page)
  it:line("home.md", "printf 'Some `code here` first.\\n\\n| what | count |\\n|---|--:|\\n| `render` span | 63 |\\n| none |  |\\n\\nThe end.\\n' > p.md; plumb p.md")
  it:window("p.md")
  it:is("a table", "!!its.window('p.md').querySelector('td')", true)
  local PICKED <const> = "[...its.window('p.md').querySelectorAll('.picked')].map(it => it.textContent)"
  it:js("() => { const body = its.window('p.md').querySelector('.body'); body.focus(); getSelection().selectAllChildren(body); }")
  it:is("all cells and all code", PICKED, { "code here", "what", "count", "render span", "render", "63", "none", "" })
  it:js("() => { its.window('p.md').querySelector('table').mine = true; }")
  it:line("home.md", "printf 'Some `code here` first.\\n\\n| what | count |\\n|---|--:|\\n| `render` span | 63 |\\n| none |  |\\n\\nThe end. More.\\n' > " .. it:files("p.md") .. "/body")
  it:is("a longer text keeps the table", "[/More/.test(its.window('p.md').textContent), its.window('p.md').querySelector('table').mine]", { true, true })
  it:js("() => { const range = its.words('p.md', 'span'); getSelection().removeAllRanges(); getSelection().addRange(range); }")
  it:is("a word of a cell", "[its.held('p.md'), " .. PICKED .. ".length]", { "span", 0 })
end

--- Tab completes a word in a tag, and the cursor is then at its end.
local function tab_in_a_tag(it: Page)
  it:sh("mkdir d; touch d/plan.md d/plane.md")
  local AT <const> = "(() => { const {focusNode, focusOffset} = getSelection(); return its.tag('home.md').contains(focusNode) && its.tag('home.md').textContent.split('| ')[1] + (focusOffset === focusNode.length ? '' : ` ${focusOffset}`); })()"
  it:js("its.put('home.md', 'cat d/p')")
  it:press("Tab")
  it:is("what both have", AT, "cat d/plan")
  it:press("Tab")
  it:is("the first", AT, "cat d/plan.md")
  it:press("Escape")
  it:is("Escape brings back the word", AT, "cat d/p")
  it:press("Tab")
  it:is("again", AT, "cat d/plan")
  it:click(it:part("home.md", ".status a", "plane.md"))
  it:is("a press on a match", AT, "cat d/plane.md ")
  it:is("the list is gone", "!!its.window('home.md').querySelector('.status a[href^=\"!Complete\"]')", false)
  it:press("Shift+Tab")
  it:is("without a completion, Shift+Tab leaves the tag", "document.activeElement === its.tag('home.md')", false)
end

local function test_selections()
  Page.run({}, function(it: Page)
    it:step("a tag at rest", a_tag_at_rest)
    it:step("select all in a tag", select_all_in_a_tag)
    it:step("tab in a tag", tab_in_a_tag)
    it:step("the cursor goes to the output", the_cursor_goes_to_the_output)
    it:step("a click on a command keeps the cursor", a_click_on_a_command_keeps_the_cursor)
    it:step("a selection stays in one window", a_selection_stays_in_one_window)
  end)
end

local function test_selected_words()
  Page.run({}, function(it: Page)
    it:step("option click runs", option_click_runs)
    it:step("the source of a selection", the_source_of_a_selection)
    it:step("the colored text follows the field", the_colored_text_follows_the_field)
    it:step("a selection over a table", a_selection_over_a_table)
  end)
end
