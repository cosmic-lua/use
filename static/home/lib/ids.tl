--- The ids of windows, columns, marks and comments, such as `k3x9a7bq`. A program or a person can name a thing by its id, and no other thing gets
--- that id later.

local Rand = require("cosmic.rand")

local record Ids end

--- Returns a new id, from [`Rand.id`].
function Ids.new(): string
  return assert(Rand.id())
end

return Ids
