--- Makes mac/Sources/Host/Message.swift, the messages of lib/host.tl for the Mac app and the iPhone app. Both apps make it anew before they compile it
--- (cmd/mac/message.tl), so it is not in the repository. It is here because it needs the modules of the home folder, which does not have the tests.

local Shape = require("cosmic.shape")
local _ = require("lib.host")

local record Swift
end

local record Named
  name: string
  node: Shape.Node
end
--- The records of a message. One that is in another comes before it.
local ALL <const>: {Named} = {
  { name = "Row", node = Shape.record_of("lib.host.Row").node },
  { name = "Column", node = Shape.record_of("lib.host.Column").node },
  { name = "Sign", node = Shape.record_of("lib.host.Sign").node },
  { name = "Marked", node = Shape.record_of("lib.host.Marked").node },
  { name = "Ask", node = Shape.record_of("lib.host.Ask").node },
  { name = "State", node = Shape.record_of("lib.host.State").node },
  { name = "Section", node = Shape.record_of("lib.host.Section").node },
  { name = "Choice", node = Shape.record_of("lib.host.Choice").node },
  { name = "Spot", node = Shape.record_of("lib.host.Spot").node },
  { name = "Mark", node = Shape.record_of("lib.host.Mark").node },
  { name = "Said", node = Shape.record_of("lib.host.Said").node },
  { name = "Remark", node = Shape.record_of("lib.host.Remark").node },
  { name = "Block", node = Shape.record_of("lib.host.Block").node },
  { name = "Theme", node = Shape.record_of("lib.host.Theme").node },
}
local MESSAGE <const> = Shape.record_of("lib.host.Message").node
--- The enums, by a member that only this one has: the checker keeps the members and not the name.
local ENUMS <const>: {string: string} = { layout = "Kind", pen = "Shape" }
--- The records that the apps read in their own way.
local OWN <const>: {string: string} = { Theme = "Style" }
local LEAVES <const>: {string: string} = { string = "String", number = "Double", integer = "Int", boolean = "Bool" }
--- What a field has at first in a record that an app makes itself.
local FIRST <const>: {string: string} = { String = '""', Double = "0", Int = "0", Bool = "false" }

--- Returns the names of the fields of `node` in order.
local function names_of(node: Shape.Node): {string}
  local out: mut {string} = {}
  for name, _ in pairs(node.fields or {}) do
    out[#out + 1] = name
  end
  table.sort(out)
  return out
end

--- Returns what tells one type from another: its fields, or its members.
local function sign_of(node: Shape.Node): string
  local out: mut {string} = { node.kind }
  if node.of ~= nil then out[#out + 1] = sign_of(node.of!) end
  for _, one in ipairs(node.values or {}) do
    out[#out + 1] = tostring(one)
  end
  for _, name in ipairs(names_of(node)) do
    local field = node.fields![name]!
    out[#out + 1] = name .. (if field.optional then "?" else ":" end) .. sign_of(field)
  end
  return "(" .. table.concat(out, " ") .. ")"
end

--- Returns the text of the file.
function Swift.text(): string
  local known, enums: mut {string: string}, mut {string: string} = {}, {}
  --- Returns the type of a field, which can also be optional.
  local function type_of(node: Shape.Node, where: string): string
    if node.kind == "list" then return "[" .. type_of(assert(node.of), where) .. "]" end
    if node.kind == "map" then return "Named<" .. type_of(assert(node.of), where) .. ">" end
    if node.kind == "one_of" then
      local values, its: mut {string}, string? = {}, nil
      for i, one in ipairs(assert(node.values)) do
        values[i] = tostring(one)
        its = its or ENUMS[values[i]!]
      end
      local name = assert(its, where .. ": add its enum to ENUMS")
      -- `switch` is a word of Swift.
      enums[name] = "`" .. table.concat(values, "`, `") .. "`"
      return name
    end
    return (assert(LEAVES[node.kind] or known[sign_of(node)], where .. ": add its record to ALL, before the one that has it"))
  end
  local parts: mut {string} = {}
  for _, one in ipairs(ALL) do
    if OWN[one.name] ~= nil then
      known[sign_of(one.node)] = OWN[one.name]!
      continue
    end
    local fields, takes, sets: mut {string}, mut {string}, mut {string} = {}, {}, {}
    for i, name in ipairs(names_of(one.node)) do
      local field = one.node.fields![name]!
      local kind = type_of(field, one.name .. "." .. name)
      local first = if field.optional then "nil" elseif kind:sub(1, 1) == "[" then "[]" else FIRST[kind] end
      fields[i] = "    public var " .. name .. ": " .. kind .. (if field.optional then "?" else "" end) .. "\n"
      takes[i] = name .. ": " .. kind .. (if field.optional then "?" else "" end) .. (if first ~= nil then " = " .. first else "" end)
      sets[i] = "self." .. name .. " = " .. name
    end
    known[sign_of(one.node)] = one.name
    parts[#parts + 1] = "  public struct " .. one.name .. ": Codable, Equatable, Sendable {\n" .. table.concat(fields) .. "    public init(" .. table.concat(takes, ", ") .. ") { " .. table.concat(sets, "; ") .. " }\n  }\n"
  end
  local fields: mut {string} = {}
  for i, name in ipairs(names_of(MESSAGE)) do
    local field = MESSAGE.fields![name]!
    fields[i] = "  public var " .. name .. ": " .. type_of(field, "Message." .. name) .. (if field.optional then "?" else "" end) .. "\n"
  end
  local named: mut {string} = {}
  for name, _ in pairs(enums) do
    named[#named + 1] = name
  end
  table.sort(named)
  for _, name in ipairs(named) do
    parts[#parts + 1] = "  public enum " .. name .. ": String, Codable, Sendable { case " .. enums[name]! .. " }\n"
  end
  return "// static/home/tests/swift.tl makes this file from static/home/lib/host.tl, which says what each part means.\n\npublic struct Message: Decodable, Sendable {\n" .. table.concat(fields) .. "\n" .. table.concat(parts) .. "}"
end

--- Returns the kinds of the messages.
function Swift.kinds(): {string}
  local out: mut {string} = {}
  for i, one in ipairs(assert(MESSAGE.fields!["kind"]!.values)) do
    out[i] = tostring(one)
  end
  return out
end

return Swift
