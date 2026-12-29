local Page = require("tests.page")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The first time is in a table, and the second is the last column of one that is as wide as the window.
local TEXT <const> = "# Times\n\n| when | what |\n| :--- | :--- |\n| 2020-01-02T03:04:05Z | one |\n| 2020-02-03T04:05:06Z | two |\n\n| " .. ("wide "):rep(60) .. " | end |\n| :--- | ---: |\n| x | 2020-03-04T05:06:07Z |\n" .. ("\nmore\n"):rep(60)
--- The text in the box, or "" without one.
local BOX <const> = "(document.querySelector('.full:popover-open')?.textContent ?? '').split(' at ')[0]"
--- The size and the text of the table, and whether the box is inside of the window.
local TABLE <const> = "() => { const {width, height} = its.window('t.md').querySelector('table').getBoundingClientRect(); return [width, height, its.window('t.md').querySelector('table').innerText, its.all('time').map(it => it.dataset.short).join()].join(' '); }"
local INSIDE <const> = "(([box, of]) => box.left >= of.left && box.right <= of.right && box.top >= of.top && box.bottom <= of.bottom)([document.querySelector('.full'), its.window('t.md')].map(it => it.getBoundingClientRect()))"
local FIRST <const>, SECOND <const>, THIRD <const> = "Thursday, January 2, 2020", "Monday, February 3, 2020", "Wednesday, March 4, 2020"

--- The middle of the letters of the time `n`, which have no box of their own.
local AT <const> = "n => { const {left, width, bottom} = its.window('t.md').querySelectorAll('time')[n - 1].getBoundingClientRect(); return {x: left + width / 2, y: bottom - 4}; }"

local function opens(it: Page)
  it:put("t.md", TEXT)
  it:line("home.md", "win plumb t.md")
  it:is("the times", "its.window('t.md')?.querySelectorAll('time').length", 3)
  it:still()
end

--- A time shows in full in a box that moves nothing: for the mouse, a click and the keys.
local function test_a_time_in_full()
  Page.run({}, function(it: Page)
    opens(it)
    local before = it:get(TABLE)
    local one, two = it:at(AT, 1), it:at(AT, 2)
    assert(it.page:move(one.x, one.y))
    it:is("at the mouse", BOX, FIRST)
    it:is("the box is inside of the window", INSIDE, true)
    assert(it.page:move(two.x, two.y))
    it:is("at the next time", BOX, SECOND)
    assert(it.page:move(two.x + 200, two.y))
    it:is("the mouse leaves", BOX, "")
    it:click(one)
    assert(it.page:move(two.x + 200, two.y))
    it:pause()
    it:is("it stays after a click", BOX, FIRST)
    assert(Json.encode(it:get(TABLE)) == Json.encode(before), "the table changed")
    it:is("the keys still go to the text", "document.activeElement === its.window('t.md').querySelector('.body')", true)
    it:click({ x = two.x + 200, y = two.y })
    it:is("a click elsewhere", BOX, "")
    it:click(one)
    it:is("again", BOX, FIRST)
    it:press("Escape")
    it:is("Escape", BOX, "")
    it:click(two)
    it:is("the second", BOX, SECOND)
    it:click(two)
    it:is("a second click on it", BOX, "")
    it:click(one)
    assert(it.page:move(two.x + 200, two.y))
    it:is("before a scroll", BOX, FIRST)
    it:js("its.window('t.md').querySelector('.body').scrollBy(0, 30)")
    it:is("a scroll", BOX, "")
    it:js("its.window('t.md').querySelector('.body').scrollTo(0, 0)")
    it:still()
    assert(it.page:move(two.x + 200, two.y))
    it:press("Tab")
    it:is("the keys reach it", BOX, FIRST)
    it:press("Tab")
    it:is("and the next one", BOX, SECOND)
    it:press("Escape")
    -- A drag from a time selects what follows it, and a copy has the full form.
    it:drag(it:at("n => { const {left, bottom} = its.window('t.md').querySelectorAll('time')[n - 1].getBoundingClientRect(); return {x: left + 2, y: bottom - 4}; }", 1), { x = two.x + 200, y = two.y })
    it:is("the selection", "getSelection().toString().includes('one') && getSelection().toString().includes('2020-02-03T04:05:06Z')", true)
    it:click({ x = two.x + 200, y = two.y })
    -- The box does not stay where the time was.
    it:click(it:at(AT, 1))
    it:is("before its window moves", BOX, FIRST)
    it:command("home.md", "Del")
    it:is("a window that moves", BOX, "")
    -- The time at the right edge of a wide table.
    it:js("its.window('t.md').querySelectorAll('time')[2].scrollIntoView({block: 'nearest', inline: 'end'})")
    it:click(it:at(AT, 3))
    it:is("the last time", BOX, THIRD)
    it:is("and inside of the window", INSIDE, true)
    it:js("its.window('t.md').querySelector('table:nth-of-type(2), .body').remove()")
    it:is("the box goes with its time", BOX, "")
  end)
end

--- A tap opens the box too, and it fits in a phone.
local function test_a_time_on_a_phone()
  Page.run({ width = 393, height = 659, scale = 3, phone = true }, function(it: Page)
    opens(it)
    it:js("its.window('t.md').scrollIntoView()")
    assert(it.page:tap(it:at(AT, 1)))
    it:is("a tap", BOX, FIRST)
    it:is("inside of the window", INSIDE, true)
    assert(it.page:tap(it:at(AT, 2)))
    it:is("another tap", BOX, SECOND)
    assert(it.page:tap(it:at(AT, 2)))
    it:is("a second tap on it", BOX, "")
    assert(it.page:tap(it:at(AT, 1)))
    it:is("and one more", BOX, FIRST)
    assert(it.page:tap(it:at("() => { const {left, bottom} = its.window('t.md').getBoundingClientRect(); return {x: left + 200, y: bottom - 40}; }")))
    it:is("a tap elsewhere", BOX, "")
  end)
end
