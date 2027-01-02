--- What the keys `Run`, `Now` and `Comment` do. It depends on the window, on its selection, and on the words after the bar of its tag.

--- What the person has at that moment.
local record State
  --- Whether the cursor is in the tag.
  here: boolean
  --- Whether the tag waits for the words of a comment, and whether it has some.
  asking: boolean
  words: boolean
  --- Whether words are selected in the text, and whether they are those of a comment that the window has just shown.
  selected: boolean
  shown: boolean
  --- Whether the tag has the command `Send`, and whether the text belongs only to the person.
  sends: boolean
  free: boolean
  --- Whether the window shows the rendered text, and whether a program takes the lines at the end of it.
  rendered: boolean
  console: boolean
end

local enum Act
  --- Makes a comment of the words in the tag. If they are missing, the tag asks for them.
  "comment"
  --- Shows a comment that is there already.
  "answer"
  --- Sends the selection or the whole text. With `now`, the program stops its work for it.
  "send"
  "now"
  --- Runs the selection, or the line at the cursor.
  "run"
  --- Does what Enter does in the text of a console.
  "enter"
end

local record Module
  type State = State
  type Act = Act
  of: function(what: string, state: State): Act?
end

--- Returns what `what` does: `Run`, `Now` or `Comment`. Returns nil for nothing.
function Module.of(what: string, state: State): Act?
  local noting = state.here and state.asking and state.words
  if what == "Comment" then
    return if noting or (state.selected and not state.shown) then "comment" else "answer" end
  end
  if noting then return "comment" end
  if what == "Now" then return "now" end
  -- The cursor is in the text, or the words of a comment on the text are not there yet.
  local in_text = not state.here or state.asking
  if state.selected and in_text and not (state.free and state.sends) then return "run" end
  if state.console and in_text and not state.rendered and not state.asking then return "enter" end
  if state.sends then return "send" end
  return if state.here or state.rendered then nil else "run" end
end

return Module
