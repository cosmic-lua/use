local Theme = require("site.theme")

local function test_each_value_is_a_variable()
  local css = Theme.css({ scheme = "both", colors = { paper = "#ffffff", c_mark = "#222222" }, night = { paper = "#111111", c_mark = "#333333" }, sans = { "Plex Sans", "system-ui" }, mono = { "monospace" },
    sizes = { size = 16, spacing = 1.4, column_width = 20 }, rendered = { h1 = 1.5, heading_above = 1.2 }, tags = "bottom" })
  local wanted = [[
:root {
  color-scheme: light dark;
  --c-mark: light-dark(#222222, #333333);
  --column-width: 20rem;
  --mono: monospace;
  --paper: light-dark(#ffffff, #111111);
  --rendered-h1: 1.5;
  --rendered-heading-above: 1.2;
  --sans: "Plex Sans", system-ui;
  --size: 16px;
  --spacing: 1.4;
  --tag-side: 1;
}
]]
  assert(css:sub(-#wanted) == wanted, css)
end
