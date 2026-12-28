--- The commands of `cosmic desktop`, whose page is in [`node.help.pages`].
--- @tree

local Flags = require("cosmic.flags")

local command: Flags.Command = {
  about = "this desktop, its lock, networks and store",
  usage = "<command> ...",
  examples = {
    { line = "status", about = "its version, lock, networks and store" },
  },
  subcommands = {
    status = { about = "the version, lock, networks, store and running programs of this desktop", usage = "" },
    update = { about = "load the newest version", usage = "" },
    lock = { about = "lock this desktop with a passkey", usage = "" },
    unlock = { about = "remove the lock", usage = "" },
    list = { about = "the desktops of this browser", usage = "" },
    erase = { about = "erase this desktop, its files and keys", usage = "" },
    download = { about = "save this cosmic with the desktop in it, as one file", usage = "" },
    hosts = { about = "the hosts that programs may reach", usage = "[forget | auto [on|off]]",
      subcommands = {
        list = { typed = "", about = "the hosts that programs may reach", usage = "" },
        forget = { about = "ask again for each host", usage = "" },
        auto = { about = "print or set whether a small model answers for an agent, until it is set off", usage = "[on|off]" },
      } },
    store = { about = "keep this desktop for other devices", usage = "[ask|invite|invites|key|off|on|open|save] ...",
      subcommands = {
        status = { typed = "", about = "how the store stands", usage = "" },
        ask = { about = "ask for an invite", usage = "" },
        on = { about = "store this desktop, with an invite code", usage = "" },
        save = { about = "save now", usage = "" },
        open = { about = "how to open the stored desktop on another device", usage = "[--here]",
          spec = { ["--here"] = { about = "open it in the place of this one" } } },
        off = { about = "delete the stored desktop", usage = "" },
        key = { about = "use the key that another device had", usage = "<anthropic|openai|gemini|openrouter>" },
        invite = { about = "a link that lets one person store a desktop", usage = "[--drop] <name>",
          spec = { ["--drop"] = { about = "end the invite, and delete what it stored" } } },
        invites = { about = "each invite, and what it stored", usage = "" },
      } },
    feedback = { about = "tell the owner of the store what you think", usage = "[words... | [--done | --invite name] number]",
      spec = {
        ["--done"] = { about = "delete the one with this number" },
        ["--invite"] = { value = "name", about = "invite whoever asked, under this name" },
      } },
  },
}

return command
