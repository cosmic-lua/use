--- The person's file `settings.tl`. Apps read it with [`Settings.now`] and change it with [`Settings.set`].

local Data = require("lib.data")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Own = require("lib.own")
local Shape = require("cosmic.shape")

local record Settings
  record Page
    --- The number of columns in view, if they fit.
    columns?: integer
    --- The number of windows in view in each column.
    windows?: integer
    --- What Enter does in the field for a message: `send`, or `line` for a new line.
    enter?: string
  end
  record Column
    --- The words in the tag of a new column.
    tag?: string
  end
  record Agent
    --- The words in the tag of a new agent.
    tag?: string
    --- The model and the effort that a new agent starts with, or "".
    model?: string
    effort?: string
    --- Nothing uses this any more. A file of a person can still have it, and an unknown key is a fault.
    claude_socket?: string
  end
  record File
    page?: Page
    column?: Column
    agent?: Agent
  end
end

local FILE_NAME <const> = "settings.tl"
local FILE_SHAPE <const> = Shape.record_of("Settings.File"):strict()

--- Returns the errors in the person's settings.
function Settings.faults(): {string}
  return Data.file(FILE_NAME, Own.text(FILE_NAME), FILE_SHAPE.spec):sorted()
end

--- The last settings in /use without an error.
local first: Data.File? = nil

--- Returns the settings, which have all values. If the person's file has an error, they are those that came with cosmic.
function Settings.now(): Settings.File
  local came = Data.file(FILE_NAME, Own.original(FILE_NAME), FILE_SHAPE.spec)
  if #came.faults > 0 and first ~= nil then came = first! end
  first = came
  local mine = Data.file(FILE_NAME, Own.text(FILE_NAME), FILE_SHAPE.spec)
  return assert(FILE_SHAPE:into(if #mine.faults == 0 then Data.over(came.values, mine.values) else came.values end))
end

--- Writes the value `name` of `whose`, such as `model` of `agent`. The rest of the file stays as it is, with its comments. Returns nil and a Failure if
--- the file has an error or cannot be written.
function Settings.set(whose: string, name: string, value: string | integer): (true) | (nil, Failure)
  local fault = Settings.faults()[1]
  if fault ~= nil then return nil, Failure.new(fault) end
  local new, why = Data.set(FILE_NAME, Own.text(FILE_NAME), { whose, name }, value)
  if new == nil then return nil, why end
  return Fs.write(Own.HOME .. "/" .. FILE_NAME, new)
end

return Settings
