--- The site as Cloudflare answers with it, without a browser.

local Server = require("cosmic.http.server")
local Site = require("tests.site")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "COSMIC_TEST_SANDBOX" }, requires = { "env:COSMIC_TEST_SANDBOX" } }

--- Returns the answer for `path`, and its text.
local function got(path: string): (Server.Reply, string)
  local reply = Site.answers()(path)
  local text = reply.body
  return reply, if text is string then text else "" end
end

--- The pages of the documentation (site/pages.tl) have their text in the HTML, and do not load cosmic.
local function test_the_documentation()
  for _, one in ipairs({
      { "/docs", "Library", "cosmic.csv" }, { "/docs/cosmic.csv", "cosmic.csv", "Csv.decode" }, { "/errors/nil_not_allowed", "Nil is its own type", "How to fix it" },
      { "/guides/sql", "SQL", "SQLite" }, { "/help/test", "cosmic test", "--bail" },
      -- A module's name may end as a file's does.
      { "/docs/cosmic.html", "cosmic.html", "" }, { "/docs/cosmic.template.html", "cosmic.template.html", "" }, { "/docs/cosmic.template", "cosmic.template", "" },
  }) do
    local path = one[1]!
    local reply, text = got(path)
    local title = (text:match("<h1[^>]*>(.-)</h1>") or ""):gsub("<[^>]*>", "")
    local main = assert(text:match("<main.*</main>"), path)
    assert(reply.status == 200 and title == one[2] and main:find(one[3]!, 1, true) ~= nil, path .. ": " .. title)
    for script in text:gmatch("<script[^>]*>") do
      assert(script:find('src="/pages.js"', 1, true) ~= nil, path .. ": " .. script)
    end
    assert(text:find("%.wasm") == nil, path)
    local raw, words = got(path .. ".md")
    assert(raw.status == 200 and String.starts_with(words, "# "), path .. ".md")
  end
  local reply, text = got("/try/cosmic.csv.decode.txt")
  assert(reply.status == 200 and String.starts_with(text, "local Csv"), text:sub(1, 80))
end

local function test_addresses()
  local home = select(2, got("/"))
  for _, path in ipairs({ "/your/desk", "/invite", "/try/cosmic.csv.decode" }) do
    local reply, text = got(path)
    assert(reply.status == 200 and text == home, path)
  end
  assert(got("/nothing").status == 404 and got("/docs/nothing").status == 404)
  local reply = got("/docs/")
  assert(reply.status == 301 and reply.headers!["Location"] == "/docs")
end
