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
    local entered, refuses, brief, limited = false, false, false, false
    local got: mut {string} = {}
    local asked: mut {string} = {}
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
      asked[#asked + 1] = body["grant_type"] or "code"
      if request.url:find("/github%.com/login/device/code$") ~= nil then
        codes = codes + 1
        return reply(200, { device_code = "dc-secret", user_code = "WDJB-MJHT", verification_uri = "https://github.com/login/device", interval = 1, expires_in = 900 })
      end
      if body["grant_type"] == "refresh_token" then
        if refuses or body["refresh_token"] ~= "ghr_" .. tostring(made) then
          return reply(200, { error = "bad_refresh_token" })
        end
        return token(if brief then 200 else 28800 end)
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
    same(it:sh("grep -rlE 'gh[ur]_[0-9]|dc-secre[t]' /home /disk /tmp /use; echo none"), "none")
    -- A program that asks for a token itself gets only its name, also at the address of the Worker.
    for _, address in ipairs({ "https://github.com/login/oauth/access_token?a=b", "https://cosmic-sign-in.cosmic-as.workers.dev/github.com/login/oauth/access_token" }) do
      local said = it:sh("cosmic -e 'print(assert(require(\"cosmic.oauth\").post(\"" .. address .. "\", { { name = \"grant_type\", value = \"refresh_token\" }, { name = \"refresh_token\", value = \"ghr_" .. tostring(made) .. "\" } }, { client_id = \"" .. CLIENT .. "\", timeout_ns = 9000000000 })).body)'")
      assert(said:find('"access_token":"key:api.github.com"', 1, true) ~= nil and said:find("gh[ur]_") == nil, said)
    end

    -- A token that the person types is theirs: it stays when the one of the sign-in ends, which is soon.
    brief = true
    it:click(it:part("+GitHub", "a, button", "Sign in again"))
    it:is("the sign-in", "its.text('+GitHub').includes('Sign in again')", false)
    it:text("+GitHub", "octocat")
    it:line("home.md", "echo hidden api.github.com ghp_ Type a token > " .. it:files("home.md") .. "/ctl")
    it:is("the field", "!!document.querySelector('input.secret')", true)
    it:click("input.secret")
    it:type("ghp_0123456789")
    it:press("Enter")
    it:is("no field", "!!document.querySelector('input.secret')", false)
    taken()
    asked = {}
    ask("GET", "/repos/a/b")
    same(taken(), "GET /repos/a/b Bearer ghp_0123456789")
    same(table.concat(asked, " "), "")
    -- The next one ends soon, and GitHub refuses to renew it.
    refuses, brief = true, false
    lasts = 1
    it:click(it:part("+GitHub", "a, button", "Sign in again"))
    it:is("the sign-in", "its.text('+GitHub').includes('Sign in again')", false)
    it:text("+GitHub", "octocat")
    assert(Clock.sleep(Clock.ms(1100)))
    taken()
    ask("GET", "/repos/a/b")
    same(taken(), "GET /repos/a/b ")
  end, true)
end

--- Another service needs only a line in services.json. This one asks for a scope, and its token does not end.
local function test_the_sign_in_to_another_service()
  Page.run({}, function(it: Page)
    local signed, scope, entered = "", "", false
    assert(it.page:answer("*/home/services.json", function(_): Browser.Reply?
      return { headers = { ["content-type"] = "application/json" }, body = '[{"name":"Other","host":"api.other.example","code":"https://id.other.example/device","token":"https://id.other.example/token","client":"app-1","scope":"read write","variable":"OTHER_TOKEN"}]' }
    end))
    assert(it.page:answer("https://cosmic-sign-in.*", function(request: Browser.Request): Browser.Reply?
      local body = form(request.body)
      if request.url:find("/id%.other%.example/device$") ~= nil then
        scope = body["scope"] or ""
        return reply(200, { device_code = "dc", user_code = "AB-1", verification_uri = "https://other.example/enter", interval = 1 })
      end
      assert(request.url:find("/id%.other%.example/token$") ~= nil and body["device_code"] == "dc", request.url)
      if not entered then return reply(400, { error = "authorization_pending" }) end
      return reply(200, { access_token = "secret-1", token_type = "Bearer" })
    end))
    assert(it.page:answer("https://api.other.example/*", function(request: Browser.Request): Browser.Reply?
      if request.method == "OPTIONS" then return { status = 204, headers = HEADERS } end
      signed = header(request, "authorization")
      return reply(if signed ~= "" then 200 else 401 end, {})
    end))
    it:go()
    it:sh("mkdir -p ~/apps/Other")
    it:put("apps/Other/main.tl", 'require("lib.services").window("Other", function(token: string): string return if require("cosmic.http").get("https://api.other.example/me", { timeout_ns = 9000000000, headers = { Authorization = "Bearer " .. token } })!.status == 200 then "You are in." else "" end end)\n')
    it:line("home.md", "Other")
    it:text("+Other", "AB-1")
    entered = true
    it:text("+Other", "You are in.")
    same(scope, "read write")
    same(it:sh("echo $OTHER_TOKEN"), "key:api.other.example")
    same(signed, "Bearer secret-1")
  end, true)
end

--- Asks the node for the next state, and stops before there is one. Prints whether the answer had begun
--- within 5 seconds, and whether it was complete.
local WAITS <const> = [[
local Clock = require("cosmic.clock")
local Http = require("cosmic.http")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local URL <const>, VIA <const> = "http://tailnet/page/look", Net.unix("/var/run/tailscale/tailscaled.sock")
Poll.run(function()
  local seen = assert(Http.request("POST", URL, { via = VIA, body = "", timeout_ns = Clock.seconds(20) })).body
  local began = Clock.monotonic_ns()
  local answer = assert(Http.open(URL, { method = "POST", via = VIA, body = seen, timeout_ns = Clock.seconds(20) }))
  local soon, whole = Clock.monotonic_ns() - began < Clock.seconds(5), false
  local reading = Poll.spawn(function()
    whole = answer.body:read() ~= nil
  end)
  assert(Clock.sleep(Clock.ms(700)))
  reading:cancel()
  print(soon, whole)
end)
]]

--- The node of the tailnet, without a tailnet: it starts only if it is needed, says why it cannot join, tries again after a reload, and leaves public
--- sites to the browser. A test with other machines needs a control server, so it is by hand: `Tailnet join --login-server URL --control-key KEY`.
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
    assert(nodes == 0, "no node yet")
    same(it:sh("Tailnet status"), "not on a tailnet")
    same(it:sh("cosmic tailscale status | head -1"), "Stopped")
    assert(nodes == 1, tostring(nodes) .. " nodes")
    it:starts("Tailnet")
    it:text("+Tailnet", "not on a tailnet")
    -- An answer that waits for a change begins at once, or `Measure` would count the wait as a slow request.
    it:put("waits.tl", WAITS)
    same(it:sh("cosmic waits.tl"), "true\tfalse")
    said = it:sh("Tailnet join --login-server http://127.0.0.1:9 --control-key mkey:" .. ("9"):rep(64))
    assert(said:find("^joining%. The last try failed: .") ~= nil, said)
    it:text("+Tailnet", "The last try failed")
    same(it:sh("cosmic fetch https://public.example/"), "public")
    same(it:sh("grep -rl '\"page[.]control\"' ~ /disk 2>/dev/null | wc -l"), "0")
    -- A connection to an address that is none ends no other one, and does not end the node.
    same(it:sh("cosmic -e 'local Net = require(\"cosmic.net\"); for _, one in ipairs({ Net.tcp(\"a b\", 80), Net.tcp(\"machine\", 0) }) do print(Net.connect(one) == nil) end'"), "true\ntrue")
    assert(nodes == 1, tostring(nodes) .. " nodes")
    -- Nothing in the page asks for the node now, so it starts by itself. A resumed page would show its old text in a window.
    it:command("+Tailnet", "Del")
    it:is("no window", "!!its.window('+Tailnet')", false)
    it:reload()
    while not (nodes == 2) do assert(Clock.sleep(Clock.ms(20))) end
    it:starts("Tailnet")
    it:text("+Tailnet", "The last try failed")
    it:click(it:part("+Tailnet", ".body a, .body button", "Leave"))
    it:text("+Tailnet", "not on a tailnet")
    same(it:sh("Tailnet status"), "not on a tailnet")
    it:reload()
    same(it:sh("Tailnet status"), "not on a tailnet")
  end, true)
end
