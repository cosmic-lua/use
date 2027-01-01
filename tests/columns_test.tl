local Clock = require("cosmic.clock")
local Page = require("tests.page")
local Browser = require("cosmic.browser")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

local MAP <const> = "its.all('html.map').length"

--- Makes `count` columns more.
local function more(it: Page, count: integer)
  for _ = 1, count do
    local now = assert(Json.integer_of(it:get("its.all('.column').length")))
    it:hit("Newcol")
    it:is("a new column", "its.all('.column').length", now + 1)
  end
end

--- The numbers of the columns in view, from left to right, once they fill the page and the buttons at the top show the same.
local SEEN <const> = [[(() => {
  const room = document.querySelector('.page > .parts').getBoundingClientRect(), at = it => it.getBoundingClientRect();
  const all = its.all('.column').filter(it => at(it).right > room.left + 2 && at(it).left < room.right - 2).sort((a, b) => at(a).left - at(b).left);
  const numbers = all.map(it => it.dataset.n), lit = its.all('.numbers > .seen').map(it => it.textContent);
  return numbers.join() + (Math.abs(at(all[0]).left - room.left) < 2 && Math.abs(at(all.at(-1)).right - room.right) < 2 ? '' : ' askew') + (numbers.toSorted().join() === lit.toSorted().join() ? '' : ` but the numbers ${lit}`);
})()]]

--- Waits until the page shows the columns `numbers`, and nothing moves.
local function seen(it: Page, what: string, numbers: string)
  it:is(what, SEEN, numbers)
  it:still()
  it:is(what .. ", at rest", SEEN, numbers)
end

--- Returns the middle of the number `n` at the top of the page.
local function number(it: Page, n: integer): Browser.Point
  return it:at("n => its.middle(document.querySelector(`.numbers > [data-n=\"${n}\"]`))", n)
end

--- The steps of a scroll with the Command key over the first window in view, all at once. Steps that come more than 0.12 s apart are several scrolls, and
--- a slow computer can need that time between two steps of the browser's own. With `bare`, the key is down only after so many steps.
local function swipe(it: Page, steps: {{number}}, bare?: integer)
  local all: mut {Json.Value} = {}
  for i, one in ipairs(steps) do
    all[i] = { x = one[1]!, y = one[2]! }
  end
  it:js("(steps, bare) => { const to = document.elementFromPoint(200, 350); steps.forEach(({x, y}, n) => to.dispatchEvent(new WheelEvent('wheel', {deltaX: x, deltaY: y, metaKey: n >= bare, clientX: 200, clientY: 350, bubbles: true, cancelable: true}))); }", Json.array(all), bare or 0)
  it:still()
end

--- The cursor is in the tag of a new column, and a line there opens a file in it.
local function test_type_in_a_new_column()
  Page.run({}, function(it: Page)
    more(it, 1)
    it:is("the cursor", "document.activeElement === its.all('.column > .line .tag').at(-1)", true)
    it:type("New a.txt")
    it:press("Enter")
    it:window("a.txt")
    it:is("its column", "its.order()", "home.md/a.txt")
    -- A third column brings its place into view, and the cursor does not scroll the page.
    more(it, 1)
    seen(it, "the new column", "2,3")
    it:is("the cursor again", "document.activeElement === its.all('.column > .line .tag').at(-1)", true)
    it:press("Control+,")
    seen(it, "the new column goes out of view", "1,2")
    it:is("and the cursor goes to a window", "document.activeElement.closest('.window') !== null", true)
  end)
end

--- Columns change places by a drag, also those that were out of view.
local function test_drag_a_column()
  Page.run({}, function(it: Page)
    more(it, 4)
    it:js("its.all('.column > .line .tag').forEach((it, n) => { it.textContent = `c${n} |`; it.dispatchEvent(new Event('input')); })")
    local NAMES <const> = "its.all('.column > .line .tag').map(it => it.textContent.slice(0, 2)).join()"
    local function drag(n: integer, x: number)
      it:drag(it:at("n => its.middle(its.all('.column > .line .handle')[n])", n), { x = x, y = 300 })
    end
    it:click(number(it, 1))
    seen(it, "the first columns", "1,2")
    drag(0, 800)
    it:is("the first to the right", NAMES, "c1,c0,c2,c3,c4")
    it:click(number(it, 5))
    seen(it, "the last columns", "4,5")
    drag(4, 200)
    it:is("the last one to the left", NAMES, "c1,c0,c2,c4,c3")
    it:reload()
    it:is("after a reload", NAMES, "c1,c0,c2,c4,c3")
  end)
end

--- More columns than the page shows wait at its sides. They come into view by their numbers, by a step, by a scroll and by a jump.
local function test_columns_out_of_view()
  Page.run({}, function(it: Page)
    it:is("one column has no numbers", "document.querySelector('.numbers').checkVisibility()", false)
    it:line("home.md", "New a.txt")
    it:window("a.txt")
    it:line("a.txt", "Move 2")
    seen(it, "a window moves to a new column", "1,2")
    it:line("home.md", "New b.txt")
    it:window("b.txt")
    it:line("b.txt", "Move 3")
    it:is("its column", "its.order()", "home.md/a.txt/b.txt")
    seen(it, "the third column waits", "1,2")
    it:is("a window in view is active", "its.current()", "home.md")
    it:press("Control+3")
    seen(it, "by a key", "2,3")
    it:is("its window is active", "its.current()", "b.txt")
    it:type("words")
    it:text("b.txt", "words")
    it:press("Control+.")
    seen(it, "nothing is at the right of the last", "2,3")
    it:is("its window stays active", "its.current()", "b.txt")
    it:press("Control+,")
    seen(it, "to the left", "1,2")
    it:is("one in view is active", "its.current()", "home.md")
    it:press("Control+,")
    seen(it, "nothing is at the left of the first", "1,2")
    it:click(number(it, 3))
    seen(it, "a click on a number", "2,3")
    it:press("Control+1")
    seen(it, "to the first", "1,2")
    it:js("history.back()")
    seen(it, "Back", "2,3")
    it:press("Control+1")
    seen(it, "and the first again", "1,2")
    local function wheel(what: string, x: integer, numbers: string)
      assert(it.page:move(300, 400))
      assert(it.page:wheel(0, x))
      seen(it, what, numbers)
    end
    -- Without the Command key, a scroll to the side moves nothing.
    wheel("a scroll to the side", 500, "1,2")
    for _ = 1, 10 do
      assert(it.page:wheel(100, 90))
    end
    it:pause()
    seen(it, "a scroll down and to the side", "1,2")
    assert(it.page:key_down("Meta"))
    wheel("a scroll to the right", 500, "2,3")
    wheel("not beyond the last", 500, "2,3")
    wheel("a scroll back", -500, "1,2")
    wheel("not beyond the first", -500, "1,2")
    wheel("a short scroll goes back", 60, "1,2")
    assert(it.page:key_up("Meta"))
    -- The steps of a strong swipe grow after the view has moved, and it still moves by one column.
    more(it, 2)
    seen(it, "five columns", "4,5")
    it:press("Control+1")
    seen(it, "the first two", "1,2")
    swipe(it, { { 4, 0 }, { 14, 0 }, { 40, 0 }, { 85, 0 }, { 150, 0 }, { 190, 0 }, { 200, 0 }, { 180, 0 }, { 90, 0 }, { 40, 0 }, { 10, 0 } })
    seen(it, "a strong swipe", "2,3")
    it:command("column 5", "Delcol")
    it:command("column 4", "Delcol")
    it:is("three columns", "its.all('.column').length", 3)
    -- A scroll on the tag of the page does nothing.
    assert(it.page:move(20, 10))
    assert(it.page:wheel(60))
    it:pause()
    it:is("the page stays", "[scrollY, document.body.scrollTop, document.querySelector('.page').scrollTop, getComputedStyle(document.documentElement).overflowY, getComputedStyle(document.documentElement).overscrollBehaviorY]", { 0, 0, 0, "hidden", "none" })
    it:press("Control+2")
    seen(it, "in view, with the next one", "2,3")
    -- A drag to a number, and to the sign for a new column.
    local function drag(name: string, n: integer)
      local from = it:at("name => its.middle(its.window(name).querySelector('.handle'))", name)
      assert(it.page:move(from.x, from.y))
      assert(it.page:hold())
      -- The sign for a new column shows during the drag, and moves the numbers.
      assert(it.page:move(from.x + 40, from.y + 40, 3))
      local to = number(it, n)
      assert(it.page:move(to.x, to.y, 5))
      assert(it.page:release())
    end
    drag("a.txt", 1)
    it:is("to a number", "its.order()", "home.md+a.txt//b.txt")
    -- In its column, only the order changes, and with it the letters.
    it:press("Control+1")
    seen(it, "the first columns", "1,2")
    it:still()
    it:drag(it:at("() => its.middle(its.window('a.txt').querySelector('.handle'))"), it:at("() => { const {x, y} = its.middle(its.window('home.md').querySelector('.handle')); return {x: x + 40, y: y - 6}; }"))
    it:is("above the other one", "its.order()", "a.txt+home.md//b.txt")
    it:is("their letters", "['a.txt', 'home.md'].map(name => its.window(name).querySelector('.handle').textContent).join()", "a,b")
    it:press("Control+3")
    seen(it, "the last columns again", "2,3")
    drag("b.txt", 4)
    it:is("to a new column", "its.order()", "a.txt+home.md///b.txt")
    -- What a program reports in a column out of view shows on its number.
    it:press("Control+1")
    seen(it, "the first again", "1,2")
    it:put("asks.sh", "echo waits Which > /mnt/acme/$winid/status; echo x; sleep 100")
    it:starts("true; sh asks.sh", 3)
    it:is("a sign on the number", "(it => [it.dataset.state, it.offsetWidth, it.ariaLabel.startsWith('3: ') && it.ariaLabel.endsWith('+true waits for you')])(document.querySelector('.numbers > [data-n=\"3\"]'))", { "waits", 24, true })
    seen(it, "the view stays", "1,2")
    -- The handle of the window shows it too, and the tag has only the words and the time.
    it:is("a sign on the handle", "(it => [it.dataset.state, it.title.includes(': +true waits for you.')])(its.window('+true').querySelector('.handle'))", { "waits", true })
    it:line("home.md", "printf x; echo works 40% Push > /mnt/acme/$winid/status; sleep 100")
    it:is("a program that works", "its.window('+printf')?.querySelector('.handle').dataset.state", "works")
  end)
end

--- A person scrolls to the last columns, and a program deletes them before it hears of that. No answer comes then, and the page still goes where the
--- program says.
local function test_the_columns_of_a_scroll_go()
  Page.run({}, function(it: Page)
    more(it, 4)
    it:press("Control+1")
    seen(it, "the first columns", "1,2")
    -- The last two columns go just before the page tells where it is.
    it:js([[() => {
      const {postMessage} = Worker.prototype;
      Worker.prototype.postMessage = function(what, ...more) {
        if (what.data === 'first') { Worker.prototype.postMessage = postMessage; for (const id of its.columns.slice(-2).reverse()) postMessage.call(this, {n: what.n, path: `${id}/ctl`, data: 'delcol'}); }
        return postMessage.call(this, what, ...more);
      };
      const strip = document.querySelector('.page > .parts'); strip.scrollLeft = strip.scrollWidth;
    }]])
    it:is("three columns", "its.all('.column').length", 3)
    it:still()
    it:press("Control+1")
    seen(it, "the first columns again", "1,2")
    it:press("Control+3")
    seen(it, "the last columns", "2,3")
  end)
end

--- With the Command key, a scroll goes through the windows of a column.
local function test_a_scroll_goes_through_the_windows()
  Page.run({}, function(it: Page)
    for _, name in ipairs({ "a.txt", "b.txt", "c.txt" }) do
      it:line("page", "New " .. name)
      it:is("the new window is active", "its.current()", name)
    end
    it:still()
    local order = assert(Json.array_of(it:get("its.names()")))
    assert(#order == 4, tostring(#order))
    local function active(what: string, n: integer)
      it:is(what, "its.current()", order[n]!)
    end
    local at = assert(math.tointeger(assert(Json.number_of(it:get("its.names().indexOf(its.current())"))))) + 1
    for n = at - 1, 1, -1 do
      swipe(it, { { 0, -100 } })
      active("up", n)
      assert(Clock.sleep(Clock.ms(200)))
    end
    swipe(it, { { 0, -100 } })
    active("nothing is above it", 1)
    local SHARE <const> = "(it => it.offsetHeight / it.parentElement.clientHeight >= .45)(document.querySelector('.window.current'))"
    it:is("it has half of the column or more", SHARE, true)
    assert(Clock.sleep(Clock.ms(200)))
    swipe(it, { { 0, 5 }, { 0, 20 }, { 0, 60 }, { 0, 90 }, { 0, 60 }, { 0, 30 }, { 0, 10 }, { 0, 3 } })
    active("one swipe goes to the next one", 2)
    it:is("which has two thirds of the column", (SHARE:gsub("%.45", ".6")), true)
    assert(Clock.sleep(Clock.ms(300)))
    swipe(it, { { 0, 100 } })
    active("one more", 3)
    assert(Clock.sleep(Clock.ms(300)))
    -- A scroll goes on as it began, whatever happens to the key.
    swipe(it, { { 0, 30 }, { 0, -60 }, { 0, -50 }, { 0, -40 } }, 1)
    it:pause()
    active("a key during a plain scroll", 3)
    -- On a narrow page, the next window comes into view.
    assert(it.page:resize(500, 700))
    it:still()
    assert(Clock.sleep(Clock.ms(300)))
    swipe(it, { { 0, -100 } })
    it:is("on a narrow page, it is in view", "Math.abs(document.querySelector('.window.current').getBoundingClientRect().top - document.querySelector('.column > .parts').getBoundingClientRect().top) < 3", true)
  end)
end

--- A size that the person gives with the pointer replaces `all`, `tag` and `share`.
local function test_a_drag_ends_a_given_size()
  Page.run({}, function(it: Page)
    it:line("page", "New a.txt")
    it:window("a.txt")
    it:still()
    local HEIGHT <const> = "name => Math.round(its.window(name).getBoundingClientRect().height)"
    local function height(name: string): number
      return assert(Json.number_of(it:get(HEIGHT, name)))
    end
    local lower = assert(Json.string_of(it:get("its.names()[1]")))
    -- The clicks on the handle: all of the column, its share, only its tag.
    local share <const> = tostring(height(lower))
    for _, its in ipairs({ { "all of the column", "> " .. share .. " + 100" }, { "its share", "=== " .. share }, { "only its tag", "< 60" } }) do
      it:click(it:at("name => its.middle(its.window(name).querySelector('.handle'))", lower))
      it:is(its[1]!, "(" .. HEIGHT .. ")('" .. lower .. "') " .. its[2]!, true)
      it:still()
    end
    local at = it:at("name => { const {x, y, width} = its.window(name).getBoundingClientRect(); return {x: x + width / 2, y}; }", lower)
    it:drag(at, { x = at.x, y = at.y - 200 })
    it:still()
    it:pause()
    local now = height(lower)
    assert(now > 180, "after the drag of the line: " .. tostring(now))
  end)
end

--- The number of columns in view and their widths, which stay after a restart and on a page that was narrow for a time.
local function test_how_many_columns_show()
  Page.run({}, function(it: Page)
    local WIDTHS <const> = "its.all('.column').map(it => it.getBoundingClientRect()).filter(({left, right}) => left > -5 && right < innerWidth + 5).sort((a, b) => a.left - b.left).map(it => Math.round(it.width)).join()"
    more(it, 3)
    seen(it, "two columns", "3,4")
    it:line("page", "Show 3 Columns")
    seen(it, "three columns", "2,3,4")
    it:press("Control+,")
    seen(it, "three to the left", "1,2,3")
    it:line("page", "Show 1 Column")
    seen(it, "one column", "1")
    it:press("Control+4")
    seen(it, "the last one", "4")
    it:line("page", "Show 2 Columns")
    seen(it, "two again", "3,4")
    it:drag(it:at("() => { const {x} = its.all('.column')[3].getBoundingClientRect(); return {x, y: 400}; }"), { x = 470, y = 400 })
    it:is("other widths", WIDTHS, "470,530")
    it:restart()
    seen(it, "after a restart", "3,4")
    it:is("the same widths", WIDTHS, "470,530")
    assert(it.page:resize(500, 700))
    seen(it, "a narrow page", "3")
    assert(it.page:resize(1000, 700))
    seen(it, "a wide page", "3,4")
    it:is("the widths again", WIDTHS, "470,530")
    it:command("column 3", "Delcol")
    seen(it, "without the first in view", "2,3")
    it:command("column 3", "Delcol")
    seen(it, "all fit, in the order of the numbers", "1,2")
    -- Code that is wider than its window scrolls alone, also at its end.
    more(it, 1)
    it:click(number(it, 1))
    seen(it, "the first of three", "1,2")
    it:js([[() => {
      const code = document.createElement('div'), wide = document.createElement('div'); code.id = 'wide';
      code.style.cssText = 'position: fixed; left: 100px; top: 300px; width: 200px; height: 60px; overflow-x: auto; z-index: 9'; wide.style.cssText = 'width: 900px; height: 40px';
      code.append(wide); document.querySelector('.column').append(code);
    }]])
    it:still()
    assert(it.page:move(200, 320))
    assert(it.page:wheel(0, 150))
    it:is("the code scrolls", "document.querySelector('#wide').scrollLeft", 150)
    seen(it, "and the columns stay", "1,2")
    for _, x in ipairs({ 900, 900, 300 }) do
      assert(it.page:wheel(0, x))
    end
    it:pause()
    seen(it, "also at the end of the code", "1,2")
  end)
end

--- The tag of a column stands above its windows. Short output is not scrolled.
local function test_the_tag_of_a_column()
  Page.run({}, function(it: Page)
    it:is("it stands between the tag of the page and the windows", "(({top, bottom}) => [top >= document.querySelector('.page > .line').getBoundingClientRect().bottom - 1, bottom - top > 20, Math.abs(bottom - its.window('home.md').getBoundingClientRect().top) < 2])(document.querySelector('.column > .line').getBoundingClientRect())", { true, true, true })
    -- Empty lines at the end count too, so that no scrollbar appears.
    for _, line in ipairs({ "seq 7", "printf 'a\\n\\n\\n'" }) do
      it:line("home.md", line)
      local name = "+" .. (line:match("^%a+") or "")
      it:over(name)
      it:still()
      it:is(line .. " is not scrolled", "(it => [it.value.length > 3, it.scrollTop, it.scrollHeight <= it.clientHeight])(its.field('" .. name .. "'))", { true, 0, true })
    end
  end)
end

--- The source keeps its place while the rendered text shows, also if the width changes in that time.
local function test_the_source_keeps_its_place_for_another_width()
  Page.run({}, function(it: Page)
    local all: mut {string} = {}
    for n = 1, 80 do
      all[#all + 1] = "## Head " .. tostring(n) .. "\n\n" .. ("Some words of a paragraph that takes several lines. "):rep(8)
    end
    it:put("long.md", table.concat(all, "\n\n") .. "\n")
    it:line("home.md", "win plumb long.md")
    it:is("the text", "!!its.words('long.md', 'Head 80')", true)
    it:command("long.md", "Source")
    it:is("the source", "its.field('long.md').checkVisibility({visibilityProperty: true})", true)
    it:js("() => { its.field('long.md').scrollTop = 3000; }")
    local FIRST <const> = "(it => { const {left, top} = it.getBoundingClientRect(), {offset} = document.caretPositionFromPoint(left + 40, top + 30); return it.value.slice(0, offset).split('## Head ').length; })(its.field('long.md'))"
    it:still()
    local before = it:get(FIRST)
    assert(before is number and before > 5, tostring(before))
    it:command("long.md", "View")
    it:is("the rendered text", "its.window('long.md').querySelector('.body').checkVisibility({visibilityProperty: true})", true)
    assert(it.page:resize(700, 700))
    it:still()
    it:command("long.md", "Source")
    it:is("the source again", "its.field('long.md').checkVisibility({visibilityProperty: true})", true)
    it:is("the same first line", FIRST, before)
  end)
end

--- A tag that gets another row while the person types lies over the text, and no letter below it moves. When the person leaves the tag, the covered lines show.
local function test_a_long_tag_covers_the_text()
  Page.run({}, function(it: Page)
    local PLACES <const> = "[...document.querySelectorAll('.window .body h1, .window .body p')].slice(0, 4).map(one => Math.round(one.getBoundingClientRect().top))"
    local TALL <const> = "document.querySelector('.window > .line').offsetHeight > 40"
    local before = it:get(PLACES)
    it:js("its.cursor('home.md', -1)")
    it:type(("words "):rep(40))
    it:is("the tag has more rows", TALL, true)
    it:is("the text stays", PLACES, before)
    it:js("document.querySelector('.window').style.minHeight = '900px'")
    it:is("a taller window shows its text to the end", "(({firstChild: line, clientHeight, style}) => parseInt(style.getPropertyValue('--rest')) - clientHeight + line.offsetHeight + parseInt(getComputedStyle(line).marginBottom))(document.querySelector('.window'))", 0)
    it:js("document.querySelector('.window').style.minHeight = ''")
    it:js("document.querySelector('.window .body').focus()")
    it:is("the first line is below the tag", "document.querySelector('.window .body').getBoundingClientRect().top >= document.querySelector('.window > .line').getBoundingClientRect().bottom - 1", true)
  end)
end

--- `Map` shows all columns of a page that is wider than what shows, and goes into the one that a person clicks.
local function test_the_map()
  Page.run({}, function(it: Page)
    local INSIDE <const> = "its.all('.window').map(it => { const {left, right} = it.getBoundingClientRect(); return left > -3 && right < innerWidth + 3; })"
    it:line("home.md", "echo hi")
    it:text("+echo", "hi\n")
    more(it, 3)
    it:is("columns stay readable", "its.all('.column').every(it => it.getBoundingClientRect().width >= 319)", true)
    seen(it, "the new column is in sight", "4,5")
    it:is("home.md is out of sight", INSIDE .. "[0]", false)
    local was = it:get("document.querySelector('.page > .parts').scrollLeft")
    it:hit("Map")
    it:is("all in the map", "[" .. INSIDE .. ".every(Boolean), " .. MAP .. "]", { true, 1 })
    it:press("Escape")
    it:is("Escape goes back", "[" .. MAP .. ", document.querySelector('.page > .parts').scrollLeft]", { 0, was })
    -- The view can move while the map is open. Escape goes to the active window.
    it:click(number(it, 1))
    seen(it, "the first columns", "1,2")
    it:line("home.md", "sleep 3; echo 'do page column 4' > /mnt/acme/screens/main/ctl")
    it:hit("Map")
    it:is("the map again", MAP, 1)
    assert(Clock.sleep(Clock.seconds(5)))
    it:press("Escape")
    it:is("the active window shows", "[" .. MAP .. ", (({left, right}) => left > -3 && right < innerWidth + 3)(document.querySelector('.window.current').getBoundingClientRect())]", { 0, true })
    it:hit("Map")
    it:is("the map", MAP, 1)
    it:click(it:at("() => its.middle(its.window('home.md'))"))
    it:is("into home.md", "[" .. MAP .. ", " .. INSIDE .. "[0], its.current()]", { 0, true, "home.md" })
    it:line("home.md", "echo 'do page map' > /mnt/acme/screens/main/ctl")
    it:is("a program does it", MAP, 1)
    it:still()
    it:hit("Map")
    it:is("Map again goes back", MAP, 0)
  end)
end

--- Drags in the map: a window to an empty column, below another, and a whole column.
local function test_drag_in_the_map()
  Page.run({}, function(it: Page)
    it:line("home.md", "echo hi")
    it:text("+echo", "hi\n")
    more(it, 3)
    local ORDER <const> = "its.order()"
    it:is("before", ORDER, "home.md/+echo///")
    it:hit("Map")
    it:is("the map", MAP, 1)
    local function middle(name: string): Browser.Point
      return it:at("name => its.middle(its.window(name))", name)
    end
    --- A place in the lower part of a window: a window that is dropped there goes below it.
    local function lower(name: string): Browser.Point
      return it:at("name => { const {x, y, width, height} = its.window(name).getBoundingClientRect(); return {x: x + width / 2, y: y + height * 3 / 4}; }", name)
    end
    local function column(n: integer, down: integer): Browser.Point
      return it:at("(n, down) => { const {x, y, width} = its.all('.column')[n].getBoundingClientRect(); return {x: x + width / 2, y: y + down}; }", n, down)
    end
    it:drag(middle("home.md"), column(3, 60))
    it:is("to an empty column", ORDER, "/+echo//home.md/")
    it:drag(middle("+echo"), lower("home.md"))
    it:is("below another", ORDER, "///home.md++echo/")
    it:drag(middle("home.md"), lower("+echo"))
    it:is("two change places", ORDER, "///+echo+home.md/")
    it:drag(column(3, -10), it:at("() => { const {x, y} = its.all('.column')[0].getBoundingClientRect(); return {x: x + 5, y: y + 100}; }"))
    it:is("a column by its bar", ORDER, "+echo+home.md////")
    it:drag(middle("home.md"), { x = 700, y = 300 }, function() it:press("Escape") end)
    it:pause()
    it:is("Escape ends only the drag", "[" .. ORDER .. ", " .. MAP .. "]", { "+echo+home.md////", 1 })
    it:click(middle("home.md"))
    it:is("a click still goes in", "[" .. MAP .. ", its.current()]", { 0, "home.md" })
    it:reload()
    it:is("after a reload", ORDER, "+echo+home.md////")
  end)
end
