local Clock = require("cosmic.clock")
local Json = require("cosmic.json")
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

--- One finger stays at (`x`, `y`), and another one beside it goes by each of the ways that follow, up or down.
--- `paused` stops for a while on the way. The first finger stays long enough to select a word.
local function beside(it: Page, x: number, y: number, paused: boolean, ...: number)
  -- The event `touchEnd` has the finger that leaves. `Page.fingers` lifts only all of them.
  local function touch(kind: string, id: integer, at_x: number, at_y: number)
    local other: Json.Value = { id = id, x = at_x, y = at_y }
    local all: {Json.Value} = if id == 1 or kind == "touchEnd" then { other } else { { id = 1, x = x, y = y }, other } end
    assert(it.page:send("Input.dispatchTouchEvent", { type = kind, touchPoints = Json.array(all) }))
  end
  it:still()
  touch("touchStart", 1, x, y)
  assert(Clock.sleep(Clock.ms(800)))
  for _, dy in ipairs({ ... }) do
    touch("touchStart", 2, x + 150, y)
    for n = 1, 10 do
      touch("touchMove", 2, x + 150, y + (dy * n) / 10)
      assert(Clock.sleep(Clock.ms(if paused and n == 6 then 250 else 16 end)))
    end
    touch("touchEnd", 2, x + 150, y + dy)
    assert(Clock.sleep(Clock.ms(400)))
  end
  touch("touchEnd", 1, x, y)
end

--- A phone: one window fills the page, swipes go to others, and a finger on a command brings no keyboard.
local function test_a_phone()
  Page.run({ width = 393, height = 659, scale = 3, phone = true }, function(it: Page)
    --- Waits until only the window `name` is whole in the page.
    local function here(what: string, name: string)
      it:is(what, "its.all('.window').filter(it => { const box = it.getBoundingClientRect(); return box.left > -5 && box.right < innerWidth + 5 && box.top > 0 && box.bottom < innerHeight + 5; }).map(its.name).join()", name)
    end
    --- The first tap on a tag shows its commands.
    local function opens(name: string)
      if it:get("name => its.tag(name).parentElement.matches('.rests')", name) == true then
        assert(it.page:tap(it:at("name => its.middle(its.tag(name).parentElement.querySelector('.short'))", name)))
        it:is("its commands", "its.tag(" .. assert(Json.encode(name)) .. ").parentElement.matches('.rests')", false)
      end
    end
    local function word(name: string, text: string)
      opens(name)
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
    -- The page names the active window only after the scroll has stopped.
    it:is("the person is there too", "its.current()", "+echo")
    it:reload()
    here("a reload stays there", "+echo")
    swipe(it, 150, 76, 0, 400)
    here("down on the tag goes up", "home.md")
    down()
    here("and back", "+echo")
    local TOP <const> = "Math.round(its.window('home.md').querySelector('.body').scrollTop)"
    beside(it, 100, 300, false, 200)
    here("a finger beside one that stays goes up", "home.md")
    it:is("the person is there now", "its.current()", "home.md")
    local top = it:get(TOP)
    beside(it, 100, 400, false, -40)
    here("a short way goes back", "home.md")
    beside(it, 100, 400, false, -200, 200, -200)
    here("three times, while the first finger stays", "+echo")
    it:is("the text has not scrolled", TOP, top)
    it:is("and no text is selected", "getSelection().isCollapsed", true)
    beside(it, 100, 400, false, 200)
    here("up again", "home.md")
    -- A program takes the text below the fingers out of the page, as a new drawing does. Here it comes back later.
    it:js("() => addEventListener('touchmove', () => { const body = its.window('home.md').querySelector('.body'), all = [...body.childNodes]; body.replaceChildren(); setTimeout(() => body.replaceChildren(...all), 300); }, {once: true, capture: true})")
    beside(it, 100, 400, false, -200)
    here("a text that goes away below the fingers", "+echo")
    word("+echo", "Del")
    it:is("a finger on Del, no keyboard", "[!!its.window('+echo'), document.activeElement.className === 'tag']", { false, false })
    -- The page goes to a window that comes within five seconds of the press. On a machine with too much work, the first start of List takes longer,
    -- so it has started once before.
    it:line("page", "List")
    it:text("+List", "home.md")
    it:command("+List", "Del")
    it:is("List is closed", "!!its.window('+List')", false)
    here("home alone", "home.md")
    it:line("page", "List")
    here("List lists the windows", "+List")
    assert(it.page:tap(it:part("+List", ".body a", "home.md")))
    here("a press goes there", "home.md")
    -- A comment on what is selected.
    it:js("() => { const all = getSelection(); all.removeAllRanges(); all.addRange(its.words('home.md', 'This page')); }")
    opens("home.md")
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
    it:line("page", "List")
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
    it:command("home.md", "Source")
    it:is("the source", "its.field('home.md').checkVisibility({visibilityProperty: true})", true)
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

--- A tablet shows the windows of a column below each other. There, too, a finger beside one that stays goes through them.
local function test_a_tablet()
  Page.run({ width = 1100, height = 800, phone = true }, function(it: Page)
    for _, name in ipairs({ "a.txt", "b.txt" }) do
      it:line("page", "New " .. name)
      it:is("the new window is active", "its.current()", name)
    end
    it:still()
    local names = assert(Json.array_of(it:get("its.names()")))
    assert(#names == 3, tostring(#names))
    -- The first finger chooses the window below it, as each press does.
    local function on(name: Json.Value, ...: number)
      local at = it:at("name => its.middle(its.window(name))", name)
      beside(it, 100, at.y, false, ...)
    end
    on(names[1]!, -100)
    it:is("one swipe goes to the next one", "its.current()", names[2]!)
    it:is("it has half of the column or more", "(it => it.offsetHeight / it.parentElement.clientHeight >= .45)(document.querySelector('.window.current'))", true)
    on(names[1]!, -100, -100)
    it:is("two swipes beside the same finger", "its.current()", names[3]!)
    it:is("no text has the keyboard", "document.activeElement.matches('textarea, .tag')", false)
    on(names[3]!, -40)
    it:is("a short way goes back", "its.current()", names[3]!)
    beside(it, 100, it:at("name => its.middle(its.window(name))", names[3]!).y, true, 100)
    it:is("and up", "its.current()", names[2]!)
    -- Two fingers that arrive together are for the map.
    for n = 0, 7 do
      assert(it.page:fingers({ { x = 200 + n * 25, y = 300 }, { x = 800 - n * 25, y = 300 } }))
    end
    assert(it.page:fingers({}))
    it:is("the map", MAP, 1)
  end)
end

--- The rendered text keeps its place behind the source. A tap in the source does not meet the words that were selected there.
local function test_a_tap_in_the_source_meets_no_hidden_words()
  Page.run({ width = 393, height = 659, scale = 3, phone = true }, function(it: Page)
    it:put("t.md", "# Soup\n\n# Bread\n\n# Tea\n\nSee [a](some/long/x.md) cups here and more words follow on.\n\n" .. ("Lots of filler words here to tap on. "):rep(20) .. "\n")
    it:line("home.md", "t.md")
    it:text("t.md", "follow")
    local at = it:at("() => its.middle(its.words('t.md', 'cups'))")
    assert(it.page:tap(at))
    assert(it.page:tap(at))
    it:is("the word", "its.held('t.md')", "cups")
    it:js("document.activeElement.blur()")
    it:command("t.md", "Source")
    it:is("the word in the source", "[...CSS.highlights.get('held')].map(String).join()", "cups")
    it:is("where it shows", "[...CSS.highlights.get('held')].every(one => its.window('t.md').querySelector('.plain').contains(one.startContainer))", true)
    it:is("not where they were", "(y => { const {top, bottom} = [...CSS.highlights.get('held')][0].getBoundingClientRect(); return y < top - 10 || y > bottom + 10; })(" .. tostring(at.y) .. ")", true)
    it:js("document.activeElement.blur()")
    -- It is not the second one of two fast taps.
    assert(Clock.sleep(Clock.ms(450)))
    assert(it.page:tap(at))
    it:pause()
    it:is("a tap elsewhere", "(it => it.selectionStart === it.selectionEnd)(its.field('t.md'))", true)
  end)
end

--- The window of a program has the height of its rendered text each time that it shows it.
local function test_the_height_of_an_output()
  Page.run({}, function(it: Page)
    local HIGH <const>, SHOWN <const> = "its.window('+printf').style.maxHeight", "(it => !it.hidden && it.scrollHeight <= it.clientHeight + 1)(its.window('+printf').querySelector('.body'))"
    for _, text in ipairs({ "One.\\n\\n\\n\\n\\n\\n\\n\\n\\ntwo\\n", "# T\\n\\none\\n\\ntwo\\n\\n- a\\n- last\\n" }) do
      it:line("home.md", "printf '" .. text .. "'")
      -- The window has the text of the first line until the second one runs.
      local last = if text:find("last", 1, true) ~= nil then "last" else "two" end
      it:text("+printf", last)
      -- The body keeps the last rendered text until the new one comes.
      local RENDERED <const> = "(it => !it.hidden && it.innerText.includes('" .. last .. "'))(its.window('+printf').querySelector('.body'))"
      it:line("home.md", "echo view > " .. it:files("+printf") .. "/ctl")
      it:is("the rendered text", RENDERED, true)
      it:pause()
      it:is("all of it shows", SHOWN, true)
      local high = it:get(HIGH)
      it:line("home.md", "echo source > " .. it:files("+printf") .. "/ctl")
      it:is("the source", "its.window('+printf').querySelector('.body').hidden", true)
      it:line("home.md", "echo view > " .. it:files("+printf") .. "/ctl")
      it:pause()
      it:is("all of it shows again", SHOWN, true)
      it:is("as high as before", HIGH, high)
      it:line("home.md", "echo source > " .. it:files("+printf") .. "/ctl")
    end
  end)
end
