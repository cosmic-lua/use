--- A model of a page and a program that change one text at the same time (lib/updates.tl).

local Test = require("cosmic.test")
local Updates = require("lib.updates")

Test.policy{}

--- One message: a write of the page made after the update `on`, or an update of the program with the number `n`. `done` confirms a write.
local record Message
  text: string
  n: integer
  on: integer
  done: boolean
end

--- Returns `text` with `word` at a random place that is not in another word.
local function put(text: string, word: string): string
  local at = math.random(0, #text)
  while text:sub(1, at):match("<[^>]*$") ~= nil do at = at + 1 end
  return text:sub(1, at) .. word .. text:sub(at + 1)
end

local function test_no_word_of_the_page_or_the_program_is_lost()
  for seed = 1, 400 do
    math.randomseed(seed)
    local body = "ab\nab\n"
    local updates = Updates.new()
    local shown, on = body, updates:sent(body)
    -- The last write that is not confirmed yet. Until then the page takes no update.
    local written, waits = 0, 0
    local up: mut {Message} = {}
    local down: mut {Message} = {}
    local words: mut {string} = {}
    local function update()
      local n = updates:sent(body)
      down[#down + 1] = { text = body, n = n, on = 0, done = false }
    end
    local function program()
      if #up == 0 then return end
      local one = table.remove(up, 1)!
      body = updates:typed(one.text, body, one.on)
      down[#down + 1] = { text = "", n = one.n, on = 0, done = true }
      if updates:waits() then update() end
    end
    local function page()
      if #down == 0 then return end
      local one = table.remove(down, 1)!
      if one.done then
        if one.n == waits then waits = 0 end
      elseif waits == 0 then
        shown, on = one.text, one.n
      end
    end
    for i = 1, 40 do
      local what, word = math.random(5), "<" .. tostring(i) .. ">"
      if what == 1 then
        words[#words + 1] = word
        shown = put(shown, word)
        written = written + 1
        waits = written
        up[#up + 1] = { text = shown, n = written, on = on, done = false }
      elseif what == 2 then
        words[#words + 1] = word
        body = put(body, word)
        update()
      elseif what == 3 then
        program()
      else
        page()
      end
    end
    while #up > 0 do program() end
    while #down > 0 do page() end
    assert(shown == body, "seed " .. tostring(seed) .. ": the page has " .. shown .. ", and the program has " .. body)
    for _, word in ipairs(words) do
      assert(body:find(word, 1, true) ~= nil, "seed " .. tostring(seed) .. ": " .. word .. " is not in " .. body)
    end
  end
end

local function test_a_change_of_the_same_words_and_a_page_without_a_number()
  local updates = Updates.new()
  local first = updates:sent("one two")
  local _ = updates:sent("one 2")
  assert(updates:typed("one three", "one 2", first) == "one three")
  -- The page emptied its field itself.
  local _ = updates:sent("")
  assert(updates:typed("one", "", nil) == "one")
  assert(not updates:waits())
end

--- A position of the page stays at its words, whatever others have changed since the page had the text.
local function test_a_position_moves_with_its_words()
  local updates = Updates.new()
  local shown = "$ run\n\u{e9}cho b"
  local on = updates:sent(shown)
  local typed = shown .. "c"
  updates:sent("$ run\nout\n\u{e9}cho b")
  local body = updates:typed(typed, "$ run\nout\n\u{e9}cho b", on)
  assert(body == "$ run\nout\n\u{e9}cho bc", body)
  assert(updates:place(body, on, 13, false) == 17 and updates:place(body, on, 6, false) == 10 and updates:place(body, on, 2, false) == 2)
  -- One in words that are gone comes to what stands there now. An unknown update changes nothing.
  local later = "$ x\nout\n\u{e9}cho bc"
  assert(updates:place(later, on, 4, false) == 3 and updates:place(later, on, 13, false) == 15)
  assert(updates:place(body, on + 9, 6, false) == 6)
  -- What others add at the end of a selection is not in it.
  assert(updates:place(body, on, 6, true) == 6 and updates:place(body, on, 13, true) == 17)
end
