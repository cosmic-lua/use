local Clock = require("cosmic.clock")
local Page = require("tests.page")
local Browser = require("cosmic.browser")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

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

--- Columns change places by a drag, also those that were out of view.
local function drag_a_column(it: Page)
  more(it, 4)
  it:js("its.all('.column > .line .tag').forEach((it, n) => { it.textContent = `c${n} |`; it.dispatchEvent(new Event('input')); })")
  local NAMES <const> = "its.all('.column > .line .tag').map(it => it.textContent.slice(0, 2)).join()"
  local function drag(n: integer, x: number, wanted: string)
    it:drag(it:at("n => its.middle(its.all('.column > .line .handle')[n])", n), { x = x, y = 300 }, function()
      it:is("during the drag", NAMES, wanted)
      -- After a layout that is not for the drag, the page asks for that of the drag again.
      it:js("() => { let n = 0; its.machine.addEventListener('message', ({data}) => { if (data.kind === 'layout') n = data.tries ? n && 2 : 1; its.again = n; }); }")
      it:js("async by => { const {write} = await import('/page/machine.js'); write('page/ctl', `turn ${by}`); write('page/ctl', `turn ${-by}`); }", if n == 0 then 1 else -1 end)
      it:is("it goes on", "[its.again, " .. NAMES .. "]", { 2, wanted })
    end)
  end
  it:click(number(it, 1))
  seen(it, "the first columns", "1,2")
  drag(0, 800, "c1,c0,c2,c3,c4")
  it:is("the first to the right", NAMES, "c1,c0,c2,c3,c4")
  it:click(number(it, 5))
  seen(it, "the last columns", "4,5")
  drag(4, 200, "c1,c0,c2,c4,c3")
  it:is("the last one to the left", NAMES, "c1,c0,c2,c4,c3")
  it:reload()
  it:is("after a reload", NAMES, "c1,c0,c2,c4,c3")
end

--- With the Command key, a scroll to the side goes to the next column. static/home/tests/view_test.tl has the other ways.
local function a_scroll_goes_to_the_next_column(it: Page)
  more(it, 2)
  it:press("Control+1")
  seen(it, "the first columns", "1,2")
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
  it:press("Control+1")
  seen(it, "the first two of five", "1,2")
  swipe(it, { { 4, 0 }, { 14, 0 }, { 40, 0 }, { 85, 0 }, { 150, 0 }, { 190, 0 }, { 200, 0 }, { 180, 0 }, { 90, 0 }, { 40, 0 }, { 10, 0 } })
  seen(it, "a strong swipe", "2,3")
  it:press("Control+1")
  seen(it, "the first two again", "1,2")
  -- A scroll on the tag of the page does nothing.
  assert(it.page:move(20, 10))
  assert(it.page:wheel(60))
  it:pause()
  it:is("the page stays", "[scrollY, document.body.scrollTop, document.querySelector('.page').scrollTop, getComputedStyle(document.documentElement).overflowY, getComputedStyle(document.documentElement).overscrollBehaviorY]", { 0, 0, 0, "hidden", "none" })
  -- Code that is wider than its window scrolls alone, also at its end.
  it:js([[() => {
    const code = document.createElement('div'), wide = document.createElement('div'); code.id = 'wide';
    code.style.cssText = 'position: fixed; left: 100px; top: 300px; width: 200px; height: 60px; overflow-x: auto; z-index: 9'; wide.style.cssText = 'width: 900px; height: 40px';
    code.append(wide); document.querySelector('.column').append(code);
  }]])
  it:still()
  assert(it.page:move(200, 320))
  assert(it.page:wheel(0, 150))
  it:is("the code scrolls", "document.querySelector('#wide').scrollLeft", 150)
  for _, x in ipairs({ 900, 900, 300 }) do
    assert(it.page:wheel(0, x))
  end
  it:pause()
  seen(it, "the columns stay at the end of the code", "1,2")
  it:js("document.querySelector('#wide').remove()")
end

--- The numbers of the columns take a click and a window, and show what a program in a column out of view reports.
local function the_numbers_of_the_columns(it: Page)
  it:line("home.md", "New a.txt")
  it:window("a.txt")
  it:line("a.txt", "Move 2")
  seen(it, "a window moves to a new column", "1,2")
  more(it, 1)
  it:click(number(it, 1))
  seen(it, "a click on a number", "1,2")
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
  drag("a.txt", 3)
  it:is("a drag to a number", "its.order()", "home.md//a.txt")
  it:press("Control+3")
  seen(it, "the last columns", "2,3")
  drag("a.txt", 4)
  it:is("a drag to a new column", "its.order()", "home.md///a.txt")
  it:press("Control+1")
  seen(it, "the first columns", "1,2")
  it:put("asks.sh", "echo waits Which > /mnt/acme/$winid/status; echo x; sleep 100")
  it:starts("true; sh asks.sh", 3)
  it:is("a sign on the number", "(it => [it.dataset.state, it.offsetWidth, it.ariaLabel.startsWith('3: ') && it.ariaLabel.endsWith('+true waits for you')])(document.querySelector('.numbers > [data-n=\"3\"]'))", { "waits", 24, true })
  seen(it, "the view stays", "1,2")
  -- The handle of the window shows it too, and the tag has only the words and the time.
  it:is("a sign on the handle", "(it => [it.dataset.state, it.title.includes(': +true waits for you.')])(its.window('+true').querySelector('.handle'))", { "waits", true })
end

--- A person scrolls to the last columns, and a program deletes them before it hears of that. No answer comes then, and the page still goes where the
--- program says.
local function the_columns_of_a_scroll_go(it: Page)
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
end

--- With the Command key, a scroll goes through the windows of a column.
local function a_scroll_goes_through_the_windows(it: Page)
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
  -- A scroll that ends too early moves the windows a little, and they go back. They move once the program has answered, which takes
  -- longer on a slow machine, so the scroll goes on until then.
  it:js([=[() => {
    const all = its.all('.column')[0].querySelectorAll('.window'), high = () => [...all].map(it => it.getBoundingClientRect().height), from = high(); let most = 0;
    its.moved = undefined;
    const look = () => { const far = Math.max(...high().map((one, n) => Math.abs(one - from[n]))); most = Math.max(most, far); its.moved = [most > 5, far < 1]; if (!its.moved.every(Boolean)) requestAnimationFrame(look); };
    const to = document.elementFromPoint(200, 350), scroll = y => to.dispatchEvent(new WheelEvent('wheel', {deltaY: y, metaKey: true, clientX: 200, clientY: 350, bubbles: true, cancelable: true}));
    let y = 1; const on = () => { if (most <= 5) { scroll(y = -y); setTimeout(on, 30); } };
    look(); scroll(30); scroll(30); on();
  }]=])
  it:is("the windows follow a short scroll and go back", "its.moved", { true, true })
  active("it changes nothing", 1)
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
end

--- A size that the person gives with the pointer replaces `all`, `tag` and `share`.
local function a_drag_ends_a_given_size(it: Page)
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
end

--- The tag of a column stands above its windows. Short output is not scrolled.
local function the_tag_of_a_column(it: Page)
  it:is("it stands between the tag of the page and the windows", "(({top, bottom}) => [top >= document.querySelector('.page > .line').getBoundingClientRect().bottom - 1, bottom - top > 20, Math.abs(bottom - its.window('home.md').getBoundingClientRect().top) < 2])(document.querySelector('.column > .line').getBoundingClientRect())", { true, true, true })
  -- Empty lines at the end count too, so that no scrollbar appears.
  for _, line in ipairs({ "seq 7", "printf 'a\\n\\n\\n'" }) do
    it:line("home.md", line)
    local name = "+" .. (line:match("^%a+") or "")
    it:over(name)
    it:still()
    it:is(line .. " is not scrolled", "(it => [it.value.length > 3, it.scrollTop, it.scrollHeight <= it.clientHeight])(its.field('" .. name .. "'))", { true, 0, true })
  end
end

--- The source keeps its place while the rendered text shows, also if the width changes in that time.
local function the_source_keeps_its_place_for_another_width(it: Page)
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
end

--- A tag that gets another row while the person types lies over the text, and no letter below it moves. When the person leaves the tag, the covered lines show.
local function a_long_tag_covers_the_text(it: Page)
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
end

--- `Map` shows all columns of a page that is wider than what shows, and goes into the one that a person clicks.
local function the_map(it: Page)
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
end

--- A drag of the line between two columns divides their space, and a new column has the cursor.
local function the_line_between_two_columns(it: Page)
  more(it, 1)
  it:is("the cursor is in the new tag", "document.activeElement === its.all('.column > .line .tag').at(-1)", true)
  local WIDTHS <const> = "its.all('.column').map(it => Math.round(it.getBoundingClientRect().width)).join()"
  it:drag(it:at("() => { const {x} = its.all('.column')[1].getBoundingClientRect(); return {x, y: 400}; }"), { x = 470, y = 400 }, function()
    it:is("during the drag", WIDTHS, "470,530")
  end)
  it:is("other widths", WIDTHS, "470,530")
  it:reload()
  it:is("also after a reload", WIDTHS, "470,530")
end

--- Drags in the map: a window to an empty column, and a whole column by its bar. phone_test.tl drops a window below another one.
local function drag_in_the_map(it: Page)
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
  local function column(n: integer, down: integer): Browser.Point
    return it:at("(n, down) => { const {x, y, width} = its.all('.column')[n].getBoundingClientRect(); return {x: x + width / 2, y: y + down}; }", n, down)
  end
  it:drag(middle("home.md"), column(3, 60))
  it:is("to an empty column", ORDER, "/+echo//home.md/")
  it:drag(column(3, -10), it:at("() => { const {x, y} = its.all('.column')[0].getBoundingClientRect(); return {x: x + 5, y: y + 100}; }"))
  it:is("a column by its bar", ORDER, "home.md//+echo//")
  it:drag(middle("home.md"), { x = 700, y = 300 }, function() it:press("Escape") end)
  it:pause()
  it:is("Escape ends only the drag", "[" .. ORDER .. ", " .. MAP .. "]", { "home.md//+echo//", 1 })
  it:click(middle("home.md"))
  it:is("a click still goes in", "[" .. MAP .. ", its.current()]", { 0, "home.md" })
end

local function test_columns()
  Page.run({}, function(it: Page)
    it:step("the tag of a column", the_tag_of_a_column)
    it:step("a long tag covers the text", a_long_tag_covers_the_text)
    it:step("drag a column", drag_a_column)
    it:step("a scroll goes to the next column", a_scroll_goes_to_the_next_column)
    it:step("the numbers of the columns", the_numbers_of_the_columns)
    it:step("the columns of a scroll go", the_columns_of_a_scroll_go)
  end)
end

local function test_the_map_of_the_columns()
  Page.run({}, function(it: Page)
    it:step("the map", the_map)
    it:step("drag in the map", drag_in_the_map)
  end)
end

local function test_windows_of_a_column()
  Page.run({}, function(it: Page)
    it:step("the line between two columns", the_line_between_two_columns)
    it:step("a scroll goes through the windows", a_scroll_goes_through_the_windows)
    it:step("a drag ends a given size", a_drag_ends_a_given_size)
    it:step("the source keeps its place for another width", the_source_keeps_its_place_for_another_width)
  end)
end
