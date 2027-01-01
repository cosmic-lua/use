-- How cosmic looks. Change a value in ~/theme.tl and press Put: it applies at once. A value that you leave out is the one that came with cosmic.
--
-- This file can hold only one table of values. cosmic reads it and never runs it. [`Host.Theme`] in lib/host.tl says what each value can be.
--
-- Other themes are in /use/themes. `cp /original/themes/acme.tl ~/theme.tl` puts one on, and `rm ~/theme.tl` brings the original back.
-- If you cannot see the page any more, open it with ?plain at the end of its address.

local Host = require("lib.host")

local theme: Host.Theme = {
  -- "dark", "light", or "both" to follow your computer: `colors` by day, and `night` by night. `night` is a table like `colors`, and a color that it
  -- leaves out is the one of `colors`.
  scheme = "dark",

  -- A color is #rgb, #rrggbb or #rrggbbaa, where aa is how solid it is. These are the colors of Pierre Dark for people who see red and green alike
  -- (pierre-dark-protanopia-deuteranopia 2.1.0 of @pierre/theme, Apache-2.0), with a lighter gray for comments.
  colors = {
    -- Tags: of the page, of a column and of a window.
    top = "#101010",
    column = "#101010",
    tag = "#171717",
    -- The body, and the lines between the parts.
    paper = "#0a0a0a",
    line = "#333",
    -- Text: tags and headings, body text, less important text, links and commands.
    ink = "#fafafa",
    text = "#fafafa",
    soft = "#a3a3a3",
    link = "#009fff",
    -- Backgrounds: code, your selection, marks of a program, new text by someone else, and the position of a deletion.
    field = "#1d1d1d",
    pick = "#009fff80",
    marked = "#ffde8040",
    new = "#97c4ff40",
    gone = "#fe8c2c",
    -- The marks that you draw on a window.
    pen = "#fe8c2c",
    -- Syntax colors, for code and for Markdown that you edit.
    c_comment = "#8a8a8a",
    c_keyword = "#b969f3",
    c_string = "#97c4ff",
    c_number = "#96d9f6",
    c_constant = "#ffcc81",
    c_function = "#ba8ffd",
    c_type = "#e290f0",
    c_property = "#ffa359",
    c_operator = "#08c0ef",
    c_heading = "#ffa359",
    c_link = "#ba8ffd",
    c_strong = "#ffcc81",
    c_emphasis = "#b969f3",
    c_quote = "#8a8a8a",
    c_mark = "#8a8a8a",
    c_added = "#4db8ff",
    c_removed = "#fe8c2c",
  },

  -- Fonts, the first one that your computer has: of a rendered text, and of tags, code and plain text. Plex and Plex Mono come with cosmic.
  sans = { "Plex", "system-ui", "sans-serif" },
  mono = { "Plex Mono", "ui-monospace", "Menlo", "monospace" },

  sizes = {
    -- The two fonts in points, and the height of a line in times of its font.
    size = 16,
    mono_size = 14,
    spacing = 1.4,
    -- The space beside a text, and the radius of the corners, in points.
    pad = 16,
    round = 3,
    -- The maximum width of a line of text, and the minimum width of a column, in times of `size`. If the columns that `settings.tl` sets do not fit,
    -- you see fewer.
    width = 40,
    column_width = 20,
  },

  -- A rendered text. Fonts are in times of the text around them (a time: of `size`), lines and spaces in times of their own font.
  rendered = {
    -- The fonts of headings, of code in a block, of times, and of the actions of a program.
    h1 = 1.5,
    h2 = 1.19,
    h3 = 1.06,
    code = 0.9,
    time = 0.82,
    fold = 0.88,
    -- The height of a line in the first heading, the other headings and an action.
    h1_line = 1.2,
    heading_line = 1.3,
    fold_line = 1.5,
    -- The space above and below a heading, below a paragraph and a block such as a form, and above a rule or your words to an agent.
    heading_above = 1.2,
    heading_below = 0.3,
    paragraph = 1,
    block = 0.9,
    section = 1.8,
    -- How far a list stands to the right.
    list = 1.5,
  },

  -- The side of the tag of a window: "top" or "bottom".
  tags = "top",
}

return theme
