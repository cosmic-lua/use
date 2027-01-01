-- How a window shows a file, by the end of its name:
--   "markdown"   as rendered Markdown
--   "image"      as an image
--   "NAME"       as the view views/NAME.tl draws it, such as "diff" or "chart"
-- `Source` in the tag shows the source of the file, and `View` shows it this way again. Any other file opens as its source.
--
-- To change them, write ~/kinds.tl, with `local came = require("original.kinds")` before its table and `...came,` first in it. This file can hold only one table of values. cosmic reads it and never runs it.
local kinds: {string: string} = {
  [".md"] = "markdown",
  [".markdown"] = "markdown",
  ["/README"] = "markdown",
  [".diff"] = "diff",
  [".patch"] = "diff",
  [".png"] = "image",
  [".jpg"] = "image",
  [".jpeg"] = "image",
  [".gif"] = "image",
  [".webp"] = "image",
  [".avif"] = "image",
  [".bmp"] = "image",
  [".ico"] = "image",
  [".svg"] = "image",
}

return kinds
