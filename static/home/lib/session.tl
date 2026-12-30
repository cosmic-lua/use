--- Stores the conversations of the agents in the database of `cosmic agent`, whose tables `cosmic docs cosmic.agent.sessions` describes. So
--- `cosmic agent show` and a query find what an agent in a window did, whoever gave its answers. The id of the session is the id
--- of the window.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Sessions = require("cosmic.agent.sessions")
local Sqlite = require("cosmic.sqlite")

local record Session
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

--- Starts the session `id` in the folder `cwd`, if the database does not have it.
function Session.enter(id: string, cwd: string, model: string): (true) | (nil, Failure)
  local db, unopened = Session.db()
  if db == nil then return nil, unopened end
  local began, unread = Sessions.began(db, id)
  if began == nil then return nil, unread end
  if began ~= false then return true end
  local started, why = Sessions.start(db, cwd, model, Clock.now_ns() // Clock.seconds(1), id)
  if started == nil then return nil, why end
  return true
end

--- Returns the conversation of session `id`.
function Session.load(id: string): (Sessions.Loaded) | (nil, Failure)
  local db, unopened = Session.db()
  if db == nil then return nil, unopened end
  return Sessions.load(db, id)
end

return Session
