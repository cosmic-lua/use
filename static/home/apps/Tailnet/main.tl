--- Makes this page a machine of your tailnet, so that all programs here reach the machines there: run `Tailnet` in any tag. Its window has buttons
--- for all of this. The state is in files, for you, an agent or a script. `status`, `peers/NAME` and each line of `event` are JSON:
---
---     cat /net/tailnet/status                  the state, and why the page has not joined
---     ls /net/tailnet/peers                    the other machines
---     echo up > /net/tailnet/ctl               joins. `up name=NAME authkey=KEY` has a name, and a key that joins without your approval.
---     cat /net/tailnet/login                   the address where you approve this page, if that is necessary
---     echo 'exit NAME' > /net/tailnet/ctl      reaches the public internet through that machine. `exit` alone no longer does.
---     echo down > /net/tailnet/ctl             leaves the tailnet. The next `up` is the same machine again.
---     echo logout > /net/tailnet/ctl           leaves, and deletes the keys of this machine. The stored auth key stays.
---     cat /net/tailnet/event                   what changes from now on
---
--- To join each time without your approval, store an auth key of Tailscale: `Keys controlplane.tailscale.com`. `up` then uses it if this machine must sign
--- in. `up authkey=` uses none. Any program here can then join without you. For another server, `cat /mnt/factotum/README` tells how.
---
--- `Tailnet WORDS` writes WORDS to `ctl` and then prints the login address or the state, such as `Tailnet up name=desk`. `Tailnet status` only prints.
--- `up server=URL serverkey=KEY` joins at another control server, such as Headscale. KEY is its public key, `mkey:` and 64 digits. The node itself
--- runs outside of the machine of this page, and its keys are in the store of your keys. `Lock` encrypts them too.

local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")
local Table = require("lib.table")
local Win = require("lib.win")

local NET <const> = "/net/tailnet"
local own = Win.own

local type Object = {string: Json.Value}

--- Returns the object in the file `path`.
local function read(path: string): (Object) | (nil, Failure)
  local text, why = Fs.read(NET .. "/" .. path)
  if text == nil then return nil, why end
  return Json.decode_object(text)
end

--- Returns the text `name` of `object`, or "".
local function text_in(object: Object, name: string): string
  return Json.string_of(object[name]) or ""
end

--- Returns the first address of a machine.
local function address_of(object: Object): string
  return Json.string_of((Json.array_of(object["addresses"]) or {})[1]) or ""
end

--- Returns the names of the files in the directory `name`, and the object of each. A machine that leaves meanwhile is left out.
local function all_in(name: string): ({string}, {string: Object}) | (nil, Failure)
  local listed, why = Fs.list(NET .. "/" .. name)
  if listed == nil then return nil, why end
  local names: mut {string} = {}
  local out: mut {string: Object} = {}
  for _, one in ipairs(listed) do
    local object, _ = read(name .. "/" .. one)
    if object ~= nil then names[#names + 1], out[one] = one, object end
  end
  return names, out
end

--- Returns a name from the tailnet as code in Markdown, where it can be nothing else.
local function code(name: string): string
  return "`" .. name:gsub("[%c`]", "") .. "`"
end

--- Returns the table of the machines.
local function machines(names: {string}, all: {string: Object}): string
  local rows: mut {{string}} = {}
  for i, name in ipairs(names) do
    local one = all[name] or {}
    local system, exit = text_in(one, "system"), text_in(one, "exit")
    rows[i] = {
      code(name),
      code(address_of(one)),
      if system ~= "" then code(system) else "" end,
      if Json.boolean_of(one["online"]) == false then "offline" else "" end,
      if exit == "used" then "the exit node" elseif exit == "offered" then "[Use as exit node](<!exit " .. address_of(one) .. ">)" else "" end,
    }
  end
  return Table.text({ "name", "address", "system", "status", "" }, rows)
end

--- Returns the table of the Services, which have only a name and an address.
local function services(names: {string}, all: {string: Object}): string
  local rows: mut {{string}} = {}
  for i, name in ipairs(names) do
    rows[i] = { code(name), code(text_in(all[name] or {}, "address")) }
  end
  return Table.text({ "name", "address" }, rows)
end

--- Returns the text of the window. `said` is the last error of a button.
local function drawn(said: string): (string) | (nil, Failure)
  local status, why = read("status")
  if status == nil then return nil, why end
  local address, unread = Fs.read(NET .. "/login")
  if address == nil then return nil, unread end
  local login = String.trim(address)
  local state, name = text_in(status, "state"), text_in(status, "name")
  local out: mut {string} = { "# Tailnet\n\n" }
  local function add(more: string) out[#out + 1] = more .. "\n\n" end
  if said ~= "" then add("**" .. code(said) .. "**") end
  if state == "Stopped" then
    add("This page is not on a tailnet. As a machine of your tailnet, it reaches your other machines, for all programs and agents here.")
    add("```form\nname: " .. (if name ~= "" then name else "cosmic" end) .. "\n```")
    add("[Join](<!join>)" .. (if name ~= "" then " [Forget this machine](<!logout>)" else "" end))
    add("Tailscale then asks you to approve this machine" .. (if Own.FACTOTUM ~= "" then ", unless you [store an auth key](<!key>)" else "" end) .. ". `Tailnet --help` tells how to use a key or another control server.")
    return table.concat(out)
  end
  if login ~= "" then
    add("**[Approve this machine](<" .. login:gsub("[<>%s]", "") .. ">)** in your browser. This window then shows your machines.")
  end
  if state ~= "Running" then
    -- The button is above the text that changes, so it stays at its place under the mouse.
    add((if login == "" then "Joining… " else "" end) .. "[Leave](<!down>) [Forget this machine](<!logout>)")
  else
    add("This page is " .. code(name) .. ", " .. code(address_of(status)) .. ". [Leave](<!down>) [Forget this machine](<!logout>)")
  end
  for _, one in ipairs(Json.array_of(status["health"]) or {}) do
    add("- " .. code(Json.string_of(one) or ""))
  end
  if text_in(status, "exit") ~= "" then
    add("Programs reach the internet through " .. code(text_in(status, "exit")) .. ", except the sites for which you gave a key. [Stop that](<!exit>)")
  end
  local names, peers = all_in("peers")
  if names == nil then return nil, peers end
  if state ~= "Running" and #names == 0 then return table.concat(out) end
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
  local presses = Win.events()
  Win.resumes()
  Poll.run(function()
    assert(Win.write(own .. "/ctl", "view"))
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
        assert(Win.write(own .. "/body", text))
      end
    end
    Poll.spawn(function()
      while true do
        local events, _ = Fs.open_read(NET .. "/event")
        -- They have what changes from here on.
        draw()
        if events ~= nil then
          local file <close> = events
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
        if line == "key" then
          assert(Win.run("Keys controlplane.tailscale.com"))
          continue
        end
        pressed = pressed + 1
        local mine = pressed
        -- A join waits for the control server, and the person can press Leave meanwhile.
        Poll.spawn(function()
          local ok, why = Fs.write(NET .. "/ctl", line)
          -- A later press ends a join, which then fails.
          if mine == pressed then
            said = if ok == nil then why.message else "" end
            -- While the page tries to join, the state tells the trouble.
            local now, _ = read("status")
            if line:find("^up") ~= nil and now ~= nil and text_in(now, "state") == "Starting" then
              said = ""
            end
          end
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
