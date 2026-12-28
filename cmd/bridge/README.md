# The bridge

A bridge lets the Claude Code of a computer be the agent in a window of the page. It is a small server on that computer. It gives the page, starts
a process of Claude Code for each turn of an agent, and passes the lines of that process on. The agent has the tools of the page and no others.

`main.tl` is the reference, in cosmic:

```sh
bin/cosmic cmd/bridge/main.tl [PORT] [SITE]
```

It prints the address where you sign in. The first time, you create a passkey there. Then type `Claude` in the tag of a window. PORT is 8100 and
SITE is https://use.cosmic.as if you do not give them. For a page that you laid out yourself, give its address as SITE. The program `claude`
must be in the PATH.

The guide `bridge` of cosmic has the same server in Python, for a computer without cosmic. `node tests/run.mjs bridge` tests `main.tl`, and
`BRIDGE="python3 FILE" node tests/run.mjs bridge` tests another one.

## The protocol

The page and the bridge have the same origin, `http://localhost:PORT`. The browser gives a passkey only to `localhost`, not to `127.0.0.1`.

- `GET` of any path but `/agents` returns the file of SITE.
- `POST /sign-in` with `{"key", "code"}` returns 204 and the cookie of a session, or 403. `key` comes from the passkey ([`static/sign-in.js`]). The
  bridge stores its hash. If it has none, it accepts the first key that comes with the code that it printed.
- All other requests need the cookie and the header `Sec-Fetch-Site: same-origin`, which the browser sends for the page. Without them, the answer is
  401, and its text says where to sign in.
- `POST /agents` with `{"model", "effort", "resume", "system"}` starts Claude Code and returns `{"id": "1"}`. It ignores other fields, so
  the page cannot give Claude Code a tool of the computer. An empty field counts as absent.
- `POST /agents/ID` writes its body to the process, as one line. It returns 204, or 404 if the process has ended. The bridge accepts only the
  lines `user` and `control_response`, and the `control_request` with the subtype `interrupt`. For all others it returns 400, because some of them
  start a program on the computer.
- `GET /agents?ID=SEEN&...` returns `{ID: {"lines": [...], "ended": false}, ...}` with the lines after the first SEEN ones. It waits up to 20
  seconds for a line or an end. The bridge then deletes the SEEN lines. An agent that it does not know has ended. Without a query it returns `{}`
  at once.
- `DELETE /agents/ID` ends the process and returns 204.

## The lines

Claude Code runs with `--input-format=stream-json --output-format=stream-json`. The bridge sends the first
line, `initialize`. It passes the lines of Claude Code on without reading them, and [`static/home/lib/claude_code.tl`] reads them. The server `machine` in `--mcp-config` has the type `sdk`, so its MCP messages are lines too: a
`control_request` with the subtype `mcp_message`, and a `control_response`. Anthropic uses these lines in its Agent SDK but does not
document them. They were tested with Claude Code 2.1.358. A new version can change them.

[`static/home/lib/claude_code.tl`]: ../../static/home/lib/claude_code.tl
[`static/sign-in.js`]: ../../static/sign-in.js
