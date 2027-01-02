--- What each act of lib/acts.tl does in a window.

local Acts = require("lib.acts")
local Clock = require("cosmic.clock")
local Commands = require("apps.windows.commands")
local Consoles = require("apps.windows.consoles")
local Edits = require("apps.windows.edits")
local Failure = require("cosmic.failure")
local Folder = require("lib.folder")
local Forms = require("apps.windows.forms")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Line = require("lib.line")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Shown = require("lib.shown")
local Selecting = require("apps.windows.selecting")
local Start = require("apps.windows.start")
local State = require("lib.state")
local String = require("cosmic.string")
local Texts = require("apps.windows.texts")
local Units = require("lib.units")

local type Part = Model.Part
local going <const> = Model.going
local columns <const> = Model.columns
local WORDS <const> = Model.WORDS

--- This module has no names of its own: it fills [`Commands.does`].
local record Windows end

--- Draws on a window, or changes its marks.
local function draws(name: string): Commands.OnPart
  return function(window: Part, rest: string): (true) | (nil, Failure)
    local ok, why = going.sheet(window):control(name, rest, window.body)
    -- The page shows what the person drew until it gets the marks again.
    if ok ~= nil then return true end
    if name ~= "draw" then going.drawn(window) end
    return nil, why
  end
end

-- The acts of a window.
Commands.does.window = {
  edit = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Edits.edited(window, rest, who)
  end,
  source = function(window: Part): (true) | (nil, Failure)
    window.rendered = false
    Texts.stated(window)
    return true
  end,
  select = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Selecting.click(window, rest, who)
    return true
  end,
  reach = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Selecting.reach(window, rest, who)
    return true
  end,
  -- `tap AT` is a tap of a finger on the selection, or the second of two quick taps. On the selection, it selects the next larger unit, and otherwise the
  -- word at AT.
  tap = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local at, its = Selecting.numbers(rest)[1]!, window.selected or {}
    local from, past = Json.integer_of(its["start"]) or 0, Json.integer_of(its["end"]) or 0
    if from < past and at >= from and at <= past then
      Selecting.larger(window, ("%d %d"):format(from, past), who, true)
      return true
    end
    if String.trim(window.body) == "" then
      -- The page waits for an answer to each tap.
      Selecting.selects(window, { from = 1, past = 1, level = 2 }, who)
      return true
    end
    Selecting.click(window, ("%d 2"):format(at), who)
    return true
  end,
  -- `fold AT` collapses the section of the heading at a position, or opens it, and `fold AT all` does so with all of its level.
  fold = function(window: Part, rest: string): (true) | (nil, Failure)
    Texts.outline_of(window):turn(Lines.byte(window.body, Selecting.numbers(rest)[1] or 0) + 1, String.ends_with(rest, " all"))
    going.unkept = true
    Texts.outline_sent(window)
    return true
  end,
  -- `reveal AT` opens the sections that hide a position.
  reveal = function(window: Part, rest: string): (true) | (nil, Failure)
    Texts.outline_open(window, Lines.byte(window.body, Selecting.numbers(rest)[1] or 0))
    return true
  end,
  more = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Selecting.larger(window, rest, who)
    return true
  end,
  less = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    Selecting.smaller(window, who)
    return true
  end,
  -- `dot WHAT` is the same as `held WHAT`, from a host whose active window this program has named. What the host wrote for the last window meanwhile
  -- made that one active again here. If the program has named another window since, the `dot` of that one comes too.
  dot = function(window: Part, rest: string, _: Acts.Who, on?: integer): (true) | (nil, Failure)
    local what, why = Json.decode_object(rest)
    if what == nil then return nil, why end
    Commands.selects(window, what, on)
    if going.named == window.id then going.chooses(window) end
    return true
  end,
  -- `held WHAT` reports the selection of the page.
  held = function(window: Part, rest: string, _: Acts.Who, on?: integer): (true) | (nil, Failure)
    local what, why = Json.decode_object(rest)
    if what == nil then return nil, why end
    Commands.selects(window, what, on)
    return true
  end,
  -- `find AT` begins a search from the first word after AT. The words are those after `Look` in the tag, now or as soon as the host has written them.
  find = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local line = Model.after_bar(window)
    going.typing(window):look(line, Selecting.numbers(rest)[1] or 0)
    going.mode(window, false)
    if Line.words(line) ~= nil then going.seeks(window, "", who) end
    return true
  end,
  -- `words` begins to take the words in the tag for the text.
  words = function(window: Part, _: string): (true) | (nil, Failure)
    going.asks(window, false)
    going.mode(window, false)
    return true
  end,
  -- `look AT` follows the word at a position, or the selection if it contains the position. The plumber decides what the word means. If it names no
  -- file, the page goes to its next occurrence. `look AT again` is another click at the same spot of the page, which now shows another part of the
  -- text: it goes to the next occurrence of the word that was searched for. Without AT, only looks for the next occurrence of the selection.
  look = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local dot = Edits.dot_of(window, who)
    local text = window.body:sub(dot.from, dot.past - 1)
    local sought = window.sought or ""
    local same = text ~= "" and (text:lower() == sought:lower() or (sought ~= "" and Edits.matches_at(text, sought)))
    if rest == "" or (rest:find("again", 1, true) ~= nil and same) then
      going.nearest(window, false, who)
      return true
    end
    local at = Lines.byte(window.body, Selecting.numbers(rest)[1] or 0) + 1
    local line = if Model.prints(window) then window.body:match("[ \t]*([^\n]*)", Lines.start(window.body, Lines.at(window.body, at))) else nil end
    local chosen = at >= dot.from and at < dot.past
    for _, one in ipairs(going.sheet(window).marks) do
      if one.kind ~= "comment" or one.closed == true or at < one.on.from or at >= one.on.past then
        continue
      end
      -- After a comment was shown, its words are selected. Another selection there is what the person means.
      if not chosen or (dot.from == one.on.from and dot.past == one.on.past) then
        return going.comments(one.id, who)
      end
    end
    if chosen then
      Edits.plumb(window, String.trim(text), who, dot.past - 1, line)
      return true
    end
    if Units.name(window.body, at) ~= "" then
      local all = Units.between(window.body, at)
      Edits.plumb(window, window.body:sub(all.from, all.past - 1), who, at, line, at - all.from)
    end
    return true
  end,
  -- `next` and `previous` select another occurrence of the selection.
  next = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    going.nearest(window, false, who)
    return true
  end,
  previous = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    going.nearest(window, true, who)
    return true
  end,
  -- The person opened `Go` or `Do` with a key, so the tag has the list also if its program takes lines.
  lists = function(window: Part): (true) | (nil, Failure)
    window.lists = true
    return true
  end,
  -- For the apps in mac/ and ios/: a click on a time shows the full time in its place. Another click shows the time since then. The page shows it in a
  -- box (times.js).
  whole = function(_: Part, rest: string): (true) | (nil, Failure)
    Shown.whole[rest] = Shown.whole[rest] ~= true
    Texts.told_times(rest)
    return true
  end,
  view = function(window: Part): (true) | (nil, Failure)
    window.rendered = true
    Texts.stated(window)
    return true
  end,
  get = function(window: Part): (true) | (nil, Failure) return Start.get(window) end,
  put = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Start.put(window, rest, who)
  end,
  undo = function(window: Part): (true) | (nil, Failure) return Edits.undo(window, false) end,
  redo = function(window: Part): (true) | (nil, Failure) return Edits.undo(window, true) end,
  stop = function(window: Part): (true) | (nil, Failure)
    -- A program that wrote `stops` handles the event itself and continues to run.
    if window.stops ~= true or not Start.happened(window, { kind = "stop" }) then
      Start.stop(window)
    end
    return true
  end,
  del = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    Start.del(window, who)
    return true
  end,
  -- `sort COLUMN` sorts the files in the window of a folder.
  sort = function(window: Part, rest: string): (true) | (nil, Failure)
    if not going.lists(Model.name_of(window)) then
      return nil, Failure.new("Sort: this window does not show a folder")
    end
    local order = Folder.turned(window.order or "name", rest)
    if order == nil then
      return nil, Failure.new("Sort: there is no column " .. rest .. ". Write size, changed or name")
    end
    window.order = order
    return Start.get(window)
  end,
  -- `seen` reports that the person went to the window, which showed a result.
  seen = function(window: Part): (true) | (nil, Failure)
    if State.is_result(window.report) then
      window.report = if window.running ~= nil then { state = "idle" } else nil end
      going.stated(window)
      going.log(window, "state")
    end
    return true
  end,
  hide = function(window: Part): (true) | (nil, Failure)
    Start.hide(window)
    return true
  end,
  -- `drop ID Y` is the end of a drag of the window by its handle: into the column ID, Y points below the first window in view there.
  drop = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.drags(window, "drop " .. rest)
  end,
  -- `divide SIZE` gives the window above SIZE points of the space of both.
  divide = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.drags(window, "divide " .. rest)
  end,
  -- `try ACT` shows what `drop` or `divide` would do now, or for a column also `next` and `previous`, and changes nothing. Without an act, the page shows the present layout again.
  ["try"] = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.tries(window, rest)
  end,
  -- `move N` moves the window to the column with the number or the id N. The number after the last column makes a new one, which stays out of view if
  -- the page is full. `move ID N` moves it to the place N, from 1, among the other windows of that column.
  move = function(window: Part, rest: string): (true) | (nil, Failure)
    local into, rank = rest:match("^(%w+) (%d+)$")
    if into ~= nil and rank ~= nil then
      return going.placed(window, going.column(into), math.tointeger(tonumber(rank)) or 0)
    end
    local spot, named = Lines.spot(rest), going.column(rest)
    local n, at = spot.column, spot.at
    if named ~= nil then at = nil end
    local column = named or (if n == nil then Layout.column_of(window) else columns[n] end)
    -- A letter after the last window means the end, but `to` is a word.
    if named == nil and ((n == nil and at == nil) or (at ~= nil and at > 26 and (column == nil or at > #column.windows!))) then
      return nil, Failure.new("Move: write a place, such as 3 for a column, b for a window, or 3b for both")
    end
    local from = Layout.column_of(window)
    local to = column or Layout.new_column()
    if to == from then
      if at == nil then return true end
      -- In its own column, a window keeps its size.
      local all = assert(to.windows)
      going.rank(all, window, if Layout.index_of_part(all, window) < at then at - 1 else at end)
    else
      Layout.take(assert(from.windows), window)
      if at == nil then Layout.put_in(to, window) else going.put_at(to, window, at) end
    end
    Layout.laid()
    return true
  end,
  swap = function(window: Part, rest: string): (true) | (nil, Failure)
    local spot = Lines.spot(rest)
    local n, at = spot.column, spot.at
    local from = Layout.column_of(window)
    if at == nil and (n ~= nil or going.column(rest) ~= nil) then return going.swaps(from, rest) end
    local to = if n ~= nil then columns[n] else from end
    local other = if to ~= nil and at ~= nil then to.windows![at] else nil end
    if other == nil then
      return nil, Failure.new("Swap: write the place of a window, such as 3b, or the number of a column")
    end
    -- Each takes the place and the size of the other one.
    local mine, its = assert(from.windows), assert(assert(to).windows)
    local here, there = Layout.index_of_part(mine, window), Layout.index_of_part(its, other)
    going.puts(mine, here, other)
    going.puts(its, there, window)
    window.size, other.size = other.size, window.size
    Layout.laid()
    return true
  end,
  show = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    Layout.appear(window)
    Layout.grow(Layout.column_of(window), window)
    Layout.laid()
    -- A program only returns the window to the page, and the view stays where it is.
    if who == "person" then Model.tell({ kind = "came", id = window.id }) end
    Model.focus(window, who)
    return true
  end,
  -- Scrolls to the start of the text. The page does not follow the output then.
  top = function(window: Part): (true) | (nil, Failure)
    Model.tell({ kind = "top", id = window.id })
    return true
  end,
  -- `clean` and `dirty` say whether the text has unsaved changes.
  clean = function(window: Part): (true) | (nil, Failure)
    window.changed = false
    Texts.stated(window)
    Model.offer(window)
    return true
  end,
  dirty = function(window: Part): (true) | (nil, Failure)
    window.changed = true
    Texts.stated(window)
    Model.offer(window)
    return true
  end,
  -- Puts the cursor at the end of the tag, or of the text of a console, if the person started the program of this window just now.
  cursor = function(window: Part): (true) | (nil, Failure)
    if Clock.monotonic_ns() - (going.spoke or -Clock.seconds(5)) < Clock.seconds(5) then
      Model.tell({ kind = "cursor", id = window.id })
    end
    return true
  end,
  open = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Start.open(window, rest, who)
  end,
  send = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    local cons = window.cons
    if cons ~= nil and cons.hold then
      local at = cons:draft(assert(window.console))
      if String.trim(window.body:sub(at + 1)) == "" then return true end
      if not String.ends_with(window.body, "\n") then
        Consoles.puts(window, #window.body + 1, "", "\n", true)
        Texts.sent_body(window, "\n")
      end
      window.steps, window.undone = nil, nil
      cons:send(#window.body, true)
      return true
    end
    return Edits.send(window, false, who)
  end,
  now = function(window: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    return Edits.send(window, true, who)
  end,
  line = function(window: Part, rest: string): (true) | (nil, Failure)
    Edits.set_line(window, rest)
    return true
  end,
  -- `hidden HOST BEGINS PROMPT` makes the page ask for the key for HOST, which must match the pattern BEGINS. The store of keys keeps the key, and this
  -- program never receives it. `typed key:HOST` tells the followers of this window the name of the key, which they send to HOST in place of the key.
  hidden = function(window: Part, rest: string): (true) | (nil, Failure)
    local host, begins, words = rest:match("^(%S+) (%S+) (.*)$")
    local prompt = (words or "") .. ". The key goes only to " .. (host or "")
    window.asks = if host ~= nil and begins ~= nil then { host = host, begins = begins, prompt = prompt, wrong = "This is not a valid key. " .. prompt } else nil end
    Texts.stated(window)
    return true
  end,
  -- `talk ID` shows the comment ID on this window.
  talk = function(_: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.comments(rest, who)
  end,
  -- `talks ID` says that the window shows the comment ID, so that the page does not open another one for it.
  talks = function(window: Part, rest: string): (true) | (nil, Failure)
    window.talks = if rest ~= "" then rest else nil end
    return true
  end,
  -- `above LINE` shows a line of Markdown above the field for messages, which does not scroll away. Without a line, there is none.
  above = function(window: Part, rest: string): (true) | (nil, Failure)
    window.above = if rest ~= "" then rest else nil end
    Model.tell({ kind = "above", id = window.id, html = Shown.line(rest) })
    return true
  end,
  -- `forget HOST` makes the page show a button that deletes the key for HOST, because no program can delete one. `forgot key:HOST` tells the followers
  -- that the person pressed it.
  forget = function(window: Part, rest: string): (true) | (nil, Failure)
    if rest:find("^%S+$") == nil then
      return nil, Failure.new("forget: write `forget HOST`, such as `forget api.example.com`")
    end
    window.asks = { host = rest, begins = "", prompt = "", wrong = "", forget = true }
    Texts.stated(window)
    return true
  end,
  forgot = function(window: Part, rest: string): (true) | (nil, Failure)
    window.asks = nil
    Texts.stated(window)
    Start.happened(window, { kind = "forgot", text = rest })
    return true
  end,
  typed = function(window: Part, rest: string): (true) | (nil, Failure)
    window.asks = nil
    Texts.stated(window)
    Start.happened(window, { kind = "typed", text = rest })
    return true
  end,
  stops = function(window: Part, rest: string): (true) | (nil, Failure)
    if rest ~= "" and rest ~= "only" then
      return nil, Failure.new("stops: write `stops`, or `stops only` if the program handles no presses")
    end
    window.stops = true
    if rest == "only" then window.deaf = math.min((window.deaf or 0) + 1, #window.followers) end
    return true
  end,
  -- `say` sends the program what is in the field of the window, and `say now` interrupts it for that.
  say = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.says(window, rest == "now")
  end,
  name = function(window: Part, rest: string): (true) | (nil, Failure)
    local name = rest
    if rest:find("^~?/") ~= nil then
      name = Start.short(Model.place(rest))
      -- A word of the tags is no name.
      if WORDS[name] == true then name = "~/" .. name end
    end
    Commands.tag(window, name .. (if Model.name_of(window) ~= "" then window.tag:match("^%s*%S+(.*)$") or "" else " " .. (window.tag:gsub("^%s+", "")) end), "program")
    return true
  end,
  tag = function(window: Part, rest: string): (true) | (nil, Failure)
    -- Without a bar, what the person types after the bar stays.
    local typed = if rest:find("|", 1, true) == nil then " " .. (window.tag:match("|.*$") or "") else "" end
    Commands.tag(window, rest .. typed .. (if String.ends_with(rest, "|") then " " else "" end), "program")
    return true
  end,
  cleartag = function(window: Part): (true) | (nil, Failure)
    Commands.tag(window, (window.tag:match("^[^|]*|") or (window.tag .. " |")) .. " ", "program")
    return true
  end,
  -- `folder PATH` names the folder of the program, for one with a space in its name. Without a path, the name of the window shows the folder again.
  folder = function(window: Part, rest: string): (true) | (nil, Failure)
    -- The slash at the end keeps a space before it.
    window.folder = if rest ~= "" then (rest:gsub("(.)/$", "%1")) else nil end
    going.unkept = true
    return true
  end,
  -- `binds LINE` is what the shell binds before the program of this window goes on.
  binds = function(window: Part, rest: string): (true) | (nil, Failure)
    window.rebinds, going.unkept = rest, true
    return true
  end,
  change = function(window: Part, rest: string): (true) | (nil, Failure)
    return Forms.change(window, rest)
  end,
  focus = function(window: Part): (true) | (nil, Failure)
    Model.tell({ kind = "focus", id = window.id })
    return true
  end,
  size = function(window: Part, rest: string): (true) | (nil, Failure)
    if rest ~= "" and rest ~= "all" and rest ~= "share" and rest ~= "tag" then
      return nil, Failure.new("size: write all, share or tag")
    end
    going.sized(window, if rest ~= "" then rest else nil end)
    return true
  end,
  -- `execute AT` runs the word at a position, as the middle button does in Acme. The page does `Run` if its selection contains the position.
  execute = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local place = Lines.byte(window.body, Selecting.numbers(rest)[1]!) + 1
    local name = Units.name(window.body, place)
    if window.rendered then
      -- A link shows only its words.
      local first = Lines.start(window.body, Lines.at(window.body, place))
      local words = assert(window.body:match("[^\n]*", first))
      for from, label, past in words:gmatch("%[()([^%[%]]*)()%]%([^%s()]*%)") do
        local here = place - first + 1
        if here >= math.tointeger(from)! and here <= math.tointeger(past)! then
          name = Units.name(label, here - math.tointeger(from)! + 1)
        end
      end
    end
    if name == "" then return true end
    return Commands.runs(window, "exec", name, who)
  end,
  draw = draws("draw"),
  stroke = draws("stroke"),
  erase = draws("erase"),
}

return Windows
