local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The sign of the comment on `words`: whether it is at the right of the end of its line, and its text.
local SIGN <const> = "(name => { const it = its.window(name), at = it.querySelector('.remark'), box = at?.getBoundingClientRect(); return at ? at.textContent : 'none'; })"
--- The texts in the groups that are open.
local GROUPS <const> = "[...document.querySelectorAll('.group:not([hidden])')].map(one => [...one.querySelectorAll('.said')].map(one => one.querySelector('b').textContent + ': ' + one.querySelector('.text').textContent.trim()).join('; ')).join(' | ')"
--- Whether the only open group on `name` is between two words of the text, and covers neither of them.
local BETWEEN <const> = "((name, above, below) => { const it = its.window(name), {top, bottom} = it.querySelector('.group:not([hidden])').getBoundingClientRect(), a = its.words(name, above).getBoundingClientRect(), b = its.words(name, below).getBoundingClientRect(); return a.bottom <= top && top - a.bottom < 24 && bottom <= b.top && b.top - bottom < 40; })"
--- The cursor in the source of `s.md`, as the text before it in its line, and after it.
local CURSOR <const> = "(() => { const {value, selectionStart: at} = its.field('s.md'); return value.slice(value.lastIndexOf('\\n', at - 1) + 1, at) + '|' + value.slice(at).split('\\n')[0]; })()"
local TEXT <const> = "# Soup\n\nBuy **two** cups of beans.\n\nCook the beans.\n"

--- The group stands below the paragraph of its words, folds to its sign, and takes an answer. static/home/tests/comments_test.tl tests all that the
--- program does with comments.
local function test_a_comment_is_a_group_below_its_paragraph()
  Page.run({}, function(it: Page)
    it:put("s.md", TEXT)
    it:line("home.md", "win plumb s.md")
    it:is("the text", "!!its.words('s.md', 'Cook')", true)
    it:click(it:at("() => its.middle(its.words('s.md', 'cups'))"), { count = 2 })
    it:is("the word", "its.held('s.md')", "cups")
    it:type("enough?")
    it:is("the tag says what it is", "getComputedStyle(its.window('s.md').querySelector('.line'), '::after').content", '"comment"')
    it:press("Enter")
    it:is("the group", GROUPS, "you: enough?")
    it:is("the sign", SIGN .. "('s.md')", "▾1")
    it:is("it is below its paragraph", BETWEEN .. "('s.md', 'cups', 'Cook')", true)
    it:is("the line of before is back", "its.after('s.md')", "")
    -- A press on the sign leaves only the sign, and the text closes up.
    it:click(it:part("s.md", ".remark"))
    it:is("folded", "[" .. GROUPS .. ", " .. SIGN .. "('s.md')]", { "", "▸1" })
    it:is("no room is left", "its.words('s.md', 'Cook').getBoundingClientRect().top - its.words('s.md', 'cups').getBoundingClientRect().bottom < 30", true)
    it:is("the words are still marked", "[...CSS.highlights.get('marked')].map(String).join()", "cups")
    it:click(it:part("s.md", ".remark"))
    it:is("open again", SIGN .. "('s.md')", "▾1")
    -- It stays there after a change of the text.
    it:line("home.md", "printf '# Soup\\n\\nNew words.\\n\\nToday you buy **two** cups of beans.\\n\\nCook the beans.\\n' | win write s.md/body")
    it:text("s.md", "Today")
    it:is("still below its paragraph", BETWEEN .. "('s.md', 'cups', 'Cook')", true)
    -- Shift+Enter is a new line, and the shortcuts of the page do not apply.
    it:click(it:part("s.md", ".answer"))
    it:type("for four")
    it:press("Shift+Enter")
    it:type("people")
    it:press("Enter")
    it:is("the answer", GROUPS, "you: enough?; you: for four\npeople")
    it:is("the number", SIGN .. "('s.md')", "▾2")
    -- An agent or a script answers while the person types, and the typed words stay.
    it:type("half")
    it:line("home.md", "Comments answer s.md#c1 yes")
    it:is("the other answer", GROUPS, "you: enough?; you: for four\npeople; you: yes")
    it:is("the words stay", "document.querySelector('.answer').value", "half")
    it:is("the room fits", BETWEEN .. "('s.md', 'cups', 'Cook')", true)
    -- A selection over a group has only the text.
    it:drag(it:at("() => its.middle(its.words('s.md', 'Today'))"), it:at("() => its.middle(its.words('s.md', 'Cook'))"))
    it:is("the selection", "/cups/.test(its.held('s.md')) && !/enough/.test(its.held('s.md'))", true)
    it:click(it:part("s.md", ".does button", "Close"))
    it:is("it is closed", "document.querySelectorAll('.remark, .group, .groups').length", 0)
    -- The list shows it, and opens it at its place.
    it:line("home.md", "Comments open s.md#c1")
    it:is("the sign is back", SIGN .. "('s.md')", "▾4")
    it:click(it:part("s.md", ".remark"))
    it:is("folded again", SIGN .. "('s.md')", "▸4")
    it:line("home.md", "Comments")
    it:click(it:part("+Comments", ".body a", "Answer"))
    it:is("the cursor is in its field", "[document.activeElement.className, " .. SIGN .. "('s.md')]", { "answer", "▾4" })
    it:press("Escape")
    it:is("back in the text", "[document.activeElement.className, its.current()]", { "body", "s.md" })
    -- The shortcut goes to the comment, or asks for one if text is selected.
    it:press("Control+Alt+m")
    it:is("the shortcut goes to it", "document.activeElement.className", "answer")
    it:click(it:at("() => its.middle(its.words('s.md', 'Cook'))"), { count = 2 })
    it:is("another word", "its.held('s.md')", "Cook")
    it:press("Control+Alt+m")
    it:is("the tag waits for words", "[its.window('s.md').matches('.asking'), its.after('s.md')]", { true, "" })
    it:type("how long?")
    it:press("Enter")
    it:is("two signs", "[...its.window('s.md').querySelectorAll('.remark')].map(one => one.title).join()", "enough?,how long?")
    -- With Option, the press is for all.
    it:click(it:part("s.md", ".remark"), nil, { "Alt" })
    it:is("all are folded", "[...its.window('s.md').querySelectorAll('.remark')].map(one => one.textContent).join()", "▸4,▸1")
  end)
end

--- In the source, the group stands over empty lines that only the field has. The cursor, the keys and the text do not know them.
local function test_a_comment_is_below_its_line_in_the_source()
  Page.run({}, function(it: Page)
    it:put("s.md", "ab\nBuy two cups\nCook the beans\nlast")
    it:line("home.md", "win plumb s.md")
    it:command("s.md", "Edit")
    it:is("the source", "its.field('s.md')?.value.length", 35)
    it:line("home.md", "Comments add s.md cups enough?")
    it:is("the group", GROUPS, "you: enough?")
    it:is("the sign", SIGN .. "('s.md')", "▾1")
    local NEAR <const> = "(next => { const {top, bottom} = its.window('s.md').querySelector('.group').getBoundingClientRect(), of = text => { const under = its.window('s.md').querySelector('.under').firstChild, at = under.data.indexOf(text), range = new Range(); range.setStart(under, at); range.setEnd(under, at + 1); return range.getBoundingClientRect(); }; return top >= of('Buy').bottom && top - of('Buy').bottom < 24 && bottom <= of(next).top && of(next).top - bottom < 40; })"
    it:is("it is below its line", NEAR .. "('Cook')", true)
    local function is(what: string, wanted: string)
      it:is(what .. ": the cursor", CURSOR, wanted)
    end
    local function saved(what: string, wanted: string, next_line?: string)
      it:is(what, "its.field('s.md').value.replace(/\\n+/g, '\\n').replace(/\\n$/, '')", wanted)
      local body = it:sh("win cat s.md/body")
      assert(body == wanted, body)
      it:js("its.field('s.md').focus()")
      it:is(what .. ": the group is at its line", NEAR .. "('" .. (next_line or "Cook") .. "')", true)
    end
    it:js("() => { const field = its.field('s.md'), at = field.value.indexOf('two'); field.focus(); field.setSelectionRange(at, at); }")
    is("before", "Buy |two cups")
    it:press("ArrowDown")
    is("down goes over the group", "Cook| the beans")
    it:press("ArrowUp")
    is("up goes back", "Buy |two cups")
    it:press("End")
    it:press("ArrowRight")
    is("right goes over it", "|Cook the beans")
    it:press("ArrowLeft")
    is("left goes back", "Buy two cups|")
    it:type("!")
    saved("typed at the end", "ab\nBuy two cups!\nCook the beans\nlast")
    it:press("Enter")
    it:type("new")
    saved("a new line", "ab\nBuy two cups!\nnew\nCook the beans\nlast")
    it:press("Backspace", 4)
    is("back at the end of the line", "Buy two cups!|")
    saved("the new line is gone", "ab\nBuy two cups!\nCook the beans\nlast")
    it:press("Delete")
    saved("Delete joins the next line", "ab\nBuy two cups!Cook the beans\nlast", "last")
    it:press("Enter")
    saved("and Enter parts them", "ab\nBuy two cups!\nCook the beans\nlast")
    is("the cursor is on the next line", "|Cook the beans")
    it:press("Backspace")
    saved("Backspace joins them too", "ab\nBuy two cups!Cook the beans\nlast", "last")
    it:press("Enter")
    it:press("Shift+ArrowUp")
    it:is("a selection over the group has no empty lines", "(it => { const data = new DataTransfer(); it.dispatchEvent(new ClipboardEvent('copy', {clipboardData: data, cancelable: true})); return data.getData('text/plain'); })(its.field('s.md'))", "Buy two cups!\n")
    -- A comment on the last line. What a person types there stays above it.
    it:line("home.md", "Comments add s.md last really?")
    it:is("two groups", GROUPS, "you: enough? | you: really?")
    it:js("() => { const field = its.field('s.md'), at = field.value.indexOf('last') + 4; field.focus(); field.setSelectionRange(at, at); }")
    it:press("ArrowDown")
    is("nothing is below", "last|")
    it:type(" one")
    saved("the last line", "ab\nBuy two cups!\nCook the beans\nlast one")
    -- Folded, the field has only the text.
    it:click(it:part("s.md", ".remark"), nil, { "Alt" })
    it:is("only the text is left", "its.field('s.md').value", "ab\nBuy two cups!\nCook the beans\nlast one")
    it:is("the signs", "[...its.window('s.md').querySelectorAll('.remark')].map(one => one.textContent).join()", "▸1,▸1")
  end)
end
