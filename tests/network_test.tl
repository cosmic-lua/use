local Browser = require("cosmic.browser")
local Clock = require("cosmic.clock")
local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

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

local function same(came: string, wanted: string)
  if came ~= wanted then error("it is: " .. came .. "\nwanted: " .. wanted, 2) end
end

--- The sign-in to GitHub: the person sees a code, the token stays outside the machine, goes only to GitHub, and is renewed.
local function test_the_sign_in_to_github()
  Page.run({}, function(it: Page)
    local polls, made = 0, 0
    local entered, refuses, brief = false, false, false
    local got: mut {string} = {}
    local asked: mut {string} = {}
    --- The next token, which ends after `seconds`. One that ends in 200 s is renewed at its first use.
    local function token(seconds: integer): Browser.Reply
      made = made + 1
      return reply(200, { access_token = "ghu_" .. tostring(made), refresh_token = "ghr_" .. tostring(made), expires_in = seconds })
    end
    -- The Worker site/sign_in, and GitHub behind it.
    assert(it.page:answer("https://cosmic-sign-in.*", function(request: Browser.Request): Browser.Reply?
      if request.method == "OPTIONS" then return { status = 204, headers = HEADERS } end
      local body = assert(Json.decode_object(request.body))
      local grant = Json.string_of(body["grant_type"]) or "code"
      asked[#asked + 1] = grant
      if request.url:find("/code$") ~= nil then
        return reply(200, { device_code = "dc-secret", user_code = "WDJB-MJHT", verification_uri = "https://github.com/login/device", interval = 1, expires_in = 900 })
      end
      if body["grant_type"] == "refresh_token" then
        if refuses or body["refresh_token"] ~= "ghr_" .. tostring(made) then
          return reply(200, { error = "bad_refresh_token" })
        end
        return token(if brief then 200 else 28800 end)
      end
      polls = polls + 1
      return if entered then token(200) else reply(200, { error = "authorization_pending" }) end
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
      return if signed ~= "" then reply(200, { login = "octocat" }) else reply(401, { message = "Requires authentication" }) end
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
    assert(why:find("win run GitHub", 1, true) ~= nil, why)
    same(taken(), "")

    it:line("home.md", "GitHub")
    it:text("+GitHub", "WDJB-MJHT")
    it:is("the link", "[...its.window('+GitHub').querySelectorAll('a')].some(it => it.getAttribute('href') === 'https://github.com/login/device')", true)
    -- A phone drops the page while the person is at GitHub.
    it:reload()
    it:text("+GitHub", "WDJB-MJHT")
    local before = polls
    while not (polls > before) do assert(Clock.sleep(Clock.ms(20))) end
    entered = true
    it:text("+GitHub", "octocat")
    assert(made == 2, "the token was renewed before its end")
    same(got[#got] or "", "GET /user Bearer ghu_2")
    taken()
    ask("POST", "/repos/a/b/pulls")
    same(taken(), "POST /repos/a/b/pulls Bearer ghu_2")
    same(it:sh("echo $GITHUB_TOKEN"), "key:api.github.com")
    same(it:sh("grep -rlE 'gh[ur]_[0-9]|dc-secre[t]' /home /disk /tmp /use; echo none"), "none")

    -- A token that the person types is theirs: it stays when the one of the sign-in ends, which is soon.
    brief = true
    it:click(it:part("+GitHub", "a, button", "Sign in again"))
    it:is("the sign-in", "its.text('+GitHub').includes('Sign in again')", false)
    it:text("+GitHub", "octocat")
    it:line("home.md", "win write home.md/ctl \"hidden api.github.com ghp_ Type a token\"")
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
    refuses = true
    it:click(it:part("+GitHub", "a, button", "Sign in again"))
    it:text("+GitHub", "refused the new token")
    taken()
    ask("GET", "/repos/a/b")
    same(taken(), "GET /repos/a/b ")
  end, true)
end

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
    it:sh("win run Tailnet")
    it:text("+Tailnet", "not on a tailnet")
    said = it:sh("Tailnet join --login-server http://127.0.0.1:9 --control-key mkey:" .. ("9"):rep(64))
    assert(said:find("^joining%. The last try failed: .") ~= nil, said)
    it:text("+Tailnet", "The last try failed")
    same(it:sh("cosmic fetch https://public.example/"), "public")
    same(it:sh("grep -rl 'page[.]control' ~ /disk 2>/dev/null | wc -l"), "0")
    -- A connection to an address that is none ends no other one, and does not end the node.
    same(it:sh("cosmic -e 'local Net = require(\"cosmic.net\"); for _, one in ipairs({ Net.tcp(\"a b\", 80), Net.tcp(\"machine\", 0) }) do print(Net.connect(one) == nil) end'"), "true\ntrue")
    assert(nodes == 1, tostring(nodes) .. " nodes")
    -- Nothing in the page asks for the node now, so it starts by itself. A resumed page would show its old text in a window.
    it:command("+Tailnet", "Del")
    it:is("no window", "!!its.window('+Tailnet')", false)
    it:reload()
    while not (nodes == 2) do assert(Clock.sleep(Clock.ms(20))) end
    it:sh("win run Tailnet")
    it:text("+Tailnet", "The last try failed")
    it:click(it:part("+Tailnet", ".body a, .body button", "Leave"))
    it:text("+Tailnet", "not on a tailnet")
    same(it:sh("Tailnet status"), "not on a tailnet")
    it:reload()
    same(it:sh("Tailnet status"), "not on a tailnet")
  end, true)
end
