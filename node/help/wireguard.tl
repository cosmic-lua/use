--- The commands of `cosmic wireguard` that the tab's own node does.
--- @tree

local Flags = require("cosmic.flags")

local command: Flags.Command = {
  about = "a WireGuard tunnel for the sites of this desktop",
  usage = "<up|down|status> ...",
  subcommands = {
    up = {
      about = "bring a tunnel up",
      usage = "[--relay url] [file]",
      spec = {
        ["--relay"] = { value = "url", about = "the relay's address, wss://...; it is needed with a new config" },
      },
    },
    down = {
      about = "end the tunnel",
      usage = "[--forget]",
      spec = { ["--forget"] = { about = "erase the config and the token too" } },
    },
    status = { about = "the tunnel and its peers", usage = "" },
  },
}

return command
