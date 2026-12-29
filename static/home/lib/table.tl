--- Writes a table in Markdown, for the commands that list things. The list of a folder writes its own, with numbers and a sort.

local record Table
end

--- Returns the table with a column for each of `heads`, aligned at the left. A cell is Markdown without line breaks. A `|` in it does not end the cell.
function Table.text(heads: {string}, rows: {{string}}): string
  local function line(cells: {string}): string
    local out: mut {string} = {}
    for i in ipairs(heads) do
      out[i] = (cells[i] or ""):gsub("%c", " "):gsub("(\\*)|", function(before: string): string
        -- After an odd number of backslashes, the added one would be the text of the other, and the `|` would end the cell.
        return before .. (if #before % 2 == 1 then "\\" else "" end) .. "\\|"
      end)
    end
    return "| " .. table.concat(out, " | ") .. " |\n"
  end
  local out: mut {string} = { line(heads), "|" .. (" :--- |"):rep(#heads) .. "\n" }
  for _, cells in ipairs(rows) do
    out[#out + 1] = line(cells)
  end
  return table.concat(out)
end

return Table
