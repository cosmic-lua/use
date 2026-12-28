-- How a window shows a file, by the end of its name:
--   "markdown"   as rendered Markdown
--   "image"      as an image
--   "NAME"       as the view views/NAME.tl draws it, such as "meter" or "chart"
--   "book"       for a folder: its Markdown files open in one window, one after the other. Cmd and a click open a separate window
-- `Edit` in the tag shows the source of the file, and `View` shows it this way again. Any other file opens as its source.
--
-- This file can hold only one table of values. cosmic reads it and never runs it.
local kinds: {string: string} = {
  [".md"] = "markdown",
  [".markdown"] = "markdown",
  [".png"] = "image",
  [".jpg"] = "image",
  [".jpeg"] = "image",
  [".gif"] = "image",
  [".webp"] = "image",
  [".avif"] = "image",
  [".bmp"] = "image",
  [".ico"] = "image",
  [".svg"] = "image",
  ["/docs/"] = "book",
  ["guide/"] = "book",
}

return kinds
