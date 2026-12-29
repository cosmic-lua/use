--- What a few letters find in the list below `Go` and `Do`.

local Palette = require("lib.palette")

--- Returns the texts of the best of `names`, with spaces between them.
local function best(query: string, names: {string}): string
  local items: mut {Palette.Item} = {}
  for n, name in ipairs(names) do
    items[n] = { text = name, does = name }
  end
  local out: mut {string} = {}
  for n, one in ipairs(Palette.best(query, items, 3)) do
    out[n] = one.text
  end
  return table.concat(out, " ")
end

local function test_the_start_of_a_name_comes_first()
  assert(best("pl", { "guide/apple.md", "lib/plan.tl", "x/my-plan.md" }) == "lib/plan.tl x/my-plan.md guide/apple.md")
  assert(best("PLAN", { "a/plan", "plane" }) == "a/plan plane")
end

local function test_letters_in_order_are_enough()
  assert(best("gcol", { "guide/05-columns.md", "lib/colors.tl" }) == "guide/05-columns.md")
  assert(best("xyz", { "lib/colors.tl" }) == "")
end

local function test_all_words_must_fit_and_equal_ones_keep_their_order()
  assert(best("guide md", { "guide/a.md", "guide/b.md", "lib/c.md" }) == "guide/a.md guide/b.md")
  assert(best("", { "z", "a", "m", "b" }) == "z a m")
end
