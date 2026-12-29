--- Stores the conversations of the agents in the database of `cosmic agent`, whose tables `cosmic docs cosmic.agent.sessions` describes. So
--- `cosmic agent show` and a query find what an agent in a window did, whichever program gave its answers.

local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Sessions = require("cosmic.agent.sessions")
local Sqlite = require("cosmic.sqlite")

local record Session
  --- The result of a turn of a program that sends its own requests, such as Claude Code.
  record Turn
    model: string
    effort: string
    system: string
    --- When the turn began, by [`Clock.now_ns`].
    began: integer
    --- What the program said about the turn, as it came. Claude Code gives the tokens there.
    line: Json.Value
    --- In USD.
    cost?: number
    --- Why the turn failed.
    error?: string
  end
end

local opened: Sqlite.Handle? = nil
--- Returns the database. It is opened at the first use, because most windows start faster than it opens.
function Session.db(): Sqlite.Handle
  local db = opened or assert(Sessions.open(assert(Fs.data_dir("cosmic")) .. "/agent/sessions.db"))
  opened = db
  return db
end

--- Starts a session in the folder `cwd`, and returns its id.
function Session.start(cwd: string, model: string): integer
  return assert(Sessions.start(Session.db(), cwd, model, Clock.now_ns() // Clock.seconds(1)))
end

--- Returns the session `id`, or nil if the person deleted it.
function Session.load(id: integer): Sessions.Loaded?
  local loaded, _ = Sessions.load(Session.db(), id)
  return loaded
end

--- Adds a message to the session `id`. `served` is the whole name of the model that wrote it.
function Session.add(id: integer, role: string, content: Json.Value, model: string, served?: string)
  assert(Sessions.add(Session.db(), id, { role = role, content = content }, model, nil, served))
end

--- Adds the turn `turn` to the requests of the session `id`.
function Session.turn(id: integer, turn: Session.Turn)
  -- A turn is several requests of the program. Their tokens stay in `reply`, because the columns are those of one request.
  assert(Sessions.request(Session.db(), id, { started = turn.began // Clock.ms(1), ms = (Clock.now_ns() - turn.began) // Clock.ms(1), model = turn.model, effort = turn.effort,
    max_tokens = 0, betas = "", system = turn.system, status = if turn.error == nil then 200 else 0 end, error = turn.error, headers = "{}", shape = "{}",
    reply = assert(Json.encode(turn.line)), cost = turn.cost }))
end

return Session
