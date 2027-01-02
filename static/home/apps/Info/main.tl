--- Shows what a report of a fault needs: the versions, the system, the disk, the connections and the last errors. Run `Info` in any tag. In a shell,
--- a script or an agent it prints the same text. It has the names of the hosts with a key, and never a key. It sends nothing.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Host = require("lib.host")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local Shape = require("cosmic.shape")
local Sqlite = require("cosmic.sqlite")
local Table = require("lib.table")
local Win = require("lib.win")

local FACTS <const> = Shape.record_of("lib.host.Facts")

local out: mut {string} = {}
local function say(name: string, text: string?)
  if text ~= nil and text ~= "" then out[#out + 1] = "- **" .. name .. "**: " .. text end
end

--- Returns the words with commas between them, without those that are nil.
local function list(...: string?): string
  local all: mut {string} = {}
  for i = 1, select("#", ...) do
    local one = (select(i, ...))
    if one ~= nil and one ~= "" then all[#all + 1] = one end
  end
  return table.concat(all, ", ")
end

--- Returns a number of bytes for a person, such as `1.5 GB`.
local function size(bytes: number): string
  return if bytes >= 1e9 then ("%.1f GB"):format(bytes / 1e9) elseif bytes >= 1e6 then ("%.1f MB"):format(bytes / 1e6) else ("%.0f KB"):format(bytes / 1e3) end
end

--- Returns the version of the cosmic that runs here, such as `20261229-8f9bb5c49afc`.
local function cosmic(): string
  local ran, why = Child.run({ assert(Proc.executable()), "--version" }, { stdout = "capture", timeout_ns = Clock.seconds(20) })
  if ran == nil then return tostring(why) end
  -- The first two words are `cosmic` and the digest. A build without a name has only these.
  local digest, name = (ran.stdout or ""):match("^cosmic (%S+) ?(%S*)")
  return if name ~= nil and name ~= "" then name:gsub("^(%d+%-%x%x%x%x%x%x%x%x%x%x%x%x)%x*", "%1") elseif digest ~= nil then digest:sub(1, 12) else "unknown" end
end

--- Returns the names of the services whose files the programs have at /n.
local function services(): string
  local names: mut {string} = {}
  local all, _ = Fs.list("/n")
  for _, name in ipairs(all or {}) do
    names[#names + 1] = name
  end
  table.sort(names)
  return if #names > 0 then table.concat(names, ", ") else "none" end
end

--- Returns the times of the last start, and the last errors of the page, from the records of `Measure`. There can be none yet.
local function records(): (string, {{string}})
  local errors: mut {{string}} = {}
  local opened, _ = Sqlite.open(Env.get("COSMIC_MEASURE") or "", { reads_only = true })
  if opened == nil then return "", errors end
  local db <close> = opened
  local starts: mut {string} = {}
  for _, kind in ipairs({ "page", "machine" }) do
    local rows, _ = db:rows("SELECT ms FROM event WHERE kind = ?1 AND ms IS NOT NULL ORDER BY id DESC LIMIT 1", { kind })
    for _, row in ipairs(rows or {}) do
      starts[#starts + 1] = kind .. (" %.0f ms"):format(row:number(1))
    end
  end
  local rows, _ = db:rows("SELECT strftime('%Y-%m-%dT%H:%M:%SZ', at / 1000, 'unixepoch'), name, more FROM event WHERE kind = 'error' ORDER BY id DESC LIMIT 5")
  for _, row in ipairs(rows or {}) do
    local more, _ = Json.decode_object(row:text(3))
    local message = Json.string_of((more or {})["message"]) or ""
    errors[#errors + 1] = { row:text(1), "`" .. (row:text(2) .. " " .. message):gsub("%s+", " "):gsub("`", "'") .. "`" }
  end
  return table.concat(starts, ", "), errors
end

local text, silent = Win.read(Win.SCREEN .. "/info")
local facts: Host.Facts = { app = "" }
if text == nil then
  say("App", "it did not answer: " .. tostring(silent))
else
  local read, why = FACTS:decode_into(text)
  if read ~= nil then facts = read else say("App", tostring(why)) end
end

say("App", list(facts.app, facts.address, if facts.installed == true then "installed" else nil end))
local commit = facts.commit
if facts.app ~= "" then
  say("Version", (if facts.version ~= nil then facts.version! .. ", " else "" end) .. (if commit ~= nil then "[" .. commit:sub(1, 12) .. "](https://github.com/cosmic-lua/use/commit/" .. commit .. ")" else "not a published one" end) ..
      (if commit ~= nil and facts.newest ~= nil and facts.newest ~= commit then ". A newer one is there: " .. facts.newest!:sub(1, 12) .. ". Load the page again to get it" else "" end))
end
if facts.name ~= nil and facts.name ~= "" then say("Environment", "`" .. facts.name! .. "`") end
say("cosmic", cosmic())
say("System", list(facts.system, facts.device, if facts.cores ~= nil then tostring(facts.cores) .. " cores" else nil end, if facts.memory ~= nil then size(facts.memory!) .. " of memory" else nil end))
say("Browser", list(facts.browser, if facts.agent ~= nil then "`" .. facts.agent! .. "`" else nil end))
if facts.width ~= nil and facts.height ~= nil then
  say("Window", ("%.0f × %.0f"):format(facts.width!, facts.height!) .. (if facts.scale ~= nil then (" at %gx"):format(facts.scale!) else "" end))
end
say("Disk", list(if facts.used ~= nil then size(facts.used!) .. " used" else nil end, if facts.free ~= nil then size(facts.free!) .. " free" else nil end,
  if facts.locked ~= nil then (if facts.locked == true then "locked with a key" else "not locked" end) else nil end))
local hosts, unlisted = Own.hosts()
say("Keys", if hosts == nil then "the list cannot be read: " .. unlisted.message elseif #hosts > 0 then table.concat(hosts, ", ") else "none" end)
-- The node that a page has beside its machine starts when its files are read, so that page tells this itself.
local node, _ = if facts.tailnet == nil then Fs.read("/net/tailnet/status") else nil end
local status, _ = if node ~= nil then Json.decode_object(node) else nil end
local on = if status ~= nil then status["state"] ~= "Stopped" else facts.tailnet end
if on ~= nil then say("Tailnet", if on then "on" else "off" end) end
say("Services", services())
local own = #Own.own()
say("Your own versions of apps", if own > 0 then tostring(own) else "none" end)
local starts, errors = records()
say("Last start", starts)

local report = "# Info\n\n" .. table.concat(out, "\n") .. "\n" ..
  (if #errors > 0 then "\n## Last errors of the page\n\n" .. Table.text({ "when", "error" }, errors) else "" end) ..
  "\nNothing of this was sent. You can copy it into a report. [Measure](<!Measure>) shows what is slow, and [Help](<!Help>) opens the guide.\n"

-- In a window of its own, the text is rendered. A shell, a script or an agent only prints it.
local its = Win.find(Win.own)
if its ~= nil and its.ran == "Info" then
  assert(Win.write(Win.own .. "/ctl", "view"))
end
print((report:gsub("\n$", "")))
