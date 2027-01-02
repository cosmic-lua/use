local Browser = require("cosmic.browser")
local Clock = require("cosmic.clock")
local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")
local Url = require("cosmic.url")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The client of static/home/services.json.
local CLIENT <const> = "Iv23liCPmlDYIj5DvZkK"
local HEADERS <const>: {string: string} = {
  ["access-control-allow-origin"] = "*", ["access-control-allow-headers"] = "*, authorization", ["access-control-allow-methods"] = "*", ["content-type"] = "application/json",
}

local function reply(status: integer, says: {string: Json.Value}): Browser.Reply
  return { status = status, headers = HEADERS, body = assert(Json.encode(says)) }
end

--- The value of the header `name`, or "".
local function header(request: Browser.Request, name: string): string
  for its, value in pairs(request.headers) do
    if its:lower() == name then return value end
  end
  return ""
end

--- The fields of a form.
local function form(text: string): {string: string}
  local out: mut {string: string} = {}
  for _, pair in ipairs(assert(Url.decode_query(text)).pairs) do
    out[pair.name] = pair.value
  end
  return out
end

local function same(came: string, wanted: string)
  if came ~= wanted then error("it is: " .. came .. "\nwanted: " .. wanted, 2) end
end

--- The sign-in to GitHub: the person sees a code, the token stays outside the machine, goes only to GitHub, and is renewed.
local function test_the_sign_in_to_github()
  Page.run({}, function(it: Page)
    local polls, made, lasts = 0, 0, 200
    local codes = 0
    local entered, refuses, limited = false, false, false
    local got: mut {string} = {}
    --- The next token, which ends after `seconds`. One that ends in 200 s is renewed at its first use.
    local function token(seconds: integer): Browser.Reply
      made = made + 1
      return reply(200, { access_token = "ghu_" .. tostring(made), refresh_token = "ghr_" .. tostring(made), expires_in = seconds })
    end
    -- The Worker cmd/sign_in, and GitHub behind it.
    assert(it.page:answer("https://cosmic-sign-in.*", function(request: Browser.Request): Browser.Reply?
      if request.method == "OPTIONS" then return { status = 204, headers = HEADERS } end
      local body = form(request.body)
      assert(body["client_id"] == CLIENT, request.body)
      if request.url:find("/github%.com/login/device/code$") ~= nil then
        codes = codes + 1
        return reply(200, { device_code = "dc-secret", user_code = "WDJB-MJHT", verification_uri = "https://github.com/login/device", interval = 1, expires_in = 900 })
      end
      if body["grant_type"] == "refresh_token" then
        if refuses or body["refresh_token"] ~= "ghr_" .. tostring(made) then
          return reply(200, { error = "bad_refresh_token" })
        end
        return token(28800)
      end
      assert(body["device_code"] == "dc-secret", request.body)
      polls = polls + 1
      return if entered then token(lasts) else reply(200, { error = "authorization_pending" }) end
    end))
    assert(it.page:answer("https://api.github.com/*", function(request: Browser.Request): Browser.Reply?
      if request.method == "OPTIONS" then return { status = 204, headers = HEADERS } end
      local signed = header(request, "authorization")
      local line = (if header(request, "x-github-api-version") ~= "" then "VERSION " else "" end) .. request.method .. " " .. (request.url:match("^https://[^/]+([^?]*)") or "") .. " " .. signed
      got[#got + 1] = line
      if signed ~= "" and signed ~= "Bearer ghu_" .. tostring(made) then
        return reply(401, { message = "Bad credentials" })
      end
      if request.url:find("/user$") == nil then return reply(200, {}) end
      if signed ~= "" then return reply(200, { login = "octocat" }) end
      -- GitHub counts the requests with no token by address, so others at the same address can use them up.
      limited = not limited
      return if limited then reply(403, { message = "API rate limit exceeded for 192.0.2.1. (But here's the good news: Authenticated requests get a higher rate limit.)" })
        else reply(401, { message = "Requires authentication" }) end
    end))
    it:go()
    --- Asks GitHub's API from a program, as `cosmic git` does.
    local function ask(method: string, path: string): string
      return it:sh("cosmic -e 'print(require(\"cosmic.github\").api(\"" .. method .. "\", \"" .. path .. "\", require(\"cosmic.env\").get(\"GITHUB_TOKEN\") or \"\", { timeout_ns = 9000000000 }))'")
    end
    --- What GitHub got since the last look.
    local function taken(): string
      local out = table.concat(got, ", ")
      got = {}
      return out
    end
    ask("GET", "/repos/a/b")
    same(taken(), "GET /repos/a/b ")
    local why = ask("POST", "/repos/a/b/pulls")
    assert(why:find("run GitHub", 1, true) ~= nil, why)
    same(taken(), "")

    it:line("home.md", "GitHub")
    it:text("+GitHub", "WDJB-MJHT")
    it:is("the link", "[...its.window('+GitHub').querySelectorAll('a')].some(it => it.getAttribute('href') === 'https://github.com/login/device')", true)
    -- A phone drops the page while the person is at GitHub.
    it:reload()
    it:text("+GitHub", "WDJB-MJHT")
    local before = polls
    while not (polls > before) do assert(Clock.sleep(Clock.ms(20))) end
    -- Its program can also end there. The next one goes on with the same code.
    it:command("+GitHub", "Del")
    it:is("no window", "!!its.window('+GitHub')", false)
    it:line("home.md", "GitHub")
    it:text("+GitHub", "WDJB-MJHT")
    assert(codes == 1, tostring(codes) .. " codes")
    entered = true
    it:text("+GitHub", "octocat")
    assert(made == 2, "the token was renewed before its end")
    same(got[#got] or "", "GET /user Bearer ghu_2")
    taken()
    ask("POST", "/repos/a/b/pulls")
    same(taken(), "POST /repos/a/b/pulls Bearer ghu_2")
    same(it:sh("echo $GITHUB_TOKEN"), "key:api.github.com")
    -- A database can remove its journal while this reads the folder.
    same(it:sh("grep -rlE 'gh[ur]_[0-9]|dc-secre[t]' /machine /tmp /use 2>/dev/null; echo none"), "none")
    -- A program that asks the Worker for a token gets nothing.
    local said = it:sh("cosmic -e 'print(assert(require(\"cosmic.http\").request(\"POST\", \"https://cosmic-sign-in.cosmic-as.workers.dev/github.com/login/oauth/access_token\", { body = \"grant_type=refresh_token&refresh_token=ghr_2\", timeout_ns = 9000000000 })).status)'")
    same(said, "404")

    -- No sign-in and no key takes the place of this one. The person deletes it, and the window starts the next one.
    entered = false
    it:click(it:part("+GitHub", "a, button", "Delete the sign-in"))
    it:click(it:part("+GitHub", "button.secret"))
    it:text("+GitHub", "WDJB-MJHT")
    -- The next one ends soon, and GitHub refuses to renew it.
    refuses, entered, lasts = true, true, 5
    it:text("+GitHub", "octocat")
    assert(Clock.sleep(Clock.ms(5100)))
    taken()
    ask("GET", "/repos/a/b")
    same(taken(), "GET /repos/a/b ")
  end, true)
end

--- The node of the tailnet, without a tailnet: it starts only if it is needed, says why it cannot join, tries again after a reload, and leaves public
--- sites to the browser. A test with other machines needs a control server, so it is by hand: `Tailnet up server=URL serverkey=KEY`.
local function test_the_node_of_a_tailnet()
  Page.run({}, function(it: Page)
    local nodes = 0
    assert(it.page:answer("*/tailnet.tl", function(_): Browser.Reply?
      nodes = nodes + 1
      return nil
    end))
    assert(it.page:answer("https://public.example/*", function(_): Browser.Reply?
      return { headers = { ["access-control-allow-origin"] = "*" }, body = "public" }
    end))
    it:go()
    same(it:sh("cosmic fetch https://public.example/"), "public")
    local said = it:sh("cosmic fetch http://machine/")
    assert(said:find("Connection refused", 1, true) ~= nil, said)
    -- Nor does a look at / start it, or fail.
    said = it:sh("ls / | grep -cx net")
    assert(said == "1", said)
    assert(nodes == 0, "no node yet")
    said = it:sh("cd /net/tailnet && ls")
    assert(said:find("status", 1, true) ~= nil, said)
    same(it:sh("cosmic json -r '$.state' /net/tailnet/status"), "Stopped")
    same(it:sh("cosmic tailscale status | head -1"), "Stopped")
    -- The network of the node is beside /net. Programs connect by it only after a `bind`.
    same(it:sh("ls /net/tcp; ls /net.alt"), "tcp")
    said = it:sh("(bind /net.alt/tcp /net/tcp; cosmic fetch http://machine/) 2>&1")
    assert(said:find("only by a tailnet: run Tailnet", 1, true) ~= nil, said)
    assert(nodes == 1, tostring(nodes) .. " nodes")
    it:starts("Tailnet")
    it:text("+Tailnet", "not on a tailnet")
    it:click(it:part("+Tailnet", ".body a, .body button", "store an auth key"))
    it:text("+Keys", "controlplane.tailscale.com")
    it:command("+Keys", "Del")
    -- The events tell of the join, and why it fails.
    said = it:sh("(grep -m1 'the last try' /net/tailnet/event > log.txt) & sleep 1; Tailnet up server=http://127.0.0.1:9 serverkey=mkey:" .. ("9"):rep(64) .. " 2>&1; wait; cat log.txt")
    assert(said:find("the page tries again", 1, true) ~= nil and said:find('{"file":"status",', 1, true) ~= nil, said)
    assert(it:sh("cosmic json -r '$.health[0]' /net/tailnet/status"):find("^the last try to join failed, and the page tries again: .") ~= nil)
    it:text("+Tailnet", "the last try to join failed")
    same(it:sh("cosmic fetch https://public.example/"), "public")
    same(it:sh("grep -rl '\"page[.]control\"' ~ 2>/dev/null | wc -l"), "0")
    -- A connection to an address that is none ends no other one, and does not end the node.
    same(it:sh("cosmic -e 'local Net = require(\"cosmic.net\"); for _, one in ipairs({ Net.tcp(\"a b\", 80), Net.tcp(\"machine\", 0) }) do print(Net.connect(one) == nil) end'"), "true\ntrue")
    assert(nodes == 1, tostring(nodes) .. " nodes")
    -- Nothing in the page asks for the node now, so it starts by itself. A resumed page would show its old text in a window.
    it:command("+Tailnet", "Del")
    it:is("no window", "!!its.window('+Tailnet')", false)
    it:reload()
    while not (nodes == 2) do assert(Clock.sleep(Clock.ms(20))) end
    it:starts("Tailnet")
    it:text("+Tailnet", "the last try to join failed")
    it:click(it:part("+Tailnet", ".body a, .body button", "Leave"))
    it:text("+Tailnet", "not on a tailnet")
    same(it:sh("Tailnet status | cosmic json -r '$.state'"), "Stopped")
    it:reload()
    same(it:sh("Tailnet status | cosmic json -r '$.state'"), "Stopped")
  end, true)
end
