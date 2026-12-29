# The bridge

A bridge lets the Claude Code or the Antigravity of a computer be the agent in a window of the page. It is a small server on that computer. It
gives the page, starts a process of one of them for each turn of an agent, and passes the lines of that process on. The agent has the tools of the page and no others.

`main.tl` is the reference, in cosmic:

```sh
bin/cosmic cmd/bridge [PORT] [SITE]
```

It prints the address where you sign in. The first time, you create a passkey there. It also prints a code, which a new app asks for, and an address for a new passkey, such as that of another browser. Then type `Claude` or `Antigravity` in the tag of a window. PORT is 8100 and
SITE is https://use.cosmic.as if you do not give them. To use the page of `cmd/dev`, give its address as SITE, and load the
page by hand after a change. The programs
`claude` and `agy` must be in the PATH.

The guide `bridge` of cosmic has the same server in Python, for a computer without cosmic. It has only Claude Code. [`static/home/tests/bridge_test.tl`] and [`tests/bridge_test.tl`] test `main.tl`. For another
one, run `BRIDGE="python3 FILE" COSMIC_BROWSER=google-chrome COSMIC_TEST_SANDBOX=0 bin/cosmic test tests/bridge_test.tl:test_the_sign_in_of_a_bridge`.

## The protocol

The page and the bridge have the same origin, `http://localhost:PORT`. The browser gives a passkey only to `localhost`, not to `127.0.0.1`.

- `GET` of any path but `/agents` returns the file of SITE.
- `POST /sign-in` with `{"key", "code"}` returns 204 and the cookie of a session, or 403. `key` comes from the passkey ([`static/sign-in.js`]) or from an app.
  The bridge stores the hash of each key that comes with the code that it printed. After that, the key needs no code.
- All other requests need the cookie and the header `Sec-Fetch-Site: same-origin`, which the browser sends for the page. Without them, the answer is
  401, and its text says where to sign in.
- `POST /agents` with `{"model", "effort", "resume", "system"}` starts Claude Code and returns `{"id": "1", "program": "claude"}`. It ignores other fields, so
  the page cannot give Claude Code a tool of the computer. An empty field counts as absent.
- `POST /agents` with `{"program": "antigravity", "system"}` starts Antigravity and returns `{"id", "program"}`.
- `POST /agents/ID` writes its body to the process, as one line. It returns 204, or 404 if the process has ended. The bridge accepts only the
  lines `user` and `control_response`, and the `control_request` with the subtype `interrupt`. For all others it returns 400, because some of them
  start a program on the computer. For Antigravity, it accepts the answers and the requests that `METHODS` in `main.tl` lists. It chooses the
  folder and the tools of a conversation itself, and passes on only text.
- `GET /agents?ID=SEEN&...` returns `{ID: {"lines": [...], "ended": false, "why": ""}, ...}` with the lines after the first SEEN ones. If the agent has
  ended, `why` can have the last words of its standard error. It sends the headers at once, and then
  waits up to 20 seconds for a line or an end. The bridge then deletes the SEEN lines. An agent that it does not know has ended. Without a query it
  returns at once which programs this computer has: `{"programs": {"claude": true, "antigravity": false}}`. A bridge that returns `{}` has Claude Code.
- `DELETE /agents/ID` ends the process and returns 204.

Antigravity asks for the tools by MCP over HTTP, so the bridge passes these requests on:

- `POST /tools/SECRET` comes from Antigravity, without a cookie. The bridge adds the line `{"mcp": NUMBER, "message": BODY}` to those of the
  agent and waits.
- `POST /agents/ID/NUMBER` comes from the page. Its body is the answer. If it is empty, Antigravity receives the status 202.

## An app in place of the page

An app that must not start programs, such as the Mac app from TestFlight, uses the bridge of the person as a page does:

- It gives the machine only the variable `BRIDGE`, which is `http://localhost:8100`.
- It has a key of its own, which the Secure Enclave of the Mac gives only after Touch ID or the password of the Mac. The first time, the app asks the
  person for the code that the bridge printed. The machine signs in with this key and sends the cookie and `Sec-Fetch-Site: same-origin`.
- If a program ends without a word, its agent stays. The bridge ends it when another agent starts more than an hour later.

The Mac app outside of TestFlight starts its own bridge beside `cosmic machine`, so nobody signs in:

- It starts `cosmic cmd/bridge/main.tl PORT` with a new secret in the variable `BRIDGE_SESSION`, and keeps the standard input open. The bridge
  ends with its agents when that input ends. A line on the standard output says that it is ready.
- It gives the machine the variables `BRIDGE`, which is `http://localhost:PORT`, and `BRIDGE_SESSION`. [`static/home/lib/bridge.tl`] then sends
  `Authorization: Bearer SECRET`, which the bridge accepts in place of the cookie.
- An agent ends when no program has asked for its lines for a minute.

The tools of the agent reach what the programs of that machine reach. `cosmic machine` as a process of the computer gives them its files.

## The lines

Claude Code runs with `--input-format=stream-json --output-format=stream-json`. The bridge sends the first
line, `initialize`. It passes the lines of Claude Code on without reading them, and [`static/home/lib/claude_code.tl`] reads them. The server `machine` in `--mcp-config` has the type `sdk`, so its MCP messages are lines too: a
`control_request` with the subtype `mcp_message`, and a `control_response`. Anthropic uses these lines in its Agent SDK but does not
document them. They were tested with Claude Code 2.1.358. A new version can change them.

Antigravity runs as `agy acp --agent NAME`, and [`static/home/lib/antigravity.tl`] reads its lines, which are those of the
[Agent Client Protocol](https://agentclientprotocol.com). The bridge writes the file of the agent NAME, which has the system prompt and
`excludeDefaultComponents: true`, so that Antigravity has no tools for files, commands and the web. If Antigravity finds no such file, it uses its
default agent and says nothing. The page allows only calls of its own tools. This was tested with Antigravity 1.6.4.

[`static/home/lib/antigravity.tl`]: ../../static/home/lib/antigravity.tl
[`static/home/lib/bridge.tl`]: ../../static/home/lib/bridge.tl
[`static/home/lib/claude_code.tl`]: ../../static/home/lib/claude_code.tl
[`static/home/tests/bridge_test.tl`]: ../../static/home/tests/bridge_test.tl
[`static/sign-in.js`]: ../../static/sign-in.js
[`tests/bridge_test.tl`]: ../../tests/bridge_test.tl
