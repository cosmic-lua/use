local Page = require("page")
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

--- Scrolls the page to `x`, or as far as it goes.
local function scroll(it: Page, x: integer)
  it:js("x => { document.querySelector('.page > .parts').scrollLeft = x; }", x)
  it:still()
end

--- Columns change places by a drag, also on a page that is scrolled to the side.
local function test_drag_a_column()
  Page.run({}, function(it: Page)
    more(it, 4)
    it:js("its.all('.column > .line .tag').forEach((it, n) => { it.textContent = `c${n} |`; it.dispatchEvent(new Event('input')); })")
    local NAMES <const> = "its.all('.column > .line .tag').map(it => it.textContent.slice(0, 2)).join()"
    local function drag(n: integer, x: number, ends?: function())
      assert(it.page:move(500, 400))
      local strip = it:at("n => { const {x, y} = its.all('.column')[n].getBoundingClientRect(); return {x: x + 60, y: y + 2}; }", n)
      assert(it.page:move(strip.x, strip.y))
      it:is("the tag of the column", "getComputedStyle(its.tag('column " .. tostring(n + 1) .. "')).opacity", "1")
      it:drag(it:at("n => its.middle(its.all('.column > .line .handle')[n])", n), { x = x, y = 300 }, ends)
    end
    scroll(it, 0)
    drag(0, 500)
    it:is("the first to the right", NAMES, "c1,c0,c2,c3,c4")
    scroll(it, 9999)
    drag(4, 200)
    it:is("the last one, scrolled", NAMES, "c1,c0,c2,c4,c3")
    scroll(it, 0)
    drag(0, 990, function()
      it:is("the page scrolls", "(it => it.scrollLeft > it.scrollWidth - it.clientWidth - 2)(document.querySelector('.page > .parts'))", true)
    end)
    it:is("beyond the side", NAMES, "c0,c2,c4,c3,c1")
    it:reload()
    it:is("after a reload", NAMES, "c0,c2,c4,c3,c1")
  end)
end

--- The tag of a column is a strip until the mouse rests there. `New` and `Delcol` work there.
local function test_the_strip_of_a_column()
  Page.run({}, function(it: Page)
    it:line("home.md", "echo one")
    it:text("+echo", "one\n")
    it:still()
    local SEEN <const> = "getComputedStyle(its.tag('column 1')).opacity"
    local top = it:at("() => ({x: 60, y: its.window('home.md').getBoundingClientRect().top})").y
    assert(it.page:move(400, 400))
    it:is("hidden", SEEN, "0")
    assert(it.page:move(60, top - 3))
    it:is("shown", SEEN, "1")
    it:is("the window does not move", "its.window('home.md').getBoundingClientRect().top", top)
    assert(it.page:move(400, 400))
    it:is("hidden again", SEEN, "0")
    it:hit("New")
    it:is("New", "its.all('.window').length", 3)
    local names = it:get("its.names().filter(it => it.length > 4).sort()")
    it:command("column 2", "Delcol")
    it:is("Delcol keeps the windows", "[its.all('.column').length, its.names().filter(it => it.length > 4).sort()]", { 1, names })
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
    it:is("the new column is in sight", "(({left, right}) => left > -1 && right < innerWidth + 1)(its.all('.column').at(-1).getBoundingClientRect())", true)
    scroll(it, 9999)
    it:is("home.md is out of sight", INSIDE .. "[0]", false)
    local was = it:get("document.querySelector('.page > .parts').scrollLeft")
    it:hit("Map")
    it:is("all in the map", "[" .. INSIDE .. ".every(Boolean), " .. MAP .. "]", { true, 1 })
    it:press("Escape")
    it:is("Escape goes back", "[" .. MAP .. ", document.querySelector('.page > .parts').scrollLeft]", { 0, was })
    it:hit("Map")
    it:is("the map", MAP, 1)
    it:click(it:at("() => its.middle(its.window('home.md'))"))
    it:is("into home.md", "[" .. MAP .. ", " .. INSIDE .. "[0], its.current()]", { 0, true, "home.md" })
    it:line("home.md", "win write page/ctl map")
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
    it:is("Escape ends only the drag", "[" .. ORDER .. ", " .. MAP .. "]", { "+echo+home.md////", 1 })
    it:click(middle("home.md"))
    it:is("a click still goes in", "[" .. MAP .. ", its.current()]", { 0, "home.md" })
    it:reload()
    it:is("after a reload", ORDER, "+echo+home.md////")
  end)
end
