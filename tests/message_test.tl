--- The field for messages to the program of a window, such as an agent.

local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- A program that repeats each message.
local ECHO <const> = [[
local Win = require("lib.win")
assert(Win.write(Win.own .. "/consctl", "fieldon"))
assert(Win.write(Win.own .. "/ctl", "view"))
print("ready\n")
for text in Win.texts() do print("- heard " .. text:sub(1, -2):gsub("\n", "/")) end
]]

local DRAFT <const> = "[its.window('+Echo').querySelector('.draft').value, document.activeElement?.className]"

local function test_type_a_message_with_several_lines()
  Page.run({}, function(it: Page)
    it:sh("mkdir -p ~/apps/Echo")
    it:put("apps/Echo/main.tl", ECHO)
    it:line("home.md", "Echo")
    it:text("+Echo", "ready")
    it:is("the cursor is in its field at once", DRAFT, { "", "draft" })
    -- Another one too, although the first one had it.
    it:line("home.md", "Echo again")
    it:is("the cursor is in the field of the second one", "[its.all('.draft').filter(one => one.checkVisibility()).length, document.activeElement.className, its.current() !== '+Echo']", { 2, "draft", true })
    it:command(tostring(it:get("its.current()")), "Del")
    -- Letters without a field go to it.
    it:click(it:part("+Echo", ".body"))
    it:type("one")
    it:press("Shift+Enter")
    it:type("two")
    it:is("the message", DRAFT, { "one\ntwo", "draft" })
    it:press("Enter")
    it:text("+Echo", "heard one/two")
    it:is("the field is empty and keeps the cursor", DRAFT, { "", "draft" })
    -- The button does the same.
    it:type("three")
    it:click(it:part("+Echo", ".message button"))
    it:text("+Echo", "heard three")
    it:is("the cursor stays", DRAFT, { "", "draft" })
    -- A long text scrolls in the field, and the transcript stays in view.
    it:type(("line\n"):rep(60))
    it:is("the parts of the window", "(it => { const [all, text, field] = ['.window', '.body', '.message'].map(s => (s === '.window' ? it : it.querySelector(s)).getBoundingClientRect().height); return [text > all / 3, field < all / 2]; })(its.window('+Echo'))", { true, true })
    -- What the person has not sent is there again after a reload, with the program that ended.
    it:press("Control+A")
    it:type("later")
    it:is("the message", DRAFT, { "later", "draft" })
    it:pause()
    it:reload()
    it:is("the message", "its.window('+Echo').querySelector('.draft').value", "later")
  end)
end
