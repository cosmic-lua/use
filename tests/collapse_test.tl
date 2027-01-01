local Codec = require("cosmic.codec")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 180, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

local TEXT <const> = "# Plan\n\nBegin.\n\n## One\n\nfirst words\n\n### Deep\n\ndeep words\n\n## Two\n\nsecond `code`\n\n## Three\n\nlast words\n"

--- Returns the text of the window `name`, with what is collapsed.
local function whole(it: Page, name: string): string
  return assert(Codec.unbase64(it:sh("cat " .. it:files(name) .. "/body | base64 -w0")))
end

--- Checks the text of the window `name`, with what is collapsed.
local function has(it: Page, what: string, name: string, wanted: string)
  local is = whole(it, name)
  assert(is == wanted, what .. ": " .. is .. "\nwanted: " .. wanted)
end

--- Waits until the source in the window `name` shows `wanted`.
local function shows(it: Page, what: string, name: string, wanted: string)
  it:is(what, "its.field('" .. name .. "')?.value", wanted)
end

--- Writes `text` to the file `name` and shows its source.
local function open(it: Page, name: string, text: string)
  it:put(name, text)
  it:line("home.md", "plumb " .. name)
  it:is(name, "its.text('" .. name .. "')?.length > 0", true)
  it:still()
  it:command(name, "Source")
  it:is("the source of " .. name, "its.window('" .. name .. "').querySelectorAll('.sign').length > 0", true)
end

--- Clicks on the sign at the heading `n` of the source, from 1.
local function sign(it: Page, name: string, n: integer, held?: {string})
  it:click(it:at("(name, n) => its.middle(its.window(name).querySelectorAll('.sign')[n - 1])", name, n), nil, held)
end

--- Selects the text of the source from `from` to before `to`, both from 0.
local function mark(it: Page, name: string, from: integer, to: integer)
  it:js("(name, from, to) => { const it = its.field(name); it.focus(); it.setSelectionRange(from, to); it.dispatchEvent(new Event('select')); }", name, from, to)
end

--- Selects `words` in the source.
local function mark_words(it: Page, name: string, words: string)
  it:js("(name, words) => { const it = its.field(name), at = it.value.indexOf(words); it.focus(); it.setSelectionRange(at, at + words.length); it.dispatchEvent(new Event('select')); }", name, words)
end

--- The place of the sign after the words of the section `words` of a rendered text.
local BESIDE <const> = "(name, title) => { const words = new Range(); words.selectNodeContents([...its.window(name).querySelectorAll('h2')].find(it => it.textContent === title)); const {right, top} = words.getBoundingClientRect(); return {x: right + 14, y: top + 10}; }"

--- What the page does with the sections of static/home/tests/sections_test.tl: it hides them, shows a sign at each heading, and opens them for a search.
local function test_sections_collapse()
  Page.run({}, function(it: Page)
    it:put("p.md", TEXT)
    it:line("home.md", "plumb p.md")
    it:is("p.md", "its.all('h2').length > 2 && !!its.window('p.md')?.querySelector('h2')", true)
    local LINES <const> = "its.window('p.md').querySelector('.body').innerText.split('\\n').filter(Boolean)"
    it:click(it:at(BESIDE, "p.md", "One"))
    it:is("with the sections in it", LINES, { "Plan", "Begin.", "One", "Two", "second code", "Three", "last words" })
    it:reload()
    it:is("it stays so after a reload", LINES, { "Plan", "Begin.", "One", "Two", "second code", "Three", "last words" })
    -- With Option, a press on the sign is for all sections of the level, and runs no word of the heading.
    local windows = it:get("its.all('.window').length")
    it:click(it:at(BESIDE, "p.md", "Two"), nil, { "Alt" })
    it:is("all are collapsed", LINES, { "Plan", "Begin.", "One", "Two", "Three" })
    it:click(it:at(BESIDE, "p.md", "Two"), nil, { "Alt" })
    it:is("all are open", LINES .. ".length > 7", true)
    it:click(it:at(BESIDE, "p.md", "One"))
    it:pause()
    it:is("no word ran", "its.all('.window').length", windows)
    it:command("p.md", "Source")
    local short <const> = TEXT:sub(1, TEXT:find("## One", 1, true)! + 5) .. TEXT:sub((TEXT:find("\n## Two", 1, true)!))
    shows(it, "in the source too", "p.md", short)
    it:is("the source", "document.activeElement !== null && its.field('p.md').checkVisibility()", true)
    it:click(it:at("() => { const it = its.field('p.md'), {x, y} = it.getBoundingClientRect(), how = getComputedStyle(it); return {x: x + parseFloat(how.paddingLeft) + 12, y: y + parseFloat(how.paddingTop) + parseFloat(how.lineHeight) * 2.5}; }"), nil, { "Alt" })
    it:window("+Begin")
    has(it, "the text has all of it", "p.md", TEXT)
    it:is("a sign for each heading, at its line", "(it => { const {top} = it.querySelector('.plain').getBoundingClientRect(); return [...it.querySelectorAll('.sign')].map(one => Math.round((one.getBoundingClientRect().top - top - 14) / 19.6)); })(its.window('p.md'))", { 0, 4, 5, 9 })
    -- A search opens the section of its match.
    mark(it, "p.md", 0, 0)
    it:line("p.md", "Look deep words")
    it:is("a search opens the section", "its.field('p.md').value.includes('deep words')", true)
  end)
end

--- What a person types, selects and copies around a collapsed section of the source.
local function test_the_source_around_a_collapsed_section()
  Page.run({}, function(it: Page)
    open(it, "p.md", TEXT)
    local short <const> = TEXT:sub(1, TEXT:find("## One", 1, true)! + 5) .. TEXT:sub((TEXT:find("\n## Two", 1, true)!))
    sign(it, "p.md", 2)
    shows(it, "collapsed by its sign", "p.md", short)
    mark_words(it, "p.md", "second")
    it:type("other")
    shows(it, "typed below it", "p.md", (short:gsub("second", "other")))
    has(it, "typed below it", "p.md", (TEXT:gsub("second", "other")))
    local at = short:find("## One", 1, true)! + 5
    mark(it, "p.md", at, at)
    it:type(" more")
    shows(it, "typed in its heading", "p.md", (short:gsub("second", "other"):gsub("One", "One more")))
    local now <const> = (TEXT:gsub("second", "other"):gsub("One", "One more"))
    has(it, "typed in its heading", "p.md", now)
    -- What a person selects has its position in the whole text.
    mark_words(it, "p.md", "last")
    it:press("Control+Alt+m")
    it:is("the tag asks for a comment", "its.window('p.md').matches('.asking')", true)
    it:type("why last")
    it:press("Enter")
    it:is("the comment", "its.window('p.md').querySelector('.remark')?.title", "why last")
    -- An open comment has lines of its own in the field.
    it:click(it:part("p.md", ".remark"))
    it:is("folded", "its.window('p.md').querySelector('.remark').textContent", "▸1")
    it:js("its.field('p.md').focus()")
    -- A copy over the section has its text.
    mark(it, "p.md", 0, #short + 4)
    it:is("a copy has all", "(it => { const data = new DataTransfer(); it.dispatchEvent(new ClipboardEvent('copy', {clipboardData: data, cancelable: true})); return data.getData('text/plain'); })(its.field('p.md'))", now)
    it:is("a drag over it does not begin", "its.field('p.md').dispatchEvent(new DragEvent('dragstart', {cancelable: true, bubbles: true}))", false)
    -- A line break at the end of the heading opens the section, so that nothing disappears.
    mark(it, "p.md", at + 5, at + 5)
    it:press("Enter")
    shows(it, "Enter opens it", "p.md", (now:gsub("One more", "One more\n")))
    sign(it, "p.md", 2, { "Alt" })
    shows(it, "Option: all of the level", "p.md", "# Plan\n\nBegin.\n\n## One more\n## Two\n## Three\n")
  end)
end

--- A last section without a line break after it.
local function test_the_last_section_of_a_text()
  Page.run({}, function(it: Page)
    local LAST <const> = "# A\nz\n## B\nlast"
    local function last(name: string)
      open(it, name, LAST)
      sign(it, name, 2)
      shows(it, "collapsed", name, "# A\nz\n## B")
    end
    last("a.md")
    mark(it, "a.md", 9, 10)
    it:type("C")
    shows(it, "another word", "a.md", "# A\nz\n## C")
    has(it, "another word keeps the section", "a.md", "# A\nz\n## C\nlast")
    mark(it, "a.md", 9, 10)
    it:press("Backspace")
    has(it, "and so does Backspace", "a.md", "# A\nz\n## \nlast")
    last("b.md")
    mark(it, "b.md", 10, 10)
    -- An input method shows its words before they are final.
    for _, words in ipairs({ "k", "ka" }) do
      assert(it.page:send("Input.imeSetComposition", { text = words, selectionStart = #words, selectionEnd = #words }))
    end
    it:is("the words of an input method are visible", "its.window('b.md').querySelector('.under').textContent", "# A\nz\n## Bka")
    assert(it.page:send("Input.insertText", { text = "か" }))
    shows(it, "its final words", "b.md", "# A\nz\n## Bか")
    has(it, "its final words", "b.md", "# A\nz\n## Bか\nlast")
    last("c.md")
    sign(it, "c.md", 1)
    shows(it, "all collapsed", "c.md", "# A")
    mark(it, "c.md", 0, 3)
    it:press("Backspace")
    shows(it, "a deletion over all", "c.md", "")
    has(it, "takes the sections too", "c.md", "")
  end)
end

--- The positions in a text with the line breaks of Windows differ from those of its field.
local function test_line_breaks_of_windows()
  Page.run({}, function(it: Page)
    it:put("r.txt", "one\r\ntwo\r\nthree")
    it:line("home.md", "plumb r.txt")
    it:is("the text", "its.field('r.txt')?.value", "one\ntwo\nthree")
    it:still()
    mark(it, "r.txt", 8, 8)
    it:type("X")
    shows(it, "typed", "r.txt", "one\ntwo\nXthree")
    has(it, "typed", "r.txt", "one\ntwo\nXthree")
    -- In such a source nothing is collapsed, also if a section of the rendered text is.
    it:put("a.md", "# A\r\nx\r\n## B\r\nlast")
    it:line("home.md", "plumb a.md")
    it:is("a.md", "!!its.window('a.md')?.querySelector('h2')", true)
    it:click(it:at(BESIDE, "a.md", "B"))
    it:is("collapsed", "its.window('a.md').querySelector('.body').innerText.includes('last')", false)
    it:command("a.md", "Source")
    shows(it, "the source", "a.md", "# A\nx\n## B\nlast")
    mark(it, "a.md", 11, 11)
    it:type("X")
    shows(it, "typed below", "a.md", "# A\nx\n## B\nXlast")
    has(it, "typed below", "a.md", "# A\nx\n## B\nXlast")
  end)
end

--- A section that opens in the rendered text has its colors in the source too.
local function test_a_section_that_opened_has_its_colors()
  Page.run({}, function(it: Page)
    open(it, "c.md", TEXT)
    local COLORED <const> = "[...CSS.highlights.values()].flatMap(one => [...one]).map(String).filter(one => one.includes('code') && one.length < 9).length"
    it:is("the colors", COLORED, 1)
    sign(it, "c.md", 4)
    it:is("the closed section", "its.field('c.md').value.includes('second')", false)
    it:command("c.md", "View")
    it:is("the rendered text", "its.window('c.md').querySelector('.body').hidden", false)
    it:click(it:at(BESIDE, "c.md", "Two"))
    it:is("the open section", "its.window('c.md').querySelector('.body').innerText.includes('second')", true)
    it:command("c.md", "Source")
    it:is("the source", "its.field('c.md')?.value.includes('second')", true)
    it:is("the colors of the section", COLORED, 1)
  end)
end
