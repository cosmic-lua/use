local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- How far the only box on `s.md` is from the words from `first` to `last`: at the left, the top, the right and the bottom.
local BOX <const> = "((first, last) => { const box = its.window('s.md').querySelector('.mark.box > rect')?.getBoundingClientRect(), [a, b] = [first, last].map(one => its.words('s.md', one)?.getBoundingClientRect()); return box && a && b ? [a.left - box.left, a.top - box.top, box.right - b.right, box.bottom - b.bottom].map(Math.round).join(' ') : 'none'; })"

--- The pointer draws on the words below it, and the mark stays on them when they move. static/home/tests/drawing_test.tl tests which words these are,
--- and all that the program does with marks.
local function test_a_mark_is_drawn_moved_and_deleted()
  Page.run({}, function(it: Page)
    it:put("s.md", "# Soup\n\nBuy **two** cups of beans.\n\nCook the beans.\n")
    it:line("home.md", "plumb s.md")
    it:text("s.md", "Cook")
    it:line("s.md", "Draw")
    it:hit("Box")
    it:is("the tool", "its.window('s.md').dataset.tool ?? its.window('s.md').className", "box")
    local from = it:at("(({left, top}) => ({x: left - 6, y: top - 4}))(its.words('s.md', 'two').getBoundingClientRect())")
    local to = it:at("(({right, bottom}) => ({x: right + 8, y: bottom + 5}))(its.words('s.md', 'cups').getBoundingClientRect())")
    it:drag(from, to)
    it:is("the box", BOX .. "('two', 'cups')", "6 4 8 5")
    it:is("the program has it", "its.window('s.md').querySelectorAll('.mark[data-id]').length", 1)
    it:line("home.md", "printf '# Soup\\n\\nNew words.\\n\\nToday you buy **two** cups of beans.\\n\\nCook the beans.\\n' > " .. it:files("s.md") .. "/body")
    it:text("s.md", "Today")
    it:is("the box fits its words", BOX .. "('two', 'cups')", "6 4 8 5")
    -- A click selects the mark, and a drag then moves it to other words.
    local edge = it:at("(({left, top, height}) => ({x: left, y: top + height / 2}))(its.window('s.md').querySelector('.mark.box > rect').getBoundingClientRect())")
    it:click(edge)
    it:is("the mark is selected", "its.window('s.md').querySelectorAll('.mark.chosen circle').length", 4)
    local by = it:at("(([a, b]) => ({x: a.left - b.left, y: a.top - b.top}))(['New', 'two'].map(one => its.words('s.md', one).getBoundingClientRect()))")
    it:drag(edge, { x = edge.x + by.x, y = edge.y + by.y })
    it:is("the box on other words", BOX .. "('New', 'New').split(' ').slice(0, 2).join(' ')", "6 4")
    it:press("Delete")
    it:is("no mark is left", "its.window('s.md').querySelectorAll('.mark').length", 0)
    -- Without a selected mark, Erase removes what a drag crosses.
    local over = it:at("(({left, top}) => ({x: left - 6, y: top - 4}))(its.words('s.md', 'two').getBoundingClientRect())")
    it:drag(over, { x = over.x + 60, y = over.y + 25 })
    it:is("another box", "its.window('s.md').querySelectorAll('.mark[data-id]').length", 1)
    it:hit("Erase")
    it:is("the eraser", "its.window('s.md').dataset.tool ?? its.window('s.md').className", "erase")
    it:drag({ x = over.x - 20, y = over.y + 12 }, { x = over.x + 20, y = over.y + 12 })
    it:is("the eraser removes it", "its.window('s.md').querySelectorAll('.mark').length", 0)
  end)
end
