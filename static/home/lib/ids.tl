--- The ids of windows, columns, marks and comments, such as `k3x9a7bq`. A program or a person can name a thing by its id, and no other thing gets
--- that id later. This is [`Rand.id`] of cosmic, for as long as the cosmic of `bin/cosmic.pin` does not have it.

local Rand = require("cosmic.rand")

local record Ids end

--- Returns a new id: 8 letters and digits. The first is a letter, and at least one is a digit, so that it is neither a number nor a word.
function Ids.new(): string
  while true do
    local id = assert(Rand.entropy(8)):gsub(".", function(one: string): string
      local n = one:byte()! % 36 + 1
      return ("abcdefghijklmnopqrstuvwxyz0123456789"):sub(n, n)
    end)
    if id:find("^%l.*%d") ~= nil then return id end
  end
end

return Ids
