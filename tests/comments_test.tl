local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The lines of the comments on a window.
local LINES <const> = "(name => [...its.window(name).querySelectorAll('.remark')].map(one => one.textContent))"
--- Whether the first line is beside the end of the paragraph with `words`, and the text has no room for it.
local BESIDE <const> = "((name, words, below) => { const it = its.window(name), {left, top, bottom} = it.querySelector('.remark').getBoundingClientRect(), a = its.words(name, words).getBoundingClientRect(), b = its.words(name, below).getBoundingClientRect(); return left >= a.right && top < a.bottom && bottom > a.top && b.top - a.bottom < 30; })"
--- The words that comments are on.
local MARKED <const> = "[...CSS.highlights.get('marked') ?? []].map(String).join()"
local TEXT <const> = "# Soup\n\nBuy **two** cups of beans.\n\nCook the beans.\n"

--- Selects the word `word` of the rendered text.
local function pick(it: Page, name: string, word: string)
  it:click(it:at("(name, word) => its.middle(its.words(name, word))", name, word), { count = 2 })
  it:is("the word", "its.held('" .. name .. "')", word)
end

--- Waits until the cursor is in the field of the comment in the window `name`.
local function asks(it: Page, name: string)
  it:window(name)
  it:is("the cursor is in the field", "its.window('" .. name .. "').querySelector('.draft') === document.activeElement", true)
end

--- A comment is a window with a field, and one line beside its paragraph. static/home/tests/comments_test.tl tests all that the program does with
--- comments.
local function test_a_comment_is_a_window_and_a_line_in_the_text()
  Page.run({}, function(it: Page)
    it:put("s.md", TEXT)
    it:line("home.md", "plumb s.md")
    it:is("the text", "!!its.words('s.md', 'Cook')", true)
    pick(it, "s.md", "cups")
    it:press("Control+Alt+m")
    asks(it, "s.md:3+Comment")
    it:type("enough?")
    it:press("Enter")
    it:is("the line", LINES .. "('s.md')", Json.array({ "◂ you: enough?" }))
    it:is("it is beside its paragraph", BESIDE .. "('s.md', 'beans.', 'Cook')", true)
    it:is("the words are marked", MARKED, "cups")
    -- Shift+Enter is a new line.
    it:type("for four")
    it:press("Shift+Enter")
    it:type("people")
    it:press("Enter")
    it:text("s.md:3+Comment", "for four")
    it:is("the last text", LINES .. "('s.md')[0].startsWith('◂ you: for four')", true)
    -- An agent or a script answers while the person types, and the typed words stay.
    it:type("half")
    local id = it:sh("Comments list s.md"):match("^%S+")!
    it:line("home.md", "Comments answer '" .. id .. "' yes")
    it:text("s.md:3+Comment", "yes")
    it:is("the words stay", "its.window('s.md:3+Comment').querySelector('.draft').value", "half")
    -- The line stays beside its paragraph after a change of the text, and a selection over it has only the text.
    it:line("home.md", "printf '# Soup\\n\\nNew words.\\n\\nToday you buy **two** cups of beans.\\n\\nCook the beans.\\n' > " .. it:files("s.md") .. "/body")
    it:text("s.md", "Today")
    it:is("still beside its paragraph", BESIDE .. "('s.md', 'beans.', 'Cook')", true)
    it:drag(it:at("() => its.middle(its.words('s.md', 'Today'))"), it:at("() => its.middle(its.words('s.md', 'Cook'))"))
    it:is("the selection", "/cups/.test(its.held('s.md')) && !/yes/.test(its.held('s.md'))", true)
    -- The window goes away, and the line opens it again.
    local COMMENT <const> = "its.names().filter(one => one.endsWith('+Comment')).length"
    it:js("() => { const name = its.names().find(one => one.endsWith('+Comment')); its.in_word(name, 'Del'); its.enter(); }")
    it:is("the window is closed", COMMENT, 0)
    it:click(it:part("s.md", ".remark"))
    it:is("the window is open", COMMENT, 1)
    it:is("with the comment", "its.text(its.names().find(one => one.endsWith('+Comment'))).includes('for four')", true)
    it:js("() => { const name = its.names().find(one => one.endsWith('+Comment')); its.in_word(name, 'Close'); its.enter(); }")
    it:is("no line is left", LINES .. "('s.md')", Json.array({}))
    it:line("home.md", "Comments open '" .. id .. "'")
    it:is("the line is back", LINES .. "('s.md').length", 1)
  end)
end

local function test_a_comment_without_its_words_opens_the_old_text()
  Page.run({}, function(it: Page)
    it:put("s.md", TEXT)
    it:line("home.md", "plumb s.md")
    it:window("s.md")
    it:line("home.md", "Comments add s.md cups enough?")
    it:is("the line", LINES .. "('s.md')", Json.array({ "◂ you: enough?" }))
    it:put("s.md", "# Soup\n\nCook the beans.\n")
    it:command("s.md", "Get")
    it:is("the line is pale", "its.window('s.md').querySelector('.remark').matches('.pale')", true)
    it:click(it:part("s.md", ".remark"))
    it:is("the window", "its.names().filter(one => one.endsWith('+Comment')).length", 1)
    local name = tostring(it:get("its.names().find(one => one.endsWith('+Comment'))"))
    it:click(it:part(name, "a", "old text"))
    it:is("the old text is in a window", "its.all('.window').some(one => one.querySelector('.tag').textContent.includes('/machine/s.md') && one.querySelector('.body').innerText.includes('two cups'))", true)
  end)
end

--- In the source, the line stands beside the line of the words, and the field has only the text.
local function test_a_comment_in_the_source()
  Page.run({}, function(it: Page)
    it:put("s.txt", "ab\r\nBuy two cups\r\nCook the beans\r\n")
    it:put("s.md", "ab\nBuy two cups\nCook the beans\nlast")
    it:line("home.md", "plumb s.txt; plumb s.md")
    it:command("s.md", "Edit")
    for _, name in ipairs({ "s.md", "s.txt" }) do
      it:is("the source", "its.field('" .. name .. "')?.value.includes('two cups')", true)
      it:line("home.md", "Comments add " .. name .. " cups enough?")
      it:is("the line", LINES .. "('" .. name .. "')", Json.array({ "◂ you: enough?" }))
      it:is("the field has only the text", "its.field('" .. name .. "').value.startsWith('ab\\nBuy two cups\\nCook the beans\\n')", true)
      it:is("it is beside its line", [[(it => { const {left, top, bottom} = it.querySelector('.remark').getBoundingClientRect(), node = it.querySelector('.under').firstChild, at = node.data.indexOf('cups'), range = new Range(); range.setStart(node, at); range.setEnd(node, at + 4);
        const box = range.getBoundingClientRect(); return left >= box.right && top < box.bottom && bottom > box.top; })(its.window(']] .. name .. "'))", true)
    end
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
      if source then it:command("s.md", "Edit") end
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
      it:is("the comment", "document.activeElement.className + its.current().endsWith('+Comment')", "drafttrue")
      it:type("how ")
      it:text("s.md", if source then "Now Cook" else "More" end)
      it:type("long?")
      it:press("Enter")
      it:is("the comment is on the word", LINES .. "('s.md').join()", if source then "◂ you: how long?,◂ you: how long?" else "◂ you: how long?" end)
      local listed = it:sh("Comments list s.md")
      assert(select(2, listed:gsub('on "Cook"', "")) == (if source then 2 else 1 end), listed)
    end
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
    it:command("s.md", "Edit")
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
    it:press("Control+Alt+m")
    asks(it, "s.md:3+Comment")
    it:type("why?")
    it:press("Enter")
    it:is("the line", LINES .. "('s.md')", Json.array({ "◂ you: why?" }))
    it:is("the link is marked too", "/the list/.test(" .. MARKED .. ")", true)
  end)
end

--- A mark comes back after a program changed the text on both sides of it, and the view between two other changes stays one.
local function test_blocks_and_marks_after_changes()
  Page.run({}, function(it: Page)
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
