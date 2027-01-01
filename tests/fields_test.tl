local Page = require("tests.page")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

local SOURCE <const> = [[# Run

```form
task: fix flakes
model: (x) opus ( ) haiku
keep: [ ]
```

[Go](<!echo "$task/$model/$keep">)
]]

--- What a person types and chooses in a form is in the text of the window, and in the line that a button runs. The field keeps the cursor.
local function test_a_form_in_a_text()
  Page.run({}, function(it: Page)
    it:put("f.md", SOURCE)
    it:line("home.md", "f.md")
    local FIELD <const> = "its.window('f.md').querySelector('.block input:not([type])')"
    it:is("the form", FIELD .. "?.value", "fix flakes")
    it:click(it:part("f.md", '.block input:not([type])'))
    it:press("End")
    it:type(" and more words")
    it:is("typed", "[" .. FIELD .. ".value, " .. FIELD .. " === document.activeElement]", { "fix flakes and more words", true })
    -- The program draws the form again after a change. A click at that moment is lost.
    it:is("drawn again", FIELD .. ".getAttribute('value')", "fix flakes and more words")
    it:click(it:part("f.md", ".pick", "haiku"))
    it:is("drawn again with haiku", "[...its.window('f.md').querySelectorAll('.pick input')].map(it => it.hasAttribute('checked'))", { false, true })
    -- There and back again, faster than the program draws.
    local opus, haiku = it:part("f.md", ".pick", "opus"), it:part("f.md", ".pick", "haiku")
    it:click(opus)
    it:click(haiku)
    it:is("the last choice counts", "[...its.window('f.md').querySelectorAll('.pick input')].map(it => [it.checked, it.hasAttribute('checked')])", { Json.array({ false, false }), Json.array({ true, true }) })
    it:click(it:part("f.md", '.block input[type=checkbox]'))
    it:is("chosen", "[...its.window('f.md').querySelectorAll('.block input[type]')].map(it => it.checked)", { false, true, true })
    it:click(it:part("f.md", '.block input:not([type])'))
    it:press("End")
    it:type("!")
    it:click(it:part("f.md", 'a', "Go"))
    it:text("+echo", "fix flakes and more words!/haiku/true")
    it:command("f.md", "Source")
    it:is("the text has it", "its.field('f.md').value", (SOURCE:gsub("flakes", "flakes and more words!"):gsub("%(x%) opus %( %)", "( ) opus (x)"):gsub("%[ %]", "[x]")))
  end)
end

--- The keys of the file `shortcuts.tl`, and a change of it that the page takes at once.
local function test_shortcuts()
  Page.run({}, function(it: Page)
    it:put("a.txt", "one\necho two-$((1+1))\n")
    it:line("home.md", "plumb a.txt")
    it:window("a.txt")
    local VALUE <const> = "its.field('a.txt').value"
    it:click(it:part("a.txt", 'textarea'))
    it:press("Control+End")
    it:type("x")
    it:is("Undo in the tag", "its.tag('a.txt').textContent.includes(' Undo ')", true)
    it:press("Control+z")
    it:is("Undo", VALUE, "one\necho two-$((1+1))\n")
    it:press("Meta+Shift+z")
    it:is("Redo", VALUE, "one\necho two-$((1+1))\nx")
    it:press("Meta+z")
    it:is("Undo with Cmd", VALUE, "one\necho two-$((1+1))\n")
    -- The selection of the undone change comes after its text.
    it:pause()
    it:js("its.field('a.txt').setSelectionRange(6, 6)")
    it:press("Control+Enter")
    it:text("+echo", "two-2\n")
    local PICKED <const> = "(it => [it.selectionStart, it.selectionEnd])(its.field('a.txt'))"
    it:js("(it => { it.focus(); it.setSelectionRange(1, 1); })(its.field('a.txt'))")
    it:press("Alt+ArrowUp")
    it:is("More", PICKED, { 0, 3 })
    it:press("Control+a")
    it:is("All", PICKED, { 0, 22 })
    it:js("() => { its.keyed = false; }")
    it:put("shortcuts.tl", 'local came = require("original.shortcuts") local a: T = { ...came,\n["Cmd+S"] = "Put", ["Alt+N"] = "New",\n["Ctrl+Shift+L"] = "echo hi-$((3+4))",\n}\nreturn a\n')
    it:is("the page has them", "its.keyed", true)
    -- After a file with an error, the last ones stay.
    it:put("shortcuts.tl", 'local came = require("original.shortcuts") local a: T = { ...came, foo = "Put",\n["a+b"] = "Put" }\nreturn a\n')
    it:text("+Errors", "shortcuts.tl:2:")
    it:click(it:part("a.txt", 'textarea'))
    it:press("Control+End")
    it:type("kept")
    it:is("Put can be used", "[...CSS.highlights.get('dim') ?? []].some(it => it.toString() === 'Put' && it.startContainer.data.startsWith('a.txt'))", false)
    it:press("Control+s")
    it:is("saved, so Put is pale", "[...CSS.highlights.get('dim') ?? []].some(it => it.toString() === 'Put' && it.startContainer.data.startsWith('a.txt'))", true)
    it:over("+echo")
    it:press("Control+Shift+L")
    it:text("+echo", "hi-7")
    local count = assert(Json.integer_of(it:get("its.all('.window').length")))
    it:press("Alt+n")
    it:is("New", "its.all('.window').length", count + 1)
  end)
end
