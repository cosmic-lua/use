--- Makes this page a machine of your tailnet, so that all programs here reach the machines there: run `Tailnet` in any tag. Its window has buttons
--- for all of this. The state is in files, for you, an agent or a script:
---
---     cat /net/tailnet/status                  the state, and why the page has not joined
---     ls /net/tailnet/peers                    the other machines
---     echo up > /net/tailnet/ctl               joins. `up name=NAME authkey=KEY` has a name, and a key that joins without your approval.
---     cat /net/tailnet/login                   the address where you approve this page, if that is necessary
---     echo 'exit NAME' > /net/tailnet/ctl      reaches the public internet through that machine. `exit` alone no longer does.
---     echo down > /net/tailnet/ctl             leaves the tailnet. The next `up` is the same machine again.
---     echo logout > /net/tailnet/ctl           leaves, and deletes the keys of this machine
---     cat /net/tailnet/log                     each change, as it happens
---
--- `Tailnet WORDS` writes WORDS to `ctl` and then prints the login address or the state, such as `Tailnet up name=desk`. `Tailnet status` only prints.
--- `up server=URL serverkey=KEY` joins at another control server, such as Headscale. KEY is its public key, `mkey:` and 64 digits. The node itself, with
--- its keys, runs outside of the machine of this page.

local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")
local Table = require("lib.table")

local NET <const> = "/net/tailnet"
local own = Link.own

--- The lines of a file: each name with its values.
local type Fields = {string: {string}}

local function fields_of(text: string): Fields
  local out: mut {string: mut {string}} = {}
  for name, value in text:gmatch("(%S+) ([^\n]*)") do
    local values = out[name] or {}
    values[#values + 1] = value
    out[name] = values
  end
  return out
end

--- Returns the first value of `name`, or "".
local function first(fields: Fields, name: string): string
  return (fields[name] or {})[1] or ""
end

--- Returns the fields of each file in the directory `name`, by the names of the files. A machine that leaves meanwhile is left out.
local function all_in(name: string): ({string}, {string: Fields}) | (nil, Failure)
  local names, why = Fs.list(NET .. "/" .. name)
  if names == nil then return nil, why end
  local out: mut {string: Fields} = {}
  for _, one in ipairs(names) do
    local text, _ = Fs.read(NET .. "/" .. name .. "/" .. one)
    out[one] = fields_of(text or "")
  end
  return names, out
end

--- Returns a name from the tailnet as code in Markdown, where it can be nothing else.
local function code(name: string): string
  return "`" .. name:gsub("[%c`]", "") .. "`"
end

--- Returns the table of the machines.
local function machines(names: {string}, all: {string: Fields}): string
  local rows: mut {{string}} = {}
  for i, name in ipairs(names) do
    local one = all[name] or {}
    local system, exit = first(one, "system"), first(one, "exit")
    rows[i] = {
      code(name),
      code(first(one, "address")),
      if system ~= "" then code(system) else "" end,
      if first(one, "online") == "no" then "offline" else "" end,
      if exit == "used" then "the exit node" elseif exit == "offered" then "[Use as exit node](<!exit " .. first(one, "address") .. ">)" else "" end,
    }
  end
  return Table.text({ "name", "address", "system", "status", "" }, rows)
end

--- Returns the table of the Services, which have only a name and an address.
local function services(names: {string}, all: {string: Fields}): string
  local rows: mut {{string}} = {}
  for i, name in ipairs(names) do
    rows[i] = { code(name), code(first(all[name] or {}, "address")) }
  end
  return Table.text({ "name", "address" }, rows)
end

--- Returns the text of the window. `said` is the last error of a button.
local function drawn(said: string): (string) | (nil, Failure)
  local text, why = Fs.read(NET .. "/status")
  if text == nil then return nil, why end
  local address, unread = Fs.read(NET .. "/login")
  if address == nil then return nil, unread end
  local status, login = fields_of(text), String.trim(address)
  local state, name = first(status, "state"), first(status, "name")
  local out: mut {string} = { "# Tailnet\n\n" }
  local function add(more: string) out[#out + 1] = more .. "\n\n" end
  if said ~= "" then add("**" .. code(said) .. "**") end
  if state == "Stopped" then
    add("This page is not on a tailnet. As a machine of your tailnet, it reaches your other machines, for all programs and agents here.")
    add("```form\nname: " .. (if name ~= "" then name else "cosmic" end) .. "\n```")
    add("[Join](<!join>)" .. (if name ~= "" then " [Forget this machine](<!logout>)" else "" end))
    add("Tailscale then asks you to approve this machine. `Tailnet --help` tells how to use a key or another control server.")
    return table.concat(out)
  end
  if login ~= "" then
    add("**[Approve this machine](<" .. login:gsub("[<>%s]", "") .. ">)** in your browser. This window then shows your machines.")
  end
  if state ~= "Running" then
    -- The button is above the text that changes, so it stays at its place under the mouse.
    add((if login == "" then "Joining… " else "" end) .. "[Leave](<!down>)")
  else
    add("This page is " .. code(name) .. ", " .. code(first(status, "address")) .. ". [Leave](<!down>) [Forget this machine](<!logout>)")
  end
  for _, one in ipairs(status["health"] or {}) do
    add("- " .. code(one))
  end
  if state ~= "Running" then return table.concat(out) end
  if first(status, "exit") ~= "" then
    add("Programs reach the internet through " .. code(first(status, "exit")) .. ", except the sites for which you gave a key. [Stop that](<!exit>)")
  end
  local names, peers = all_in("peers")
  if names == nil then return nil, peers end
  add("## machines")
  add(if #names > 0 then machines(names, peers) else "There are no others." end)
  local offered, its = all_in("services")
  if offered ~= nil and #offered > 0 then
    add("## services")
    add(services(offered, its))
  end
  add("Any program here can use these names. `cosmic fetch http://NAME` gets a page, and `cosmic tailscale ping NAME` shows the way to a machine.")
  return table.concat(out)
end

--- Follows the state and the buttons in this window.
local function window()
  local presses = assert(Link.follow(own))
  Poll.run(function()
    assert(Link.write(own .. "/ctl", "view"))
    local shown, said, pressed = "", "", 0
    -- One at a time, or an older state could come last.
    local turn = Poll.lock("the window is drawn already")
    local function draw()
      if turn:acquire() == nil then return end
      local _ <close> = Defer.new(function() turn:release() end)
      local text, why = drawn(said)
      if text == nil then text = "# Tailnet\n\n" .. code(why.message) .. "\n" end
      if text ~= shown then
        shown = text
        assert(Link.write(own .. "/body", text))
      end
    end
    Poll.spawn(function()
      while true do
        local log, _ = Fs.open_read(NET .. "/log")
        -- What changes from here on is in the log.
        draw()
        if log ~= nil then
          local file <close> = log
          while true do
            local more, _ = file:read(65536)
            if more == nil or more == false then break end
            draw()
          end
        end
        -- The node ends with the page, and the next page starts it again.
        if Clock.sleep(Clock.seconds(1)) == nil then return end
      end
    end)
    for event in presses do
      if event["kind"] == "press" then
        local line = Json.string_of(event["text"]) or ""
        if line == "join" then
          local values = Json.object_of(event["values"]) or {}
          local name = String.trim(Json.string_of(values["name"]) or ""):gsub("%s+", "-")
          line = "up" .. (if name ~= "" then " name=" .. name else "" end)
        end
        pressed = pressed + 1
        local mine = pressed
        -- A join waits for the control server, and the person can press Leave meanwhile.
        Poll.spawn(function()
          local ok, why = Fs.write(NET .. "/ctl", line)
          -- A later press ends a join, which then fails.
          if mine == pressed then said = if ok == nil then why.message else "" end end
          draw()
        end)
      end
    end
  end)
end

--- Prints `why` as an error, and ends the program.
local function fails(why: Failure): never
  local _, _ = Fs.stderr:write("Tailnet: " .. why.message .. "\n")
  Proc.exit(1)
end

local line = table.concat(arg, " ")
if line == "" then
  if own == "" then fails(Failure.new("there is no window here: run `Tailnet status`")) end
  window()
elseif line == "--help" or line == "help" then
  local source = assert(Fs.read(arg[0]!))
  for text in source:gmatch("[^\n]+") do
    local help = text:match("^%-%-%- ?(.*)$")
    if help == nil then break end
    print(help)
  end
else
  if line ~= "status" then
    local ok, why = Fs.write(NET .. "/ctl", line)
    if ok == nil then fails(why) end
  end
  local login, _ = Fs.read(NET .. "/login")
  if login ~= nil and login ~= "" then
    print("approve this machine at " .. String.trim(login))
  else
    local status, why = Fs.read(NET .. "/status")
    if status == nil then fails(why) end
    assert(Fs.stdout:write(status))
  end
end
