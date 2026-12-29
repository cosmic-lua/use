--- Stores the conversations of the agents in the database of `cosmic agent`, whose tables `cosmic docs cosmic.agent.sessions` describes. So
--- `cosmic agent show` and a query find what an agent in a window did, whichever program gave its answers.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Sessions = require("cosmic.agent.sessions")
local Sqlite = require("cosmic.sqlite")

local record Session
  id: integer
  --- When it started, in Unix seconds. After the person deletes the database, another session can get the same id, but not the same time.
  began: integer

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
--- Returns the database. It is opened at the first use, because a window starts faster without it.
function Session.db(): (Sqlite.Handle) | (nil, Failure)
  local before = opened
  if before ~= nil then return before end
  local folder, unmade = Fs.data_dir("cosmic")
  if folder == nil then return nil, unmade end
  local db, why = Sessions.open(folder .. "/agent/sessions.db")
  if db == nil then return nil, why end
  opened = db
  return db
end

--- Starts a session in the folder `cwd`.
function Session.start(cwd: string, model: string): (Session) | (nil, Failure)
  local db, unopened = Session.db()
  if db == nil then return nil, unopened end
  local began = Clock.now_ns() // Clock.seconds(1)
  local id, why = Sessions.start(db, cwd, model, began)
  if id == nil then return nil, why end
  return { id = id, began = began }
end

--- Returns whether the database still has `session`.
function Session.exists(session: Session): (boolean) | (nil, Failure)
  local db, unopened = Session.db()
  if db == nil then return nil, unopened end
  local began, why = Sessions.began(db, session.id)
  if began == nil then return nil, why end
  return began == session.began
end

--- Returns the conversation of `session`.
function Session.load(session: Session): (Sessions.Loaded) | (nil, Failure)
  local db, unopened = Session.db()
  if db == nil then return nil, unopened end
  return Sessions.load(db, session.id)
end

--- Adds a message to `session`. `served` is the whole name of the model that wrote it.
function Session.add(session: Session, role: string, content: Json.Value, model: string, served?: string): (true) | (nil, Failure)
  local db, unopened = Session.db()
  if db == nil then return nil, unopened end
  return Sessions.add(db, session.id, { role = role, content = content }, model, nil, served)
end

--- Adds `turn` to the requests of `session`.
function Session.turn(session: Session, turn: Session.Turn): (true) | (nil, Failure)
  local db, unopened = Session.db()
  if db == nil then return nil, unopened end
  local reply, unwritten = Json.encode(turn.line)
  if reply == nil then return nil, unwritten end
  -- A turn is several requests of the program. Their tokens stay in `reply`, because the columns are those of one request.
  local id, why = Sessions.request(db, session.id, { started = turn.began // Clock.ms(1), ms = (Clock.now_ns() - turn.began) // Clock.ms(1), model = turn.model, effort = turn.effort,
    max_tokens = 0, betas = "", system = turn.system, status = if turn.error == nil then 200 else 0 end, error = turn.error, headers = "{}", shape = "{}", reply = reply, cost = turn.cost })
  if id == nil then return nil, why end
  return true
end

return Session
