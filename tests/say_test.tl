local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The cursor, the keys and the height of the window in which a person writes to an agent. `Script` is an agent without a model.
local function test_a_person_writes_to_an_agent()
  Page.run({}, function(it: Page)
    it:line("home.md", "Script")
    it:text("+Script", "A scripted agent")
    it:line("page", "Say")
    it:is("the cursor is in the text", "its.names().includes('+Say') && document.activeElement === its.field('+Say')", true)
    it:type("# one")
    it:press("Enter")
    it:type("two")
    it:press("Enter")
    it:type("three")
    it:is("three lines are in view", "(it => [it.scrollHeight <= it.clientHeight, it.clientHeight - it.scrollHeight < 10])(its.field('+Say'))", { true, true })
    it:is("a heading has its color", "[...CSS.highlights.get('c-heading') ?? []].some(it => its.window('+Say').contains(it.startContainer))", true)
    for _ = 1, 4 do
      it:press("Enter")
      it:type("more")
    end
    it:is("the text scrolls", "(it => it.scrollTop > 0 && it.scrollHeight > it.clientHeight + 40)(its.field('+Say'))", true)
    it:press("Control+Enter")
    it:text("+Script", "two three more more more more")
    it:is("the text is gone, and the cursor is there", "[its.field('+Say').value, document.activeElement === its.field('+Say'), its.after('+Say')]", { "", true, "+Script" })
    -- Tab completes the name after the bar, and Enter goes back to the text.
    it:js("its.put('+Say', '+Scr')")
    it:press("Tab")
    it:is("the name", "its.after('+Say')", "+Script")
    it:press("Enter")
    it:is("the cursor is in the text again", "[document.activeElement === its.field('+Say'), its.after('+Say'), its.names().length]", { true, "+Script", 3 })
  end)
end
