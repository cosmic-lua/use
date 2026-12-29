local Clock = require("cosmic.clock")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

local MAP <const> = "its.all('html.map').length"

--- A finger from (`x`, `y`) by (`dx`, `dy`), over 160 ms.
local function swipe(it: Page, x: number, y: number, dx: number, dy: number)
  it:still()
  for n = 0, 10 do
    assert(it.page:fingers({ { x = x + (dx * n) / 10, y = y + (dy * n) / 10 } }))
    assert(Clock.sleep(Clock.ms(16)))
  end
  assert(it.page:fingers({}))
end

--- A phone: one window fills the page, swipes go to others, and a finger on a command brings no keyboard.
local function test_a_phone()
  Page.run({ width = 393, height = 659, scale = 3, phone = true }, function(it: Page)
    --- Waits until only the window `name` is whole in the page.
    local function here(what: string, name: string)
      it:is(what, "its.all('.window').filter(it => { const box = it.getBoundingClientRect(); return box.left > -5 && box.right < innerWidth + 5 && box.top > 0 && box.bottom < innerHeight + 5; }).map(its.name).join()", name)
    end
    local function word(name: string, text: string)
      assert(it.page:tap(it:at("(name, word) => its.word(name, word)", name, text)))
    end
    local function into(name: string)
      assert(it.page:tap(it:at("name => its.middle(its.window(name))", name)))
    end
    --- A short swipe on the tag, to the window below. On a machine with too much work it is slow, and the browser then goes back to where it was.
    local function down()
      for _ = 1, 3 do
        swipe(it, 200, 72, 0, -66)
        assert(Clock.sleep(Clock.ms(300)))
        it:still()
        if it:get("its.window('home.md').getBoundingClientRect().bottom < 100") == true then
          return
        end
      end
    end
    here("home fills the page", "home.md")
    it:line("home.md", "+Plan")
    here("a new window shows", "+Plan")
    it:js("document.activeElement.blur()")
    swipe(it, 40, 400, 300, 0)
    here("to the left column", "home.md")
    it:is("its number", "document.querySelector('.numbers > .seen').textContent", "1")
    it:line("home.md", "echo hi")
    here("and one of a program", "+echo")
    it:js("document.activeElement.blur()")
    it:is("its tag is at the top", "(it => Math.abs(it.firstChild.getBoundingClientRect().top - it.getBoundingClientRect().top) < 3)(its.window('+echo'))", true)
    swipe(it, 200, 400, 0, 400)
    here("up", "home.md")
    it:is("the person is there", "its.current()", "home.md")
    swipe(it, 200, 500, 0, -300)
    it:is("a text scrolls", "its.window('home.md').querySelector('.body').scrollTop > 200", true)
    here("and the window stays", "home.md")
    swipe(it, 330, 400, -290, 0)
    here("to the right", "+Plan")
    swipe(it, 40, 400, 300, 0)
    here("to the left", "home.md")
    down()
    here("up on the tag goes down", "+echo")
    swipe(it, 150, 76, 0, 400)
    here("down on the tag goes up", "home.md")
    down()
    here("and back", "+echo")
    word("+echo", "Del")
    it:is("a finger on Del, no keyboard", "[!!its.window('+echo'), document.activeElement.className === 'tag']", { false, false })
    -- The page goes to a window that comes within five seconds of the press. On a machine with too much work, the first start of List takes longer,
    -- so it has started once before.
    word("page", "List")
    it:text("+List", "home.md")
    it:command("+List", "Del")
    it:is("List is closed", "!!its.window('+List')", false)
    here("home alone", "home.md")
    word("page", "List")
    here("List lists the windows", "+List")
    assert(it.page:tap(it:part("+List", ".body a", "home.md")))
    here("a press goes there", "home.md")
    -- A comment on what is selected.
    it:js("() => { const all = getSelection(); all.removeAllRanges(); all.addRange(its.words('home.md', 'This page')); }")
    assert(it.page:tap(it:at("() => { const {right, top} = its.tag('home.md').getBoundingClientRect(); return {x: right - 30, y: top + 20}; }")))
    it:is("the cursor", "document.activeElement === its.tag('home.md')", true)
    it:type("nice")
    it:press("Enter")
    it:is("the comment", "its.window('home.md').querySelector('.remark')?.title", "nice")
    it:is("its group fits the screen", "(({left, right}) => left >= 0 && right <= innerWidth)(document.querySelector('.group').getBoundingClientRect())", true)
    assert(it.page:tap(it:part("home.md", ".remark")))
    it:is("a tap folds it", "its.window('home.md').querySelector('.remark').textContent", "▸1")
    assert(it.page:tap(it:part("home.md", ".remark")))
    it:is("and opens it", "its.window('home.md').querySelector('.remark').textContent", "▾1")
    assert(it.page:tap(it:part("home.md", ".does button", "Close")))
    it:is("no comment is left", "document.querySelectorAll('.remark, .group').length", 0)
    -- The map.
    word("page", "List")
    here("the list again", "+List")
    word("page", "Map")
    it:is("the map has all windows", "[its.all('.window').every(it => { const {left, right, top, bottom} = it.getBoundingClientRect(); return left >= 0 && right <= innerWidth && top > 0 && bottom <= innerHeight; }), " .. MAP .. "]", { true, 1 })
    into("home.md")
    here("into a window", "home.md")
    it:is("no map", MAP, 0)
    for n = 0, 7 do
      assert(it.page:fingers({ { x = 60 + n * 14, y = 300 }, { x = 330 - n * 14, y = 300 } }))
    end
    assert(it.page:fingers({}))
    it:is("two fingers zoom out", MAP, 1)
    into("+List")
    here("and into the list", "+List")
    word("page", "Map")
    it:is("the map again", MAP, 1)
    local from, to = it:at("() => its.middle(its.window('+List'))"), it:at("() => its.middle(its.window('home.md'))")
    swipe(it, from.x, from.y, to.x - from.x, to.y - from.y + 40)
    it:is("a finger moves a window", "[its.order().split('/')[0], " .. MAP .. "]", { "home.md++List", 1 })
    into("+List")
    here("and it opens", "+List")
    it:js("document.activeElement.blur()")
    assert(it.page:resize(393, 380))
    it:is("above the keyboard", "its.all('.window').every(it => it.getBoundingClientRect().height < 345)", true)
  end)
end

--- Taps of a finger select a word, then larger units, in a rendered text and in the source.
local function test_taps_select_larger_units()
  Page.run({ width = 393, height = 659, scale = 3, phone = true }, function(it: Page)
    --- Taps on `words`, and checks the selection.
    local function tap(words: string, wanted: string, times?: integer)
      local at = it:at("words => { const {left, top, width, height} = its.words('home.md', words).getClientRects()[0]; return {x: left + width / 2, y: top + height / 2}; }", words)
      for _ = 1, times or 1 do
        assert(it.page:tap(at))
      end
      it:is("a tap on " .. words, "its.held('home.md') ?? ''", wanted)
    end
    local FIRST <const>, ALL <const> = "This page shows text windows, side by side in columns.", "(it => [it.startsWith('This page shows'), it.endsWith('can change.')])(its.held('home.md') ?? '')"
    -- A heading too, beside the sign that collapses it.
    tap("use", "use", 2)
    tap("windows", "windows", 2)
    -- However slow the next tap is.
    assert(Clock.sleep(Clock.ms(600)))
    tap("windows", FIRST)
    assert(it.page:tap(it:at("its.middle(its.words('home.md', 'side'))")))
    it:is("the paragraph", ALL, { true, true })
    swipe(it, 200, 500, 0, -60)
    it:is("a scroll keeps it", ALL, { true, true })
    tap("basics", "")
    -- After the largest unit, nothing is selected. Taps can come faster than the answers.
    tap("windows", "", 6)
    -- The same in the source.
    it:js("document.activeElement.blur()")
    it:command("home.md", "Edit")
    it:is("the source", "its.field('home.md').checkVisibility()", true)
    it:js("() => { its.field('home.md').scrollTop = 0; document.activeElement.blur(); }")
    local field = it:at("() => { const {left, top} = its.field('home.md').getBoundingClientRect(); return {x: left + 40, y: top + 70}; }")
    assert(it.page:tap(field))
    assert(it.page:tap(field))
    local chosen <const> = "(it => it.value.slice(it.selectionStart, it.selectionEnd))(its.field('home.md'))"
    it:is("a word", chosen, "This")
    assert(it.page:tap(field))
    it:is("its sentence", chosen, FIRST)
    assert(it.page:tap(it:at("() => { const {left, bottom} = its.field('home.md').getBoundingClientRect(); return {x: left + 40, y: bottom - 60}; }")))
    it:is("a tap beside it", chosen, "")
  end)
end
