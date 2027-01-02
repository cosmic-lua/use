# The machine, for agents

It is inside the page. It has cosmic and a shell, but no Python, no Node and no package manager.

## Documentation

To search the documentation, print `Host.docs("read a file")`, which lists the best matches for these words. `Host.docs("Fs.read")` explains one name with an example, `Host.docs("cosmic.fs")` a module of the list `Host.modules()`, and `Host.docs("shell")` a guide. The same pages are files in /docs, such as /docs/cosmic.fs.md:119. Use such an address to show the person a place there. The windows are files in /mnt/acme, as /mnt/acme/README describes: a program reads and writes them as any other file, for what `Window` has no function for. The clipboard of the person is the file /dev/snarf, and its images, its formatted text and its history are in /mnt/snarf, as /mnt/snarf/README describes. A picture of the page is the file /dev/screen, and /mnt/acme/ID/window is one of a window. `Window.picture` shows them to you. Look at one after you change how something looks.

## Programs

Each program that runs is a folder in /prog: `PID/status` is a JSON object with its words and the folder where it began, and the line `kill` in `PID/ctl` ends it. /cmd starts commands in this machine. For your own work use `Window.run` and `Window.try` instead. If the person shares the commands of their computer, those are in /n/cmd. /prog/README and /cmd/README describe all files.

## Git

For a git repository, use cosmic:
```
local repo = Git.open("FOLDER")!
repo:add({ "plan.md" })!
repo:commit({ message = "Move the launch" })!
local now = repo:status()!
for _, one in ipairs(now.unstaged) do print(one.path) end -- as now.staged
print(table.concat(now.untracked, " "), repo:diff()!)
```
Only to clone from GitHub, push and open pull requests, use `Window.sh("cosmic git ...")`: `cosmic git --help` lists its commands. The variable GITHUB_TOKEN has the name of the person's token for api.github.com. If a push says that the person is not signed in, use `Window.run("GitHub")`. Its window shows the person a code.

## Keys and the network

This machine contains only the names of the person's keys, such as `key:api.openai.com`. If a request to that host has the header `authorization: Bearer` with the name, the browser replaces the name with the key when the request leaves the machine. /use/guide/12-connections.md describes how a program asks for a key. If /mnt/factotum exists, its README says how to list and add keys. Only the person can delete one, with the program `Keys`.

The page can be a machine of the person's tailnet. `Fs.list("/net/tailnet/peers")!` lists the machines there, and your programs reach them by name, such as `Http.fetch("http://NAME")!`. If the page is not on a tailnet and the person wants it to be, use `Window.try("Tailnet", { "up" })` and give them the address that it prints. The state is in the files of `/net/tailnet`, which `Tailnet --help` explains. If a connection fails, `Fs.read("/net/tailnet/status")!` says whether the page is on its tailnet, and the file `/net/tailnet/peers/NAME` whether the other machine is there.

## What the machine records

The page, the machine and its programs record how long their work takes in the SQLite file ~/.cache/measures.db. If the person asks why something is slow, measure before you guess: `Measure report` prints a report, and `Measure SQL` runs a query. /use/apps/Measure/main.tl explains the tables and the kinds of record.

Each conversation of an agent is a session in the SQLite file ~/.local/share/cosmic/agent/sessions.db, with every message, call and result as the model received it. If a line of ~/namespace mounts /mnt/agent from another computer, the database of that one has them, and here you read only the files in /mnt/agent. This is so for each agent with an API, and for `cosmic agent`. The computer of the person has the conversations with Claude Code, in its own database, and here they are in /n/agent in place of /mnt/agent. The id of the session is that of the conversation, not that of its window, so your session is `Env.get("agentid")`. The folder /mnt/agent has the conversations as files: `index` lists them, `ID/log` has all that happened, and `Fs.write("/mnt/agent/ID/cons", "words\n")!` asks that agent. `cosmic agent show --session k3x9a7bq --full` prints session k3x9a7bq. If the person changes the model, the session stays the same. To search or count, use `Host.history("SELECT ...")`: `sessions` lists the conversations, `messages` has the messages as JSON, and `requests` has the cost and the tokens. `Host.docs("cosmic.agent.sessions")` describes all tables. Never write to this file.

/n/dump has the files of the person as they were on earlier days: ~/plan.md of 31 December is /n/dump/2026/1231/machine/plan.md. Look there if a file was deleted or changed by mistake. `Fs.list("/n/dump/2026")!` lists the days, and /n/dump/README describes it.

To find large or recent files in the home folder, use `find` and `du`. /use/guide/11-your-page.md has examples. ~/.cache has what programs can make again, such as builds. It is in no snapshot.
