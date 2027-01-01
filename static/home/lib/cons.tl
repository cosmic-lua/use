--- The text that a person or another program has sent to the program of a window, and that this program has not read yet. The program reads it from the
--- file `cons` of the window (lib/acme.tl).
---
--- It is a part of the body: it starts at the output point, and the person's unsent draft comes after it. The person can still change it there, so this
--- module keeps only where each sent text ends. The rules are those of a window of rio in Plan 9.

local Poll = require("cosmic.poll")

--- The end of a sent text, as the number of bytes of the body before it.
local record Sent
  mut at: integer
  --- Whether the reader gets an end after it: it is one text, and not a line for a shell.
  whole: boolean
end

--- What a read takes.
local record Taken
  --- The number of bytes after the output point.
  bytes: integer
  --- Whether a whole text ends there.
  ends: boolean
end

--- After `fieldon` the text is no part of the body: the program gets it as it is, and shows it itself if it wants to.
local class Cons
  mut sent: mut {Sent}
  --- Whether Enter only breaks the line, and `Send` sends the whole draft (hold mode).
  mut hold: boolean
  --- Whether the window has a field for messages, and the messages that the program has not read.
  field: boolean
  texts: mut {string}
  --- Whether the console stays after the program has ended. The next text then starts the program again.
  mut keeps: boolean
  --- The number of programs that read.
  mut readers: integer
  --- Whether the window shows a file, and whether as a page. It does that again when nobody reads and Enter does not only break the line.
  guest: boolean
  rendered: boolean
  --- Whether the window or its program is gone.
  mut closed: boolean
  news: Poll.Notifier

  --- Returns the number of bytes of the body before the draft. `point` is the output point.
  function draft(self, point: integer): integer
    local last = self.sent[#self.sent]
    return if last ~= nil then math.max(last.at, point) else point end
  end

  --- Records that the draft was sent up to `at`.
  function send(self, at: integer, whole: boolean)
    self.sent[#self.sent + 1] = { at = at, whole = whole }
    self.news:notify_all()
  end

  --- Moves the ends after a change of the body: at the byte `at`, `now` bytes replaced `was` bytes.
  function moved(self, at: integer, was: integer, now: integer)
    for _, one in ipairs(self.sent) do
      one.at = Cons.after(one.at, at, was, now)
    end
  end

  --- Takes what is there for a read of `count` bytes. `text` returns a part of the body. Returns nil if there is nothing.
  function take(self, point: integer, count: integer, text: function(from: integer, last: integer): string): Taken?
    local first = self.sent[1]
    if first == nil then return nil end
    local bytes = math.max(math.min(first.at - point, count), 0)
    -- A shell gets one line at a time, as from a terminal.
    if not first.whole then bytes = text(point + 1, point + bytes):find("\n", 1, true) or bytes end
    local ends = point + bytes >= first.at
    if ends then table.remove(self.sent, 1) end
    return { bytes = bytes, ends = ends and first.whole }
  end

  --- Adds a message for a program whose window has a field.
  function put(self, text: string)
    self.texts[#self.texts + 1] = text
    self.news:notify_all()
  end

  --- Takes at most `count` bytes of the first message, and whether it ends there. Returns nil if there is none.
  function next(self, count: integer): (string, boolean) | (nil)
    local first = self.texts[1]
    if first == nil then return nil end
    if #first <= count then
      table.remove(self.texts, 1)
      return first, true
    end
    self.texts[1] = first:sub(count + 1)
    return first:sub(1, count), false
  end

  --- Returns a console for the next start of the program, with the texts that this one has not read. It ends the reads of this one.
  function again(self): Cons
    self:close()
    local cons = Cons.new(false, self.rendered, if self.field then self.texts else nil end)
    cons.keeps, cons.sent = self.keeps, self.sent
    return cons
  end

  --- Ends each read that waits, and each later one.
  function close(self)
    self.closed = true
    self.news:notify_all()
  end
end

--- Returns the console of a window. `guest` and `rendered` are the fields of that name. With `texts`, the window has a field for messages, and
--- these are the texts that its program has not read.
function Cons.new(guest: boolean, rendered: boolean, texts?: mut {string}): Cons
  return { sent = {}, hold = false, keeps = false, field = texts ~= nil, texts = texts or {}, readers = 0, guest = guest, rendered = rendered, closed = false, news = Poll.notifier() }
end

--- Returns the place `place`, a number of bytes before it, after a change of the text. A text that comes in at the place itself goes behind it.
function Cons.after(place: integer, at: integer, was: integer, now: integer): integer
  if at > place then return place end
  return if at + was - 1 < place then place + now - was else at - 1 end
end

return Cons
