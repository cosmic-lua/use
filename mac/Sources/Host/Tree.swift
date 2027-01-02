import Foundation

/// An element of the HTML that the window program writes for a rendered text, or a text, which has no name. Only this file knows HTML.
public struct Node: Equatable, Sendable {
  public var name = "", text = "", values: [String: String] = [:], kids: [Node] = []
  /// The place of a text or an image in all text of the element at the top that has it. An image is one letter there.
  public var at = 0
  public init(_ name: String = "", text: String = "", values: [String: String] = [:], kids: [Node] = [], at: Int = 0) { self.name = name; self.text = text; self.values = values; self.kids = kids; self.at = at }
  public subscript(_ value: String) -> String? { values[value] }
  /// Whether the element has the class `kind`.
  public func has(_ kind: String) -> Bool { values["class"]?.split(separator: " ").contains(Substring(kind)) == true }
  /// The words in the element.
  public var words: String { name.isEmpty ? text : kids.map(\.words).joined() }
  /// The kids without the space between them.
  var elements: [Node] { kids.filter { !$0.name.isEmpty || !$0.text.allSatisfy(\.isWhitespace) } }
  /// Whether each fold in this element, in the order of their numbers, is open at first.
  public var folds: [Bool] { (name == "details" ? [self["data-at"] == "open"] : []) + kids.flatMap(\.folds) }
  /// The number of elements with the name `name` in this one, with itself.
  public func count(_ name: String) -> Int { kids.reduce(self.name == name ? 1 : 0) { $0 + $1.count(name) } }

  /// Writes the element as XML. `more` gives the attributes for a class, because an image outside of a page has no style.
  public func xml(_ more: (String) -> [String: String]) -> String {
    func safe(_ text: String) -> String { text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;") }
    if name.isEmpty { return safe(text) }
    let all = (values["class"] ?? "").split(separator: " ").reduce(values) { $0.merging(more(String($1))) { mine, _ in mine } }
    return "<\(name)\(all.sorted { $0.key < $1.key }.map { " \($0.key)=\"\(safe($0.value))\"" }.joined())>\(kids.map { $0.xml(more) }.joined())</\(name)>"
  }
}

private let EMPTY: Set = ["br", "hr", "img", "input"]
private let NAMES = ["lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{a0}", "amp": "&"]
/// An escape of HTML. Swift reads an expression each time that it comes to it, so this one stands here.
nonisolated(unsafe) private let ESCAPE = /&(?:#(\d+)|#[xX]([0-9a-fA-F]+)|(\w+));/
/// Returns `text` without the escapes of HTML.
private func plain(_ text: String) -> String {
  guard text.utf8.contains(38) else { return text }
  return text.replacing(ESCAPE) { found in
    if let name = found.3 { return NAMES[String(name)] ?? String(found.0) }
    let code = found.1.flatMap { UInt32($0) } ?? found.2.flatMap { UInt32($0, radix: 16) }
    return code.flatMap(UnicodeScalar.init).map { String($0) } ?? String(found.0)
  }
}

/// Reads HTML as the window program writes it.
public func tree(_ html: String) -> [Node] {
  let all = Array(html.utf8), end = all.count
  var at = 0, open = [Node()], units = 0
  func string(_ from: Int, _ to: Int) -> String { String(decoding: all[from..<to], as: UTF8.self) }
  func space(_ one: UInt8) -> Bool { one == 32 || (9...13).contains(one) }
  func close() { let one = open.removeLast(); open[open.count - 1].kids.append(one) }
  while at < end {
    let from = at
    if all[at] != 60 || at + 1 == end || space(all[at + 1]) {
      at += 1; while at < end && all[at] != 60 { at += 1 }
      let text = plain(string(from, at)); open[open.count - 1].kids.append(Node(text: text, at: units)); units += text.utf16.count; continue
    }
    at += 1; let ends = all[at] == 47, other = all[at] == 33 || all[at] == 63
    if ends { at += 1 }
    let first = at; while at < end && all[at] != 62 && all[at] != 47 && !space(all[at]) { at += 1 }
    let name = string(first, at)
    if ends || other {
      while at < end && all[at] != 62 { at += 1 }
      at += 1
      if ends, let place = open.lastIndex(where: { $0.name == name }), place > 0 { while open.count > place { close() } }
      continue
    }
    var values: [String: String] = [:], whole = false
    while at < end && all[at] != 62 {
      if space(all[at]) { at += 1; continue }
      if all[at] == 47 { whole = true; at += 1; continue }
      whole = false
      let start = at; while at < end && all[at] != 61 && all[at] != 62 && all[at] != 47 && !space(all[at]) { at += 1 }
      let key = string(start, at)
      guard at < end, all[at] == 61 else { values[key] = ""; continue }
      at += 1; let quote = at < end && (all[at] == 34 || all[at] == 39) ? all[at] : 0
      if quote != 0 { at += 1 }
      let begin = at; while at < end && (quote != 0 ? all[at] != quote : all[at] != 62 && !space(all[at])) { at += 1 }
      values[key] = plain(string(begin, at)); if quote != 0 && at < end { at += 1 }
    }
    if open.count == 1 { units = 0 }
    at += 1; open.append(Node(name, values: values, at: name == "img" ? units : 0)); if name == "img" { units += 1 }; if whole || EMPTY.contains(name) { close() }
  }
  while open.count > 1 { close() }
  return open[0].kids
}
