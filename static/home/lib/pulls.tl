--- The pull requests of GitHub for a person (apps/Pulls). They are files in /mnt/github ([`lib.github_files`]), whose `README` tells what each one has.
--- This module names them, reads them, and writes the texts that a window shows.

local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Markdown = require("cosmic.markdown")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")
local Table = require("lib.table")

local record Pulls
  --- A repository, such as `cosmic-lua/use`, and a pull request in it. Without a `number`, all open ones are meant, and without a `repo`, those of all
  --- repositories.
  record Place
    repo?: string
    number?: string
  end
  --- The folder of the files.
  AT: string
end

Pulls.AT = "/mnt/github"

--- The repository of a number such as `#7285` in a text that is not in a folder of /mnt/github.
local USUAL <const> = "cosmic-lua/cosmic"
--- The length up to which a window shows the diff itself.
local LONG <const> = 200000

local type Object = {string: Json.Value}

--- Returns the text `name` of `object`, or "".
local function text_in(object: Object, name: string): string
  return Json.string_of(object[name]) or ""
end

--- Returns the pull requests that `words` names, or nil if it names none: "" (all), `OWNER/REPO`, `OWNER/REPO#7285`, `#7285`, an address at GitHub or a path in
--- /mnt/github. `#7285` is one of the repository of `folder`, if that is a folder of /mnt/github.
function Pulls.place(words: string, folder: string): Pulls.Place?
  local text = String.trim(words)
  if text == "" then return {} end
  local number = text:match("^#?(%d+)$")
  if number ~= nil then
    return { repo = folder:match("^/mnt/github/([^/]+/[^/]+)") or USUAL, number = number }
  end
  local path = text:match("^https?://github%.com/(.*)$") or text:match("^/mnt/github/(.*)$") or text
  local repo, rest = path:match("^([%w_.-]+/[%w_.-]+)(.*)$")
  if repo == nil or rest == nil then return nil end
  if rest:find("^/?$") ~= nil or rest:find("^/pulls?/?$") ~= nil then return { repo = repo } end
  local of = rest:match("^#(%d+)$") or rest:match("^/pull/(%d+)$") or rest:match("^/pull/(%d+)[/?#]")
  return if of ~= nil then { repo = repo, number = of } else nil end
end

--- Returns the folder of the files for `place`.
function Pulls.folder(place: Pulls.Place): string
  if place.repo == nil then return Pulls.AT end
  return Pulls.AT .. "/" .. place.repo! .. "/pull" .. (if place.number ~= nil then "/" .. place.number! else "" end)
end

--- Returns the name of the window for `place`, such as `+cosmic-7285`. Another owner than that of cosmic is in it, as in `+whilp.tools-12`.
function Pulls.name(place: Pulls.Place): string
  if place.repo == nil then return "+Pulls" end
  -- The name of an owner has no dot.
  return "+" .. (place.repo!:gsub("^cosmic%-lua/", ""):gsub("/", ".")) .. (if place.number ~= nil then "-" .. place.number! else "-pulls" end)
end

--- Returns the objects in the lines of JSON in the file `path`.
local function objects(path: string): ({Object}) | (nil, Failure)
  local text, why = Fs.read(path)
  if text == nil then return nil, why end
  local out: mut {Object} = {}
  for line in text:gmatch("[^\n]+") do
    local object, wrong = Json.decode_object(line)
    if object == nil then return nil, wrong end
    out[#out + 1] = object
  end
  return out
end

--- Returns `text` as code in a block that it cannot end.
function Pulls.block(language: string, text: string): string
  local fence = "```"
  for marks in text:gmatch("`+") do
    if #marks >= #fence then fence = marks .. "`" end
  end
  return fence .. language .. "\n" .. text .. (if String.ends_with(text, "\n") then "" else "\n" end) .. fence .. "\n"
end

--- Returns whether `node` or a part of it is a link that presses a command, or a block that a view draws, which can have one. The view `diff` draws only text.
local function presses(node: Markdown.Node): boolean
  local view = if node.kind == "code_block" then node.language else nil end
  if view ~= nil and view ~= "diff" and Fs.stat(Own.path("views/" .. view .. ".tl")) ~= nil then
    return true
  end
  if node.kind == "link" and String.starts_with(String.trim(node.dest or ""), "!") then
    return true
  end
  for _, kid in ipairs(node.kids) do
    if presses(kid) then return true end
  end
  return false
end

--- Returns `text` without the comments of HTML, which GitHub does not show. What is in code stays.
local function shown(text: string): string
  if text:find("<!--", 1, true) == nil then return text end
  -- The first byte of each piece of code, and the one after it.
  local codes: mut {{integer}} = {}
  local function walk(node: Markdown.Node, before: integer)
    if node.kind == "code" or node.kind == "code_block" then
      local first = before + node.offset
      codes[#codes + 1] = { first, first + node.length }
    end
    for _, kid in ipairs(node.kids) do
      walk(kid, before)
    end
  end
  for _, one in ipairs(Markdown.read(text).blocks) do
    walk(one.node, one.offset - 1)
  end
  local out: mut {string} = {}
  local at, from, n = 1, 1, 1
  while true do
    local start = text:find("<!--", from, true)
    if start == nil then break end
    while codes[n] ~= nil and codes[n]![2]! <= start do
      n = n + 1
    end
    local code = codes[n]
    if code ~= nil and code[1]! <= start then
      from = code[2]!
      continue
    end
    -- `<!-->` is a whole comment.
    local _, last = text:find("-->", start + 2, true)
    if last == nil then break end
    local piece = text:sub(at, start - 1)
    out[#out + 1] = piece
    at, from = last + 1, last + 1
  end
  return table.concat(out) .. text:sub(at)
end

--- Returns the Markdown `text` that someone else wrote for a page with other texts, with `mark` before each line, such as `> `. It shows as its source
--- if it would change what the page means: if it has a button, which would press a word of this program, or if it does not end, so that what follows would be
--- a part of it.
function Pulls.said(text: string, mark: string): string
  local words = text:gsub("\r\n?", "\n"):gsub("^%s*\n", ""):gsub("%s+$", "")
  if words == "" then return "" end
  local function marked(lines: string): string return mark .. lines:gsub("\n", "\n" .. mark) end
  -- The mark can change what a line means, so it is there already.
  local page = marked(words)
  local read = Markdown.read(page .. "\n\n# end\n")
  local last = read.blocks[#read.blocks]
  local whole = last ~= nil and last.node.kind == "heading"
  for _, one in ipairs(read.blocks) do
    whole = whole and not presses(one.node)
  end
  return (if whole then page else marked((Pulls.block("text", words):gsub("\n$", ""))) end) .. "\n"
end

--- Returns the same for a text from GitHub, which does not show the comments of HTML.
function Pulls.quoted(text: string, mark: string): string
  return Pulls.said(shown((text:gsub("\r\n?", "\n"))), mark)
end

--- Returns `text` as words in a line of Markdown, in which no character has a meaning. A `|` means something only in a table, and [`Table.text`] sees to it.
function Pulls.plain(text: string): string
  return (text:gsub("%c", " "):gsub("[^%P|]", "\\%0"))
end

--- Returns what the checks say, such as `1 failed, 2 pending`, or "" without checks.
local function checks_of(pull: Object): string
  local checks = Json.object_of(pull["checks"])
  if checks == nil then return "" end
  local out: mut {string} = {}
  for _, name in ipairs({ "failed", "pending", "passed" }) do
    local count = Json.integer_of(checks[name]) or 0
    -- Those that passed count only if all did.
    if count > 0 and (name ~= "passed" or #out == 0) then
      out[#out + 1] = tostring(count) .. " " .. name
    end
  end
  return table.concat(out, ", ")
end

--- Returns the state of a pull request for a person.
local function state_of(pull: Object): string
  if Json.boolean_of(pull["merged"]) == true then return "merged" end
  if text_in(pull, "state") == "closed" then return "closed" end
  local review = text_in(pull, "review"):gsub("_", " ")
  return (if Json.boolean_of(pull["draft"]) == true then "draft" else "ready" end) .. (if review ~= "" then ", " .. review else "" end)
end

--- Returns the repositories that the person gave the GitHub app, as `OWNER/REPO`.
local function repositories(): ({string}) | (nil, Failure)
  local owners, why = Fs.list(Pulls.AT)
  if owners == nil then return nil, why end
  local out: mut {string} = {}
  for _, owner in ipairs(owners) do
    -- The files beside them are `README`, `status` and `event`.
    local names, _ = Fs.list(Pulls.AT .. "/" .. owner)
    for _, name in ipairs(names or {}) do
      out[#out + 1] = owner .. "/" .. name
    end
  end
  return out
end

--- Returns the text with the open pull requests of `place`, the newest first. A number is a button whose line is `show OWNER/REPO#NUMBER`.
function Pulls.list(place: Pulls.Place): (string) | (nil, Failure)
  local repos: {string} = {}
  if place.repo ~= nil then
    repos = { place.repo! }
  else
    local all, why = repositories()
    if all == nil then return nil, why end
    repos = all
  end
  local texts: mut {string: string} = {}
  local fault: Failure? = nil
  local empty: mut {string} = {}
  Poll.within(function()
    local reads: mut {Poll.Task} = {}
    for i, repo in ipairs(repos) do
      reads[i] = Poll.spawn(function()
        local pulls, why = objects(Pulls.folder({ repo = repo }) .. "/index")
        if pulls == nil then
          texts[repo] = Pulls.plain(tostring(why)) .. "\n"
          fault = why
          return
        end
        if #pulls == 0 then return end
        local rows: mut {{string}} = {}
        for n = #pulls, 1, -1 do
          local pull = pulls[n]!
          local id = text_in(pull, "id")
          rows[#rows + 1] = { "[#" .. id .. "](<!show " .. repo .. "#" .. id .. ">)", Pulls.plain(text_in(pull, "title")), Pulls.plain(text_in(pull, "by")), state_of(pull), checks_of(pull), text_in(pull, "changed") }
        end
        texts[repo] = Table.text({ "", "title", "by", "state", "checks", "changed" }, rows)
      end)
    end
    for _, read in ipairs(reads) do
      local _, _ = read:join()
    end
  end)
  -- With one repository, its failure is that of the whole.
  local failed = fault
  if failed ~= nil and #repos == 1 then return nil, failed end
  local out: mut {string} = {}
  for _, repo in ipairs(repos) do
    local text = texts[repo]
    if text == nil then
      empty[#empty + 1] = repo
    else
      out[#out + 1] = "## " .. Pulls.plain(repo) .. "\n\n" .. text
    end
  end
  if #repos == 0 then
    return "The GitHub app has no repository yet. `GitHub` shows where you choose them.\n"
  end
  if #empty > 0 then
    out[#out + 1] = "No open pull request: " .. Pulls.plain(table.concat(empty, ", ")) .. "\n"
  end
  return table.concat(out, "\n")
end

--- Returns the text of the pull request at `place`: what it is, its description, the checks that did not pass, the conversation and the diff. Returns the words for the tag too:
--- what the person can do with it now.
function Pulls.one(place: Pulls.Place): (string, {string}) | (nil, Failure)
  local folder <const> = Pulls.folder(place)
  local status, why = Fs.read(folder .. "/status")
  if status == nil then return nil, why end
  local pull, wrong = Json.decode_object(status)
  if pull == nil then return nil, wrong end
  local body, unread = Fs.read(folder .. "/body.md")
  if body == nil then return nil, unread end
  local said, unsaid = objects(folder .. "/said")
  if said == nil then return nil, unsaid end
  local number, state = place.number or "", state_of(pull)
  local checks = checks_of(pull)
  local out: mut {string} = {
    "# " .. Pulls.plain(text_in(pull, "title")) .. "\n",
    "**" .. state .. "** · " .. Pulls.plain(text_in(pull, "by")) .. " · " .. Pulls.plain(text_in(pull, "head")) .. " → " .. Pulls.plain(text_in(pull, "base")) .. " · " .. text_in(pull, "changed") .. (if checks ~= "" then " · checks: " .. checks else "" end) .. (if Json.boolean_of(pull["mergeable"]) == false then " · **has conflicts**" else "" end) .. "\n",
    "[#" .. number .. " at GitHub](<https://github.com/" .. (place.repo or "") .. "/pull/" .. number .. ">) · [diff](<" .. folder .. "/changes.diff>) · [all files](<" .. folder .. "/>)\n",
  }
  local about = Pulls.quoted(body, "")
  if about ~= "" then out[#out + 1] = about end
  -- A repository can hide its checks from the app. The rest shows without them.
  local each, _ = objects(folder .. "/checks/index")
  local rows: mut {{string}} = {}
  for _, check in ipairs(each or {}) do
    local result, id = text_in(check, "result"), text_in(check, "id")
    if result == "success" or result == "skipped" or result == "neutral" then continue end
    -- Only a job of GitHub Actions has a log. Another check has a page.
    local url, more = text_in(check, "url"), ""
    if url:find("/actions/runs/", 1, true) ~= nil then
      more = if result ~= "" and id ~= "" then "[log](<" .. folder .. "/checks/" .. id .. "/log>)" else "" end
    elseif url:find("^https?://[^%s<>\\]+$") ~= nil then
      more = "[page](<" .. url .. ">)"
    end
    rows[#rows + 1] = { Pulls.plain(text_in(check, "name")), if result ~= "" then result else text_in(check, "state") end, more }
  end
  if #rows > 0 then
    out[#out + 1] = "## checks\n\n" .. Table.text({ "name", "result", "" }, rows)
  end
  if #said > 0 then
    out[#out + 1] = "## conversation\n"
    for _, text in ipairs(said) do
      local review = text_in(text, "review"):gsub("_", " ")
      out[#out + 1] = "**" .. Pulls.plain(if text_in(text, "by") ~= "" then text_in(text, "by") else "ghost" end) .. "** " .. text_in(text, "at") .. (if review ~= "" then " · " .. review else "" end) .. "\n\n" .. Pulls.quoted(text_in(text, "text"), "> ")
    end
  end
  -- The page is useful without the diff too.
  local diff, undrawn = Fs.read(folder .. "/changes.diff")
  if diff == nil then
    out[#out + 1] = "## diff\n\n" .. Pulls.plain(tostring(undrawn)) .. "\n"
  elseif #diff <= LONG then
    out[#out + 1] = "## diff\n\n" .. Pulls.block("diff", String.as_utf8(diff))
  else
    out[#out + 1] = "## diff\n\nIt is long: [open it](<" .. folder .. "/changes.diff>).\n"
  end
  local words: mut {string} = {}
  if state == "closed" then
    words[1] = "Reopen"
  elseif state ~= "merged" then
    local draft = Json.boolean_of(pull["draft"]) == true
    words[1] = if draft then "Ready" else "Draft" end
    if not draft then words[#words + 1] = "Merge" end
    words[#words + 1] = "Close"
    if checks:find("failed", 1, true) ~= nil then words[#words + 1] = "Rerun" end
  end
  return table.concat(out, "\n"), words
end

--- Returns the line of `ctl` for a word of the tag, or nil for any other word.
function Pulls.line(word: string): string?
  local lines: {string: string} = { Ready = "ready", Draft = "draft", Merge = "merge", Close = "state closed", Reopen = "state open", Rerun = "rerun" }
  return lines[word]
end

return Pulls
