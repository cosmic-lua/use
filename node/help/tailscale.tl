--- The commands of `cosmic tailscale` that the tab's own node does.
--- @tree

local Flags = require("cosmic.flags")

local command: Flags.Command = {
  about = "this desktop as a machine of a tailnet",
  usage = "<up|down|logout|serve> ...",
  subcommands = {
    up = {
      about = "join a tailnet",
      usage = "[options]",
      spec = {
        ["--hostname"] = { value = "name", about = "the machine's name on the tailnet (default the last one given, or cosmic)" },
        ["--login-server"] = { value = "url", about = "the control server (default Tailscale's)" },
        ["--control-key"] = { value = "key", about = "the control server's own key, where the page cannot read it" },
        ["--auth-key"] = { value = "key", about = "join with this key, and no sign-in" },
        ["--exit-node"] = { value = "name", about = "a node of the tailnet to reach sites through (empty for none)" },
      },
    },
    down = { about = "leave the tailnet, and keep the machine's key", usage = "" },
    logout = { about = "leave the tailnet, and erase the machine's key", usage = "" },
    serve = { about = "print or set whether the tailnet may read the files of this desktop", usage = "[on|off]" },
  },
}

return command
