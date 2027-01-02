--- The messages between the program that holds the windows (apps/windows/main.tl) and its host, which draws them: the page, a native app or a test.
--- Each message is one line of JSON. [`Host.Message`] goes to the host, and [`Host.Call`] comes from it. The program has both in /dev/draw
--- (lib/screen.tl). `cosmic machine` serves these files, and gives its host each message as `draw` and takes each call as `act` (`cosmic docs cosmic.machine`).
---
---     {"kind":"show","id":"k3f9a2xq","from":120,"to":140,"jump":true}
---     {"n":7,"path":"k3f9a2xq/ctl","data":"press Put"}
---
--- `Tab` in a tag is the call `complete {"at":9,"how":"next"}` to the `ctl` of the window, the column or the page. The answer is a new `tag`, the place of
--- the `cursor`, and the matches in the `status`, as links to `!Complete N`. A press on one is the call `press Complete N`. `how` can also be `last`
--- (Shift+Tab), `back` (Escape) or `end` (the cursor leaves the tag). With `"body":true` it completes the last line of a console, and `at` is a position
--- in that line. The answer is then a new `body`.
---
--- Up and Down in the bar of a tag are the calls `past up` and `past down`. The answer is a new `tag` and the place of the cursor.
--- `past up body` and `past down body` are the same in the last line of a console, with a new `body`.
---
--- Enter in a tag is the call `enter STATE`, and the commands `Run`, `Now` and `Comment` are `do Run STATE` and so on, wherever the cursor is. STATE is
--- JSON: the text of the tag as the host shows it, `tag`, the selection there, `from` and `to`, whether the cursor is there, `here`, and whether the person
--- has typed there, `fresh`. The program can have changed the tag since then. The line
--- `held`, which comes before each act on a window, has the selection of its text, or the cursor. The program does the rest. Enter in the text of a
--- console is `enter {"body":true}`.
---
--- After the command `Look`, a host sends `find AT`, the place where the search begins: the selection, the cursor, or the first position in view. Then it
--- writes `Look WORDS` in the tag. If the person has typed `Look` themselves, the message `mode` says so first. The program searches at each change of the
--- tag. Enter is the next match, with `"back":true` in STATE the last one. Escape is `escape`, which ends the search, or a list. `leaves` says that the cursor has left a tag.
---
--- Before a host writes words for the text in the tag, such as those of a comment on the selection, it sends `words`. The program returns the line that
--- was there.
---
--- The program stores a change within 2 seconds. The call `store` to `page/ctl` stores all changes before its `did`: a host sends it before it saves the
--- machine, because the input of a saved one does not end.
---
--- Some messages are questions: `info`, `sel`, `snarf` and `screen`. They have a number `n`. The host writes one answer to each of them to `page/answer`,
--- as JSON with the same `n`. If it cannot do what the question asks, as for a window that it does not have, the answer has the reason in `error`:
---
---     {"kind":"sel","id":"k3f9a2xq","n":3}
---     {"n":8,"path":"page/answer","data":"{\"n\":3,\"on\":12,\"dot\":{\"text\":\"two cups\",\"start\":4,\"end\":12}}"}
---
--- The program sends `ready` after its first state. It answers each call except `page/measure` with `did`, which has the number of the call, or 0.
---
--- `page/measure` takes records of how long things took in the host, for the app Measure, which explains their kinds: a list of
--- `{"kind":"input","name":"keydown","ms":31.5,"at":1798515474926,"more":{"waited":2}}`. `at` is in ms since 1970. Only `kind`, `name` and `at` are
--- necessary.
---
--- A host names what it can do when it starts the machine: some of `Draw`, `Keys`, `Lock`, `Screen` and `Tailnet` (lib/able.tl). Without `Lock` or `Draw`, the
--- messages for these need not do anything.
---
--- A link in the HTML of a message has the attribute `data-press` or `data-open`. A click on it is the call `press` or `plumb` to `ctl`, with the value of that
--- attribute.
---
--- A position in a text is a number of UTF-16 units, from 0. A range has `from` and `to`, the position after its end. An `id` is that of a window or of
--- a column, or `page`.

local record Host
  enum Kind
    -- Messages that say how something is now. A newer one replaces an older one of the same kind and id.
    -- Two are different: `more` adds to a text, and `times` changes only the times that it names.

    --- The columns and their windows, in `columns`, and which columns are in view. What is not in it is gone. The host draws the columns with `seen`
    --- beside each other. The others wait at their left and right, in the same order. If only the view changed, the host moves the columns there.
    --- With `id`, the layout is the answer to an act on that part, or the next message goes to it.
    ---
    --- The program gets this in `page/room`: the `width` of the host, `least`, the minimum width of a column, and `single`, whether it shows one column,
    --- however wide it is. `page/ctl` moves the view: `left`, `right`, `turn BY` and `column N`. `ID/ctl` has `first` for a column to which
    --- the host has moved itself, `size` for a click on the handle of a column or a window, `focus` for a window that
    --- is out of view, and `next` or `previous` after a scroll over a column to the window below or above. After a drag in the map, `ID/ctl` has
    --- `move COLUMN N` for a window and `move N` for a column: the new place, from 1, among the others there. After a drag of a window by its handle, it
    --- has `drop COLUMN Y`: into that column, Y points below the first window in view there. A column has `drop X`, X points from the left side of the page.
    --- After one of a line, `ID/ctl` has `divide SIZE`, the new size of the window above `ID` or of the column at its left, in points. A layout is always
    --- the answer to such an act.
    ---
    --- During the drag, or a scroll before it is far enough for `next`, `try` and the same act, such as `try divide 300`, gets the layout that the act would give. It has `tries`, and nothing else changes.
    --- `try` alone gets the present layout in this way. A host sends the next one only after it has drawn the answer to the last one, and then only the
    --- newest. A layout without `tries` that comes meanwhile is a change by something else, so the host sends the heights in `page/room` and then its act
    --- again, or ends the drag. What a host reports in `page/room` must be from a layout without `tries`. After a drag in the map, a host shows what the person dragged
    --- at its new place until the next layout comes. For each window, `page/room` has the height of its tag,
    --- `tag`, and of all its text, `text`, its height now, `high`, and its maximum height if it has one, `most`.
    "layout"
    --- How many windows a column shows, in `rows`.
    "strip"
    --- What the number of each column and the letter of each window show, in `signs`, by their ids. The handle of a window shows its sign too.
    "signs"
    --- The tag of `id`, in `text`.
    "tag"
    --- The words in the tag of `id` that are commands, as pairs of positions in `ranges`, and the `name` of the window, or "".
    --- `prints` is true if the window shows the output of a line, and not a file. The host then follows the end of its text.
    --- `dim` has those of them that have nothing to do now, such as `Undo` without a change. A press on one does nothing. `lit` has those that stand out
    --- also in a window that is not active: `Put`, if the text is not saved.
    ---
    --- `rest` is the part of the tag that is not in sight while nobody uses the tag, as a pair of positions: the commands. Without it, all of the tag shows. A host
    --- shows `…` in its place, in the color of a command if `lit` has one. It shows all while the cursor is in the tag, or after the mouse has rested on
    --- the name or on `…`. On a touch screen, a tap there does that, and the next tap outside ends it. Such a press runs no command. The rows that the tag then has
    --- more lie over the text, and the host does not report their height.
    "words"
    --- The right end of the tag of `id`, in `html`. For a window also what its program does now, `work`, and what it says about that, `says`.
    "status"
    --- How to show the window `id`, in `state`.
    "state"
    --- The text of the window `id`, in `text`, and the number `n` of this update of it.
    "body"
    --- The text in the field for messages of the window `id`, in `text`. A window whose state has `input` has this field, below its text. The host writes
    --- each change of it to `ID/draft`. Enter, Cmd+Enter and the button `Send` are the call `say` to `ctl`, and Cmd+Shift+Enter is
    --- `say now`, which interrupts the program. Shift+Enter breaks the line, and so does Enter if the state has `lines`. Letters that the person types in the text of the window go to this field.
    "draft"
    --- The line above the field for messages of the window `id`, in `html`, or "" for none.
    "above"
    --- More `text` at the end of the window `id`, and the number `n` of this update of its text.
    "more"
    --- The rendered text of the window `id`, or what changed in it: `blocks` take the place of `gone` blocks from the number `from` on. Without `gone`,
    --- they take the place of all. The other blocks stay as they are, with their elements. `ahead` is the length of the source before the first block. The
    --- places fit the text that the host has now ([`Host.Block`]).
    "html"
    --- The marked texts in the window `id`, in `marked`, for its text of `units` length. A host leaves out those for another text, as the next ones come.
    "marks"
    --- The marks that are drawn on the window `id`, in `marks`, and the `tool` with which the person draws there now: `pen`, `arrow`, `box`, `text` or `erase`. Without
    --- `tool` the person does not draw. `comments` has the open comments on the window. With `page` as the id, the person wants to draw on the active window.
    "drawing"
    --- The syntax colors of the window `id`, for its text of `units` length. `colors` has a list for each color: the distance from the start of the
    --- last range, then the length, for each range. Without `colors` the text has none.
    "colors"
    --- The headings of the window `id` and their sections, in `sections`, for its text of `units` length. If that is not the text that the host has, this
    --- fits the next one. When the text changes, a host moves the sections with it until the next message. It hides the closed ones, and shows a sign at
    --- each heading. A click on that is the line `fold AT` of `ctl`, and with Option `fold AT all`: all sections of that level. `reveal AT` opens
    --- those that hide a position.
    "sections"
    --- What the words after the bar of the tag of `id` are for, in `how`: `look` for a search, `comment` for a comment on the text, `words` for the program
    --- of the window, `list` for the choice in a list, or nothing for a line to run. With `list`, the host shows only the line. With `jump`, the cursor goes
    --- to the end of the tag, or without `how` back to the text.
    "mode"
    --- The matches of a search in the window `id`, as pairs of positions in `ranges`.
    "finds"
    --- The list below the tag of `id`, in `choices`, and the number of the chosen one, `at`: 0 if nothing fits, and nothing if there is no list any
    --- more. The host sends the keys of the list and a press on a line to `ctl`, as `pick up`, `pick down`, `pick write` for Tab, or
    --- `pick N`. For `Go` and `Do` (`does`), it writes the word and a space after the bar of the page.
    "choices"
    --- The short forms of the times in the rendered texts, in `times`.
    "times"
    --- The colors, fonts and sizes, in `theme`. The first one comes before the first `layout`.
    "theme"
    --- The commands of the shortcuts, by key, in `shortcuts`. `own` has the words of the tags of which the person has an own version. The page sends a
    --- press on one of them, or its key, to the program, and does not do it itself.
    "shortcuts"

    -- Messages that ask for one action, in their order.

    --- The program has sent its first state.
    "ready"
    --- The program has done the call `n` in `took` ms, or refused it with `error`.
    "did"
    --- Give the cursor to `id`.
    "focus"
    --- The window `id` is the active one now, because the last one has left the view or the person has scrolled to this one. If the cursor was in a
    --- window, it goes there. On a touch screen, the keyboard goes away instead. The host names each other window that becomes active: `ID/ctl` has `held`
    --- with its selection. Here it answers with `dot`. If the program has not done the last `held` yet, the person has chosen another window since, and
    --- the host takes no notice of this, nor of `place` with `lost`.
    "active"
    --- Scroll to `id`, which has appeared because of the person.
    "came"
    --- Show the range in the window `id`. With `jump` the person went there, and can go back.
    "show"
    --- Select the range in the window `id`. With `mine` the person asked for it.
    "select"
    --- Light up the range in the window `id`, which a program has changed.
    "light"
    --- Follow the end of the window `id`.
    "latest"
    --- Scroll to the start of the window `id`.
    "top"
    --- Put the cursor at the end of the tag of `id`, or of its text if its state has `console`. With `to`, put it at that position of the tag, if the tag
    --- has the cursor already. With `body` too, that is a position of the text. On a touch screen, the tag of a new column does not take the cursor, because
    --- the keyboard would cover the column.
    "cursor"
    --- Bring the window `id` to the place that the host sent (`where`), `data`, in the form of the host: `before` its first text, `back` after a jump, or `lost` after the
    --- active window was closed (`how`).
    "place"
    --- Put the cursor in the field for an answer to the comment `how` of the window `id`. With `text`, only put these words back into the field, because they
    --- could not be added.
    "answer"
    --- Do the command `how` for the window `id`, such as `Look WORDS` or `More`. It needs the selection, the cursor or the search of the page.
    "does"
    --- Show all windows small.
    "map"
    --- The person has gone back by one jump, which `page/ctl` reports as `jumped`. A host with a history of its own goes back there too. If the person goes
    --- through that history, `page/ctl` has `go BY`.
    "back"
    --- The picture `name`, in base64 in `data`.
    "picture"
    --- Open the address `text` outside of the page.
    "browse"
    --- Start the program again.
    "restart"
    --- Lock the machine. With the `name` "new", only make a passkey for that, where the host has passkeys.
    "lock"
    --- Open the environment `name`, or the first one with an empty name, and make it if it is new. It has a disk, keys and a lock of its own. The machine of
    --- this one is saved before, if the host can do that. The name has only small letters, digits, `_`, `-` and `.`.
    "switch"
    -- Questions. The host writes the answer to `page/answer` (lib/asks.tl).

    --- Say how the host is now: [`Facts`], in `facts`.
    "info"
    --- Say what the person has selected in the window `id`: what `held` has, in `dot`, and the number of the last update of its text, in `on`.
    "sel"
    --- Use the clipboard of the computer, for the files of lib/snarf.tl. With `how`
    --- `types`, the answer has the `types` of all forms in the clipboard, such as `text/plain`. With `read`, it also has `forms`: the bytes of the form
    --- `name`, or of all forms without a name, in base64 and by type. With `copy`, the host makes `forms` the content of the clipboard. If that fails,
    --- the answer has an `error`. A host uses the usual types of the web for the forms of its system: an image is `image/png`, and a text with a
    --- format is `text/html`.
    "snarf"
    --- Make a picture of the window `id`, or of the whole page without an id, for the files of lib/pictures.tl. The
    --- answer has the PNG in base64, `data`. The picture has one pixel for each point, and what the person
    --- sees now: the scroll position, the selection, the colors. A window that is not in view gets the height of its column. Only a host with the word
    --- `Screen` gets this.
    "screen"
  end

  --- A window in the layout, with its share of the space.
  record Row
    id: string
    --- Its share of the height of the windows in view. A window out of view keeps the share that it had.
    size: number
    --- Whether it is in view in its column. The others wait above and below it, in the same order, and a host shows a letter for each. The page has the letters of all at the right of the
    --- tag of the column, with two lines that mark those in view.
    seen: boolean
    --- The letter of its handle, by its place in the column: a to z, then aa, ab and so on.
    letter: string
    --- `all` if the window has all the space, also more than its text needs, `own` if it has the height that the person gave it, also more than its text
    --- needs, or `tag` if only its tag shows.
    how?: string
  end
  record Column
    id: string
    --- The name that a program gave it (lib/acme.tl).
    name?: string
    --- Its share of the width. A column out of view has that of the place where it would be.
    size: number
    windows: {Row}
    --- How many windows it shows, if it has a number of its own. Otherwise that of `strip` counts.
    rows?: integer
    --- Whether it is in view.
    seen: boolean
  end

  --- What the number of a column or the letter of a window shows.
  record Sign
    --- `waits`, `failed`, `works` or `done`: what its program does, or the most urgent of the programs in the column. Nil if there is nothing to know.
    --- A host fills the background: orange for the first two, because they need the person, gray for `works` and blue for `done`. Work that takes less
    --- than a second does not show.
    state?: string
    --- What it stands for, in words, such as `3: +Demo waits for you, b.txt`.
    about: string
  end

  --- A marked text in a window: its range in the source. After each change of the text, the program sends them again. Until then a host moves
  --- them with the words.
  record Marked
    from: integer
    to: integer
  end

  --- A key that a program asks for. The host shows a field for it with the words `prompt`. A key is the text `begins`, which is a regular expression, and
  --- at least 8 characters without spaces. For any other text, the field stays and shows the words `wrong`. The host keeps the key for the server `host`, no program
  --- receives it, and the line `typed key:HOST` of `ctl` says that it is there. With `forget`, a program asks to delete the key for `host`. The host shows
  --- a button that names the host, and the line `forgot key:HOST` says that the person pressed it and that the key is gone.
  record Ask
    host: string
    begins: string
    prompt: string
    wrong: string
    forget?: boolean
  end

  --- How the host shows a window.
  record State
    --- Whether it shows the rendered text, and not the source.
    rendered: boolean
    --- Whether its program runs.
    running: boolean
    --- Whether its text has changes that are not in its file.
    changed: boolean
    --- Whether its program takes messages: the window has a field for them, and the lines that the person types in the tag are messages too.
    input: boolean
    --- Whether Enter begins a new line in that field. Otherwise it sends the message, and Shift+Enter begins a line.
    lines?: boolean
    --- Whether a person can write in it at once.
    free: boolean
    --- Whether it is only as high as its text.
    fits: boolean
    --- Whether a program takes the lines that the person types at the end of its text.
    console: boolean
    --- The key that a program asks for.
    asks?: Ask
    --- Whether its source is Markdown, so that a host shows signs at its headings.
    markdown: boolean
    --- The distance of the tab stops in its source, in letters. The program changes it with the text, so that columns line up.
    tab: integer
  end

  --- A heading in a text, which goes from `at` to before `from`, and its section, which goes from there to before `to`. A section without a text has no sign.
  record Section
    at: integer
    from: integer
    to: integer
    closed: boolean
  end

  enum Shape
    "pen"
    "arrow"
    "box"
    "text"
    --- Only for lib/drawing.tl. The host gets comments apart from the marks, in `comments`.
    "comment"
    --- Only a tool: a drag removes the marks that it crosses.
    "erase"
  end
  --- Words in the text of a window. The host knows the rectangle in which they stand now. Without words, that is the start of the text, without a size.
  record Spot
    from: integer
    to: integer
    --- The words are the source of a picture, or, without words, the whole text of the window can be one. Then its rectangle counts.
    picture?: boolean
    --- For a picture: its width when the mark was drawn. If it has another width now, all distances of the mark change with it.
    wide?: number
  end
  --- A mark on a window (lib/drawing.tl). If its words are not in sight, as in a fold, the mark is not either.
  --- When the person edits the text, the host only moves the words behind the change. The program sends the marks again if that is not enough.
  record Mark
    id: string
    kind: Shape
    on: Spot
    --- The words at the end of an arrow.
    to?: Spot
    --- The two corners of a box, the two ends of an arrow, or the start of a text. A point is `u v x y`: from the left of the words `u` times their width
    --- and `x` points, from the top `v` times their height and `y` points. The end of an arrow counts from the words `to`, if there are some. An
    --- arrow without points goes from the side of the one words to the near side of the others.
    points?: {{number}}
    --- The lines of a pen, as `d` in SVG with only `M` and `L`, in points from the top left of the words.
    path?: string
    text?: string
    --- The same text in the lines that the window shows.
    lines?: {string}
    --- Whether the words were deleted. The mark is then at a letter beside their place.
    pale?: boolean
  end
  --- Where the words of one block of a rendered text come from: four numbers for each run of words that has a place in the source. These are the distance
  --- in the text of the block from the end of the last run, the same distance in the source, the length of the run, and 0. If the last number is not 0, the
  --- run stands as a whole for that many units of the source, such as `<` for `&lt;` in a summary. The first distances count from the start of the block.
  --- The text of a block is all text between its tags, with each line break, also that of a chart, and one U+FFFC for each image. The runs rise in both
  --- texts. Words without a run are not from the source.
  ---
  --- `# One *two*` is `<h1>One <em>two</em></h1>` with the places `[0,2,4,0,0,1,3,0]`: `One ` is at 2, and `two` at 7.
  type Places = {integer}
  --- A block of a rendered text. Its HTML is one element. `size` is the length of its source to the start of the next block, so the sizes of the blocks before
  --- it, and `ahead`, give its place.
  record Block
    html: string
    places: Places
    size: integer
  end
  --- A text of a comment. Its HTML begins with who wrote it and with the time, which is a `time` as in a rendered text.
  record Said
    text: string
    html: string
  end
  --- An open comment on words of a window. The host shows its texts and a field for an answer as a group under the line of the words, and at the end of
  --- that line a sign with the number of the texts. If the comment is `folded`, it shows only the sign. A press on it writes `folded` for this comment, and
  --- with Option for `all` on the window. The host moves the words behind a change as those of a mark. Lines of `ctl`: `comment {"text":"two cups","start":4,"end":12,"words":"enough?"}` makes a
  --- comment on the selection, `comment {"id":"k3x9a7bq","words":"yes"}` adds an answer, and `comment {"id":"k3x9a7bq","closed":true}` closes it.
  --- `comment {"id":"k3x9a7bq","folded":true,"all":true}` folds all. After each change of the field, `comment {"id":"k3x9a7bq","draft":"ye"}` has its words, so that a
  --- comment with unsent words stays when another closes it. The host empties the field when it sends them.
  record Remark
    id: string
    on: Spot
    says: {Said}
    --- The last text in one line after its writer, such as `you: is this still true?`, and how many there are if there are more.
    line: string
    --- Whether the words were deleted. The comment is then at a letter beside their place.
    pale?: boolean
    folded?: boolean
    --- Whether another has closed it while the person types an answer.
    closed?: boolean
    --- What the person has typed for it and not sent yet. It is for the field of a group that the host makes anew.
    draft?: string
  end
  --- A word of the text, or the source of a picture: a range in the `text` of [`Near`], and its rectangle.
  record Word
    from: integer
    to: integer
    x: number
    y: number
    w: number
    h: number
  end
  --- The words near a stroke, in their order: a part of the source, which starts at `at`, and the words of it that the window shows.
  record Near
    at: integer
    text: string
    words: {Word}
  end
  --- What the person drew: the line `stroke` of `ctl`. All numbers are points from the start of the text, before a scroll. The program chooses the words
  --- that the mark is on. A line of the pen soon after another one and beside it belongs to the same mark.
  record Stroke
    kind: Shape
    --- The mark that the person changed. With only `kind`, `id` and `text`, its words changed and not its place.
    id?: string
    --- `x1 y1 x2 y2` of a box or an arrow, or `x y` of a text.
    points?: {number}
    path?: string
    text?: string
    near?: Near
    --- The end of an arrow that the person moved, 1 or 2. The other one stays on its words, and `on` or `to` has the present rectangle of these.
    moved?: integer
    on?: {number}
    to?: {number}
  end

  enum Scheme
    "dark"
    "light"
    --- As the computer of the person says.
    "both"
  end
  enum Side
    "top"
    "bottom"
  end
  --- The colors, each as #rrggbb or #rrggbbaa.
  record Colors
    --- The tag of the page.
    top?: string
    --- The tag of a column.
    column?: string
    --- The tag of a window.
    tag?: string
    --- The body.
    paper?: string
    --- The lines between the parts.
    line?: string
    --- Tags and headings.
    ink?: string
    --- The text of a body.
    text?: string
    --- Less important text.
    soft?: string
    --- Links and commands.
    link?: string
    --- Behind code.
    field?: string
    --- The selection.
    pick?: string
    --- What a program marked.
    marked?: string
    --- New text by someone else.
    new?: string
    --- The position of a deletion.
    gone?: string
    --- The marks that a person draws.
    pen?: string
    --- Syntax colors.
    c_comment?: string
    c_keyword?: string
    c_string?: string
    c_number?: string
    c_constant?: string
    c_function?: string
    c_type?: string
    c_property?: string
    c_operator?: string
    c_heading?: string
    c_link?: string
    c_strong?: string
    c_emphasis?: string
    c_quote?: string
    c_mark?: string
    --- The added and the removed lines of a diff.
    c_added?: string
    c_removed?: string
  end
  record Sizes
    --- The font of rendered texts, in points.
    size?: number
    --- The font of tags, code and plain texts, in points.
    mono_size?: number
    --- The height of a line, in times of its font.
    spacing?: number
    --- The space beside a text, in points.
    pad?: number
    --- The radius of the corners, in points.
    round?: number
    --- The maximum width of a line of text, in times of `size`.
    width?: number
    --- The minimum width of a column, in times of `size`.
    column_width?: number
  end
  --- The sizes in a rendered text. Fonts are in times of the font around them (that of a time is in times of `size`), and lines and spaces in times of the font of their words.
  record Rendered
    h1?: number
    h2?: number
    h3?: number
    --- The font of code in a block, of a time, and of the line of an action.
    code?: number
    time?: number
    fold?: number
    --- The height of a line in a heading of the first level, in another heading, and in the line of an action.
    h1_line?: number
    heading_line?: number
    fold_line?: number
    --- The space above and below a heading.
    heading_above?: number
    heading_below?: number
    --- The space below a paragraph, a list, a table and code, and that below a form or another block of a view.
    paragraph?: number
    block?: number
    --- The space above a rule, and above the words of the person in the transcript of an agent.
    section?: number
    --- How far a list stands to the right.
    list?: number
  end
  --- How everything looks: the file theme.tl of the person (lib/theme.tl). The message always has all of them
  --- except `night`.
  record Theme
    scheme?: Scheme
    colors?: Colors
    --- The colors by night, if `scheme` is `both`.
    night?: Colors
    --- The names of the fonts for rendered texts, the first one that is there. A name can be one of CSS, such as `system-ui`.
    sans?: {string}
    --- The same for tags, code and plain texts.
    mono?: {string}
    sizes?: Sizes
    rendered?: Rendered
    --- The side of the tag of a window.
    tags?: Side
  end

  --- What a host tells about itself and the system, for a report of a fault (apps/Info). It leaves out what it cannot know. It tells nothing secret.
  record Facts
    --- What draws the windows, such as `page` or `app for the Mac`.
    app: string
    --- The site of the page, and whether the browser runs it as an installed app.
    address?: string
    installed?: boolean
    --- The name of the open environment, or "" for the first one, and the names of all that exist, without the first one (message `switch`).
    name?: string
    names?: {string}
    --- The version of an app, with the number of its build.
    version?: string
    --- The commit of cosmic-lua/use from which the host and the files in /use were made, and that of the site as it is published now.
    commit?: string
    newest?: string
    --- The system with its version, and the model of the device.
    system?: string
    device?: string
    --- The browser with its version, and all that it says about itself.
    browser?: string
    agent?: string
    cores?: integer
    --- In bytes.
    memory?: number
    --- The size of the page in points, and the pixels of a point.
    width?: number
    height?: number
    scale?: number
    --- The bytes that the host stores, and those that it can still store.
    used?: number
    free?: number
    --- Whether a key of the person encrypts the disk.
    locked?: boolean
    tailnet?: boolean
  end

  --- A line of the list below a tag, and the words at its right end, such as a key.
  record Choice
    text: string
    note?: string
    --- Whether it is a command of a tag, which has the color of one.
    here?: boolean
  end

  --- A line of the program. The fields that go with each `kind` are above.
  record Message
    kind: Kind
    id?: string
    text?: string
    html?: string
    blocks?: {Block}
    gone?: integer
    ahead?: integer
    name?: string
    ranges?: {{integer}}
    dim?: {{integer}}
    lit?: {{integer}}
    rest?: {integer}
    from?: integer
    to?: integer
    jump?: boolean
    mine?: boolean
    columns?: {Column}
    tries?: boolean
    rows?: integer
    signs?: {string: Sign}
    state?: State
    work?: string
    says?: string
    prints?: boolean
    marked?: {Marked}
    marks?: {Mark}
    comments?: {Remark}
    tool?: string
    colors?: {string: {integer}}
    sections?: {Section}
    units?: integer
    choices?: {Choice}
    at?: integer
    times?: {string: string}
    theme?: Theme
    shortcuts?: {string: string}
    own?: {string}
    how?: string
    body?: boolean
    n?: integer
    --- For `body`: this is the output of another run, so show it from its start and follow it.
    anew?: boolean
    took?: number
    error?: string
    data?: string
    forms?: {string: string}
  end

  --- A line of the host: the person wrote `data` to `path`. The paths are those of apps/windows/main.tl.
  record Call
    n?: integer
    --- For a text that the person changed: the number of the last update of it (`body` or `more`) that the host has shown. The program then keeps
    --- what others changed after that. For a line of `ctl`, it is that of the text in which the selection is (`held`).
    on?: integer
    --- For a text with closed sections: the position of the cursor after the change. If it is in such a section, that opens.
    at?: integer
    --- For the text of a console: the number of lines that Enter or a paste ended. They run.
    lines?: integer
    path: string
    data: string
  end
end

return Host
