--- Makes this page a machine of your tailnet, so that all programs here reach the machines there: run `Tailnet` in any tag. Its window has buttons
--- for all of this. An agent or a script can use the words:
---
---     Tailnet join [--name NAME] [--auth-key KEY] [--login-server URL --control-key KEY]
---     Tailnet exit NAME      reaches the public internet through that machine. Without NAME, no longer.
---     Tailnet leave          leaves the tailnet. The next `join` is the same machine again.
---     Tailnet forget         leaves, and deletes the keys of this machine
---     Tailnet status         prints the state
---
--- `join` prints an address where you approve this page, unless you give a key. `--login-server` names a control server such as Headscale, and
--- `--control-key` is its public key, `mkey:` and 64 digits. The node itself, with its keys, runs outside of the machine of this page.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Flags = require("cosmic.flags")
local Fs = require("cosmic.fs")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")
local Table = require("lib.table")

local own = Link.own

--- A machine or a Service of the tailnet.
local record Machine
  name: string
  address: string
  os?: string
  online?: boolean
  --- Whether it offers to be the exit node.
  exit?: boolean
  user?: string
end

--- The state of the node.
local record State
  --- Whether the page is on a tailnet, and whether the node has joined it since the page started.
  on: boolean
  joined: boolean
  --- Where the person approves this page, or "".
  login: string
  --- Why the last try to join failed, or "".
  trouble: string
  name: string
  address: string
  control: string
  --- The exit node, or "".
  exit: string
  health: {string}
  machines: {Machine}
  services: {Machine}
end

local STATE <const> = Shape.record_of("State")

--- Sends `body` to the node, and returns its state as text.
local function call(what: string, body: string): (string) | (nil, Failure)
  local reply, why = Http.request("POST", "http://tailnet/page/" .. what, { via = Net.unix("/var/run/tailscale/tailscaled.sock"), body = body, timeout_ns = Clock.seconds(60) })
  if reply == nil then return nil, why end
  if reply.status ~= 200 then return nil, Failure.new(reply.body) end
  return reply.body
end

local function does(what: string, ask: {string: Json.Value}): (State) | (nil, Failure)
  local text, why = call(what, assert(Json.encode(ask)))
  if text == nil then return nil, why end
  return Shape.decode_into(text, STATE.spec)
end

--- Returns a name from the tailnet as code in Markdown, where it can be nothing else.
local function code(name: string): string
  return "`" .. name:gsub("[%c`]", "") .. "`"
end

--- Returns the table of `machines`. `exit` is the name of the exit node, or "".
local function machines(list: {Machine}, exit: string): string
  local rows: mut {{string}} = {}
  for i, one in ipairs(list) do
    rows[i] = {
      code(one.name),
      code(one.address),
      if one.os ~= nil and one.os ~= "" then code(one.os!) else "" end,
      if one.online == false then "offline" else "" end,
      if one.exit ~= true then "" elseif one.name == exit then "the exit node" else "[Use as exit node](<!exit " .. one.address .. ">)" end,
    }
  end
  return Table.text({ "name", "address", "system", "status", "" }, rows)
end

--- Returns the table of the Services, which have only a name and an address.
local function services(list: {Machine}): string
  local rows: mut {{string}} = {}
  for i, one in ipairs(list) do
    rows[i] = { code(one.name), code(one.address) }
  end
  return Table.text({ "name", "address" }, rows)
end

--- Returns the text of the window for `state`. `said` is the last error of a button.
local function drawn(state: State, said: string): string
  local out: mut {string} = { "# Tailnet\n\n" }
  local function add(text: string) out[#out + 1] = text .. "\n\n" end
  if said ~= "" then add("**" .. code(said) .. "**") end
  if not state.on then
    add("This page is not on a tailnet. As a machine of your tailnet, it reaches your other machines, for all programs and agents here.")
    add("```form\nname: " .. (if state.name ~= "" then state.name else "cosmic" end) .. "\n```")
    add("[Join](<!join>)" .. (if state.name ~= "" then " [Forget this machine](<!forget>)" else "" end))
    add("Tailscale then asks you to approve this machine. `Tailnet join --help` tells how to use a key or another control server.")
    return table.concat(out)
  end
  if state.login ~= "" then
    add("**[Approve this machine](<" .. state.login:gsub("[<>%s]", "") .. ">)** in your browser. This window then shows your machines.")
  end
  if not state.joined then
    -- The button is above the text that changes, so it stays at its place under the mouse.
    add((if state.login == "" then "Joining… " else "" end) .. "[Leave](<!leave>)")
    if state.trouble ~= "" then add("The last try failed: " .. code(state.trouble)) end
    return table.concat(out)
  end
  add("This page is " .. code(state.name) .. ", " .. code(state.address) .. ". [Leave](<!leave>) [Forget this machine](<!forget>)")
  for _, one in ipairs(state.health) do
    add("- " .. code(one))
  end
  if state.exit ~= "" then
    add("Programs reach the internet through " .. code(state.exit) .. ", except the sites for which you gave a key. [Stop that](<!exit>)")
  end
  add("## machines")
  add(if #state.machines > 0 then machines(state.machines, state.exit) else "There are no others." end)
  if #state.services > 0 then
    add("## services")
    add(services(state.services))
  end
  add("Any program here can use these names. `cosmic fetch http://NAME` gets a page, and `cosmic tailscale ping NAME` shows the way to a machine.")
  return table.concat(out)
end

--- Prints the state for a script or an agent.
local function print_state(state: State)
  if not state.on then
    print("not on a tailnet")
  elseif state.login ~= "" then
    print("approve this machine at " .. state.login)
  elseif not state.joined then
    print("joining" .. (if state.trouble ~= "" then ". The last try failed: " .. state.trouble else "" end))
  else
    print(state.name .. "\t" .. state.address)
    if state.exit ~= "" then print("exit node\t" .. state.exit) end
    for _, list in ipairs({ state.machines, state.services }) do
      for _, one in ipairs(list) do
        print(one.name .. "\t" .. one.address .. "\t" .. (if one.online == false then "offline" else "" end))
      end
    end
  end
end

--- Prints `why` as an error, and ends the program.
local function fails(why: Failure): never
  local _, _ = Fs.stderr:write("Tailnet: " .. why.message .. "\n")
  Proc.exit(1)
end

--- Follows the state and the buttons in this window.
local function window()
  local presses = assert(Link.follow(own))
  Poll.run(function()
    assert(Link.write(own .. "/ctl", "view"))
    local text, said = "", ""
    local function draw()
      if text ~= "" then
        assert(Link.write(own .. "/body", drawn(assert(Shape.decode_into(text, STATE.spec)), said)))
      end
    end
    Poll.spawn(function()
      while true do
        -- The node answers when the state differs from `text`. It ends with the page, and the next page starts it again.
        local now, why = call("look", text)
        if now == nil then
          if text == "" then
            assert(Link.write(own .. "/body", "# Tailnet\n\n" .. code(why.message) .. "\n"))
          end
          if Clock.sleep(Clock.seconds(1)) == nil then return end
        elseif now ~= text then
          text = now
          draw()
        end
      end
    end)
    for event in presses do
      if event["kind"] == "press" then
        local what, name = (Json.string_of(event["text"]) or ""):match("^(%l+) ?(.*)$")
        local values = Json.object_of(event["values"]) or {}
        if what == "join" then name = Json.string_of(values["name"]) or "" end
        if what == nil or name == nil then continue end
        local ok, why = does(what, if name ~= "" or what == "exit" then { name = String.trim(name) } else {} end)
        said = if ok == nil then why.message else "" end
        draw()
      end
    end
  end)
end

--- Returns a command that asks the node for `what` and prints the state.
local function command(what: string, about: string, usage: string): Flags.Command
  return { about = about, usage = usage, run = function(line: Flags.Parsed): integer
    local state, why = does(what, { name = line.words[1] or "" })
    if state == nil then fails(why) end
    print_state(state)
    return 0
  end }
end

local COMMANDS <const>: {string: Flags.Command} = {
  join = {
    about = "join a tailnet, as another machine of it",
    spec = {
      ["--name"] = { value = "name", about = "the name of this machine (default the last one, or cosmic)" },
      ["--auth-key"] = { value = "key", about = "join with this key, and without your approval" },
      ["--login-server"] = { value = "url", about = "the control server (default the last one, or that of Tailscale)" },
      ["--control-key"] = { value = "key", about = "the public key of that server, mkey: and 64 digits" },
    },
    run = function(line: Flags.Parsed): integer
      local ask: mut {string: Json.Value} = {}
      for option, name in pairs({ ["--name"] = "name", ["--auth-key"] = "auth_key", ["--login-server"] = "control", ["--control-key"] = "control_key" }) do
        local value = line.values[option]
        if value ~= nil then ask[name] = value end
      end
      local state, why = does("join", ask)
      if state == nil then fails(why) end
      while state.on and not state.joined and state.login == "" and state.trouble == "" do
        assert(Clock.sleep(Clock.ms(200)))
        state = assert(does("look", {}))
      end
      print_state(state)
      return if state.trouble ~= "" or not state.on then 1 else 0 end
    end,
  },
  exit = command("exit", "reach the internet through a machine of the tailnet, or without a name no longer", "[name]"),
  leave = command("leave", "leave the tailnet, and keep the keys of this machine", ""),
  forget = command("forget", "leave the tailnet, and delete the keys of this machine", ""),
  status = command("look", "print the state", ""),
}

if #arg == 0 then
  if own == "" then fails(Failure.new("there is no window here: run `Tailnet status`")) end
  window()
else
  local ran, why = Flags.dispatch(arg, 1, COMMANDS, "Tailnet")
  if ran == nil then fails(why) end
  if ran.help ~= "" then print(ran.help) end
  Proc.exit(ran.code)
end
