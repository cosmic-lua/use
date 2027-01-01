local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The sign of the comment on `words`: whether it is at the right of the end of its line, and its text.
local SIGN <const> = "(name => { const it = its.window(name), at = it.querySelector('.remark'), box = at?.getBoundingClientRect(); return at ? at.textContent : 'none'; })"
--- The texts in the groups that are open.
local GROUPS <const> = "[...document.querySelectorAll('.group:not([hidden])')].map(one => [...one.querySelectorAll('.said')].map(one => (([name, time]) => name + ': ' + one.textContent.slice(name.length + time.length + 2).trim())([...one.querySelectorAll('b, time')].map(one => one.textContent))).join('; ')).join(' | ')"
--- Whether the only open group on `name` is between two words of the text, and covers neither of them.
local BETWEEN <const> = "((name, above, below) => { const it = its.window(name), {top, bottom} = it.querySelector('.group:not([hidden])').getBoundingClientRect(), a = its.words(name, above).getBoundingClientRect(), b = its.words(name, below).getBoundingClientRect(); return a.bottom <= top && top - a.bottom < 24 && bottom <= b.top && b.top - bottom < 40; })"
--- The cursor in the source of `s.md`, as the text before it in its line, and after it.
local CURSOR <const> = "(() => { const {value, selectionStart: at} = its.field('s.md'); return value.slice(value.lastIndexOf('\\n', at - 1) + 1, at) + '|' + value.slice(at).split('\\n')[0]; })()"
local TEXT <const> = "# Soup\n\nBuy **two** cups of beans.\n\nCook the beans.\n"

--- The id of the first comment on the page.
local ID <const> = "document.querySelector('.group').dataset.id"

--- The group stands below the paragraph of its words, folds to its sign, and takes an answer. static/home/tests/comments_test.tl tests all that the
--- program does with comments.
local function test_a_comment_is_a_group_below_its_paragraph()
  Page.run({}, function(it: Page)
    it:put("s.md", TEXT)
    it:line("home.md", "plumb s.md")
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
    it:line("home.md", "printf '# Soup\\n\\nNew words.\\n\\nToday you buy **two** cups of beans.\\n\\nCook the beans.\\n' > " .. it:files("s.md") .. "/body")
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
    local id = tostring(it:get(ID))
    it:line("home.md", "Comments answer s.md#" .. id .. " yes")
    it:is("the other answer", GROUPS, "you: enough?; you: for four\npeople; you: yes")
    it:is("the words stay", "document.querySelector('.answer').value", "half")
    it:is("the room fits", BETWEEN .. "('s.md', 'cups', 'Cook')", true)
    -- A selection over a group has only the text.
    it:drag(it:at("() => its.middle(its.words('s.md', 'Today'))"), it:at("() => its.middle(its.words('s.md', 'Cook'))"))
    it:is("the selection", "/cups/.test(its.held('s.md')) && !/enough/.test(its.held('s.md'))", true)
    it:click(it:part("s.md", ".does button", "Close"))
    it:is("it is closed", "document.querySelectorAll('.remark, .group, .groups').length", 0)
    -- The list shows it, and opens it at its place.
    it:line("home.md", "Comments open s.md#" .. id)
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
--- The disk of the page keeps what the text was.
local function test_a_comment_without_its_words_opens_the_old_text()
  Page.run({}, function(it: Page)
    it:put("s.md", TEXT)
    it:line("home.md", "plumb s.md")
    it:window("s.md")
    it:line("home.md", "Comments add s.md cups enough?")
    it:is("the group", GROUPS, "you: enough?")
    it:put("s.md", "# Soup\n\nCook the beans.\n")
    it:command("s.md", "Get")
    it:text("s.md", "old text")
    it:click(it:part("s.md", ".group a", "old text"))
    it:is("the old text is in a window", "its.all('.window').some(one => one.querySelector('.tag').textContent.includes('/machine/s.md') && one.querySelector('.body').innerText.includes('two cups'))", true)
  end)
end

local function test_a_comment_is_below_its_line_in_the_source()
  Page.run({}, function(it: Page)
    it:put("s.md", "ab\nBuy two cups\nCook the beans\nlast")
    it:line("home.md", "plumb s.md")
    it:command("s.md", "Source")
    it:is("the source", "its.field('s.md')?.value.length", 35)
    it:line("home.md", "Comments add s.md cups enough?")
    it:is("the group", GROUPS, "you: enough?")
    it:is("the sign", SIGN .. "('s.md')", "▾1")
    local NEAR <const> = "(next => { const {top, bottom} = its.window('s.md').querySelector('.group').getBoundingClientRect(), of = text => { const under = its.window('s.md').querySelector('.under').firstChild, at = under.data.indexOf(text), range = new Range(); range.setStart(under, at); range.setEnd(under, at + 1); return range.getBoundingClientRect(); }; return top >= of('Buy').bottom && top - of('Buy').bottom < 24 && bottom <= of(next).top && of(next).top - bottom < 50; })"
    it:is("it is below its line", NEAR .. "('Cook')", true)
    local function is(what: string, wanted: string)
      it:is(what .. ": the cursor", CURSOR, wanted)
    end
    local function saved(what: string, wanted: string, next_line?: string)
      it:is(what, "its.field('s.md').value.replace(/\\n+/g, '\\n').replace(/\\n$/, '')", wanted)
      local body = it:sh("cat " .. it:files("s.md") .. "/body")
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
    -- A selection from the end of the line, over the group, is replaced by what the person types, also by a line break.
    local AFTER <const> = "() => { const field = its.field('s.md'), {value} = field; field.focus(); field.setSelectionRange(value.indexOf('cups!') + 5, value.indexOf('Cook') + 4); }"
    it:js(AFTER)
    it:press("Enter")
    saved("Enter replaced a selection", "ab\nBuy two cups!\n the beans\nlast", " the")
    it:type("Cook")
    saved("typed there", "ab\nBuy two cups!\nCook the beans\nlast")
    -- An input method that writes at the end of the line, and then over the group.
    local COMPOSE <const> = [[words => { const field = its.field('s.md'), from = field.selectionStart; field.dispatchEvent(new CompositionEvent('compositionstart')); let to = field.selectionEnd;
      for (let i = 1; i <= words.length; i++) { field.setRangeText(words.slice(0, i), from, to, 'end'); to = from + i; field.dispatchEvent(new InputEvent('input', {isComposing: true})); }
      field.dispatchEvent(new CompositionEvent('compositionend')); }]]
    it:js("() => { const field = its.field('s.md'), at = field.value.indexOf('cups!') + 5; field.focus(); field.setSelectionRange(at, at); (" .. COMPOSE .. ")('ni!'); }")
    saved("an input method", "ab\nBuy two cups!ni!\nCook the beans\nlast")
    it:press("Backspace", 3)
    it:js("() => { (" .. AFTER .. ")(); (" .. COMPOSE .. ")('ni'); }")
    saved("an input method over the group", "ab\nBuy two cups!ni the beans\nlast", "last")
    it:press("Backspace", 2)
    it:press("Enter")
    it:type("Cook")
    saved("as before", "ab\nBuy two cups!\nCook the beans\nlast")
    -- Undo changes its own place, and not the selection. The letter is away from `Cook`, because what a person types at one place within a second is one
    -- change.
    it:press("End")
    it:type("z")
    saved("a letter", "ab\nBuy two cups!\nCook the beansz\nlast")
    it:press("Control+a")
    it:press("Control+z")
    saved("undone", "ab\nBuy two cups!\nCook the beans\nlast")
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

--- What the person types in a group is not lost if the program refuses it, or if another one closes the comment.
local function test_an_answer_is_not_lost()
  Page.run({}, function(it: Page)
    it:put("s.md", TEXT)
    it:line("home.md", "plumb s.md")
    it:is("the text", "!!its.words('s.md', 'Cook')", true)
    it:line("home.md", "Comments add s.md cups enough?")
    it:is("the group", GROUPS, "you: enough?")
    it:click(it:part("s.md", ".answer"))
    it:type("half")
    local id = tostring(it:get(ID))
    it:line("home.md", "Comments close s.md#" .. id)
    it:is("it is closed, and the words stay", "[document.querySelector('.group').className, document.querySelector('.answer').value]", { "group closed", "half" })
    it:line("home.md", "printf '# Soup\\n\\nNew words.\\n\\nBuy **two** cups of beans.\\n\\nCook the beans.\\n' > " .. it:files("s.md") .. "/body")
    it:text("s.md", "New words")
    it:is("the group moves with its paragraph", BETWEEN .. "('s.md', 'cups', 'Cook')", true)
    it:click(it:part("s.md", ".answer"))
    it:press("Enter")
    it:is("the answer opens it again", "[" .. GROUPS .. ", document.querySelector('.group').className, document.querySelector('.answer').value]", { "you: enough?; you: half", "group", "" })
    -- The comment is deleted.
    it:click(it:part("s.md", ".answer"))
    it:type("again")
    it:line("home.md", "echo delete > /mnt/marks/" .. id .. "/ctl")
    it:pause()
    it:click(it:part("s.md", ".answer"))
    it:press("Enter")
    it:pause()
    it:is("the words are not lost", "/again/.test(" .. GROUPS .. " + document.querySelector('.answer')?.value)", true)
  end)
end

--- The words that a comment will be on stay selected while a program changes other words.
local function test_a_change_leaves_the_words_of_a_new_comment()
  Page.run({}, function(it: Page)
    it:put("s.md", TEXT)
    it:line("home.md", "plumb s.md")
    for _, source in ipairs({ false, true }) do
      -- The change comes while the person types.
      it:line("home.md", "sleep 4; printf '# Soup\\n\\nMore\\n\\nBuy **two** cups of beans.\\n\\n" .. (if source then "Now " else "" end) .. "Cook the beans.\\n' > " .. it:files("s.md") .. "/body")
      if source then it:command("s.md", "Source") end
      it:is("the text", if source then "its.field('s.md').checkVisibility({visibilityProperty: true}) && its.field('s.md').value.includes('Cook') && its.tag('s.md').textContent.includes('View')" else "!!its.words('s.md', 'Cook')" end, true)
      if source then
        it:js("() => { const field = its.field('s.md'), at = field.value.indexOf('Cook'); field.focus(); field.setSelectionRange(at, at); }")
        it:press("Shift+ArrowRight", 4)
      else
        it:click(it:at("() => its.middle(its.words('s.md', 'Cook'))"), { count = 2 })
      end
      -- The browser itself colors the selection in a field.
      it:is("the word", if source then "(it => it.value.slice(it.selectionStart, it.selectionEnd))(its.field('s.md'))" else "its.held('s.md')" end, "Cook")
      it:press("Control+Alt+m")
      it:is("the tag waits for words", "[its.window('s.md').matches('.asking'), its.after('s.md')]", { true, "" })
      it:type("how ")
      it:text("s.md", if source then "Now Cook" else "More" end)
      it:type("long?")
      it:press("Enter")
      it:is("the comment is on the word", "[...its.window('s.md').querySelectorAll('.remark')].map(one => one.title).join()", if source then "how long?,how long?" else "how long?" end)
      local listed = it:sh("Comments list s.md")
      assert(select(2, listed:gsub('on "Cook"', "")) == (if source then 2 else 1 end), listed)
    end
  end)
end

--- A collapsed heading that has a group: the section below stays whatever the person deletes beside it.
local function test_a_group_at_a_collapsed_heading_of_the_source()
  Page.run({}, function(it: Page)
    it:put("s.md", "# Soup\nhidden body\n# Tea\nend\n")
    it:line("home.md", "plumb s.md")
    it:command("s.md", "Source")
    it:is("the source", "its.field('s.md')?.value.includes('Tea') && !!its.window('s.md').querySelector('.sign')", true)
    it:line("home.md", "Comments add s.md Soup enough?")
    it:is("the group", GROUPS, "you: enough?")
    it:click(it:part("s.md", ".sign"))
    it:is("collapsed", "its.field('s.md').value.replace(/\\n+/g, '\\n')", "# Soup\n# Tea\nend\n")
    it:is("the group stays", GROUPS, "you: enough?")
    it:js("() => { const field = its.field('s.md'), at = field.value.indexOf('# Tea'); field.focus(); field.setSelectionRange(at, at); }")
    it:press("Backspace")
    it:is("the headings are joined in the field", "its.field('s.md').value.replace(/\\n+/g, '\\n').includes('# Tea\\nend')", true)
    local body = it:sh("cat " .. it:files("s.md") .. "/body")
    assert(body:find("hidden body# Tea\nend", 1, true) ~= nil, body)
  end)
end

--- A program reads what the person has selected, also if they did nothing with it yet.
local function test_a_program_reads_the_selection()
  Page.run({}, function(it: Page)
    it:put("s.md", TEXT)
    it:line("home.md", "plumb s.md")
    it:is("the text", "!!its.words('s.md', 'Cook')", true)
    it:click(it:at("() => its.middle(its.words('s.md', 'cups'))"), { count = 2 })
    it:is("the word", "its.held('s.md')", "cups")
    local rendered = it:sh("cd " .. it:files("s.md") .. "; cat rdsel")
    assert(rendered == "cups", rendered)
    it:command("s.md", "Source")
    it:is("the source", "its.field('s.md')?.checkVisibility({visibilityProperty: true})", true)
    it:js("() => { const field = its.field('s.md'), at = field.value.indexOf('Cook'); field.focus(); field.setSelectionRange(at, at); }")
    it:press("Shift+ArrowRight", 4)
    local source = it:sh("cd " .. it:files("s.md") .. "; cat rdsel")
    assert(source == "Cook", source)
  end)
end

--- The words of a comment are from the source, with the address of a link that no reader sees.
local function test_a_comment_over_a_link()
  Page.run({}, function(it: Page)
    it:put("s.md", "# Soup\n\nSee [the list](list.md) first.\n")
    it:line("home.md", "plumb s.md")
    it:is("the text", "!!its.words('s.md', 'first')", true)
    it:drag(it:at("() => its.middle(its.words('s.md', 'See'))"), it:at("() => its.middle(its.words('s.md', 'first'))"))
    it:is("the words", "/the list/.test(its.held('s.md'))", true)
    it:type("why?")
    it:press("Enter")
    it:is("the group", GROUPS, "you: why?")
    it:is("the link is marked too", "/the list/.test([...CSS.highlights.get('marked') ?? []].map(String).join())", true)
  end)
end

--- The field of a text with `\r` cannot have empty lines, so a group there opens only for a press.
local function test_a_group_covers_no_text_with_carriage_returns()
  Page.run({}, function(it: Page)
    it:put("s.txt", "ab\r\nBuy two cups\r\nCook the beans\r\n")
    it:line("home.md", "plumb s.txt")
    it:is("the source", "!!its.field('s.txt')", true)
    it:line("home.md", "Comments add s.txt cups enough?")
    it:is("the sign", SIGN .. "('s.txt')", "▸1")
    it:is("no group", GROUPS, "")
    it:click(it:part("s.txt", ".remark"))
    it:is("the group", GROUPS, "you: enough?")
    it:is("the sign is open", SIGN .. "('s.txt')", "▾1")
    it:click(it:part("s.txt", ".remark"))
    it:is("folded", GROUPS, "")
  end)
end

--- A mark comes back after a program changed the text on both sides of it, and the view between two other changes stays one.
local function test_blocks_and_marks_after_changes()
  Page.run({}, function(it: Page)
    local MARKED <const> = "[...CSS.highlights.get('marked')].map(String).join()"
    local SHOWN <const> = "its.all('.body > :not(.groups)').filter(one => its.window('s.md').contains(one)).map(one => one.innerText.trim().replace(/\\s+/g, ' ')).join('|')"
    local function write(name: string, text: string)
      it:line("home.md", "printf '" .. text:gsub("\n", "\\n") .. "' > " .. it:files(name) .. "/body")
    end
    it:put("s.md", "a1 cups four\n\n```todo\n[ ] x\n```\n\nc1\n\nend\n")
    it:put("s.txt", "two cups four")
    it:line("home.md", "plumb s.md")
    it:line("home.md", "plumb s.txt")
    it:text("s.md", "end")
    it:line("home.md", "echo cups > " .. it:files("s.md") .. "/marks; echo cups > " .. it:files("s.txt") .. "/marks")
    it:is("both are marked", MARKED, "cups,cups")
    write("s.md", "a2 cups five\n\n```todo\n[ ] x\n```\n\nc2\n\nend\n")
    write("s.txt", "one cups five")
    it:is("the new text", SHOWN, "a2 cups five|x|c2|end")
    it:is("both are still marked", MARKED, "cups,cups")
    write("s.md", "a2 cups five\n\n```todo\n[ ] yy\n[ ] zz\n```\n\nc2\n\nend\n")
    it:is("the new view", SHOWN, "a2 cups five|yy zz|c2|end")
    write("s.md", "a3\n\n```todo\n[ ] yy\n[ ] zz\n```\n\nc2\n\nend\n")
    it:is("one view", SHOWN, "a3|yy zz|c2|end")
  end)
end
