local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Server = require("cosmic.http.server")
local Site = require("web.server")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ grants = { { path = "page/_redirects", letters = "r" } } }

--- A database of two parts, the last of them short.
local DATABASE <const> = ("a"):rep(64 * 4096) .. "end"
local BOOK <const> = assert(Json.encode({
  version = "cosmic 1",
  names = { ["Csv.decode"] = "docs/cosmic.csv" },
  programs = { ["cosmic.csv.decode"] = "print(1)" },
  pages = { ["docs/cosmic.csv"] = { title = "cosmic.csv", about = "Rows.", markdown = "# cosmic.csv\n\n## Csv.decode\n" } },
}))

local record Answer
  status: integer
  body: string
  headers: {string: string}
end

--- What the site answers to a request for `address`, of a browser that found it at `host`.
local function answer(address: string, host?: string, method?: string): Answer
  local source: Site.Source = {
    file = function(path: string): (Site.File) | (nil, Failure)
      if path == "_redirects" then
        return { type = "text/plain", data = assert(Fs.read("page/_redirects")) }
      end
      if path == "index.html" then return { type = "text/html", data = "the page" } end
      if path == "app.js" then
        return { type = "text/javascript", data = "long", gzip = "short" }
      end
      return nil, Failure.new(path .. ": no such file")
    end,
    database = function(name: string): (string) | (nil, Failure)
      if name == "node" then return DATABASE end
      return nil, Failure.new(name .. ": no such program")
    end,
    cosmic = function(): string? return "1" end,
    book = function(): (string) | (nil, Failure) return BOOK end,
  }
  local path, query = address:match("^([^?]*)%??(.*)$")
  local request: Server.Request = {
    method = method or "GET", target = address, path = path!, query = query!, version = "HTTP/1.1",
    headers = { host = host or "localhost:1", ["accept-encoding"] = "gzip" }, body = Stream.from_string(""),
    gone = function(): boolean return false end, wait_gone = function(_?: integer): boolean
      return false
    end,
  }
  local reply = Site.answering(source, function(_: string) end)(request)
  local headers: mut {string: string} = {}
  for name, value in pairs(reply.headers or {}) do
    if value is string then headers[name] = value end
  end
  local body = reply.body
  return { status = reply.status, headers = headers, body = if body is string then body else "" end }
end

local function test_the_page_answers_its_own_addresses()
  for _, path in ipairs({ "/", "/your", "/your/", "/your/database", "/your-database", "/invite", "/try/cosmic.csv.decode" }) do
    local got = answer(path)
    assert(got.status == 200 and got.body == "the page", path)
  end
  for _, path in ipairs({ "/state.sealed", "/none.js", "/../cosmic.db", "/yours", "/elsewhere" }) do
    assert(answer(path).status == 404, path)
  end
  assert(answer("/", nil, "POST").status == 405)
end

--- A page at an address of numbers can have no passkey.
local function test_the_number_leads_to_the_name()
  local sent = answer("/your/database?plain", "127.0.0.1:8088")
  assert(sent.status == 307 and sent.headers["Location"] == "http://localhost:8088/your/database?plain")
end

local function test_a_program_comes_in_parts()
  assert(answer("/node/index.json").body == '{"cosmic":"1","first":[],"page":4096,"per":64,"size":262147,"start":0}')
  assert(answer("/node/0.wasm").body == DATABASE:sub(1, 64 * 4096) and answer("/node/1.wasm").body == "end")
  assert(answer("/node/2.wasm").status == 404 and answer("/other/0.wasm").status == 404)
end

local function test_a_file_goes_packed_where_the_browser_takes_it()
  local got = answer("/app.js")
  assert(got.body == "short" and got.headers["Content-Encoding"] == "gzip")
end

local function test_the_pages_to_read_are_there()
  local page, text, lost = answer("/docs/cosmic.csv"), answer("/docs/cosmic.csv.md"), answer("/docs/Csv.decode")
  assert(page.status == 200 and page.body:find("Csv.decode", 1, true) ~= nil)
  assert(text.status == 200 and text.headers["Content-Type"]!:find("text/markdown", 1, true) ~= nil)
  assert(lost.status == 404 and lost.body == answer("/docs").body, "a name with no page has the list, whose script looks for it")
  assert(answer("/try/cosmic.csv.decode.txt").body == "print(1)" and answer("/try/none.txt").status == 404)
end
