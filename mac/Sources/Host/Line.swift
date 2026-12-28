import Foundation

/// A piece of a line, such as the status of a window, with the address of its link.
public struct Piece: Equatable {
  public var text: String, link: String?, open: String?
  public init(text: String, link: String? = nil, open: String? = nil) { self.text = text; self.link = link; self.open = open }
}

/// Reads the HTML of one line, as the window program writes it (`Shown.line`): words, links and entities. Other elements only give their words.
public func pieces(_ html: String) -> [Piece] {
  var out: [Piece] = [], link: String?, open: String?
  func plain(_ text: Substring) -> String {
    guard text.contains("&") else { return String(text) }
    var all = String(text)
    for (name, sign) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&nbsp;", "\u{a0}"), ("&amp;", "&")] { all = all.replacingOccurrences(of: name, with: sign) }
    return all
  }
  func value(_ name: String, _ element: Substring) -> String? {
    guard let start = element.range(of: " \(name)=\"")?.upperBound, let end = element[start...].firstIndex(of: "\"") else { return nil }
    return plain(element[start..<end])
  }
  var rest = html[...]
  while !rest.isEmpty {
    let start = rest.firstIndex(of: "<") ?? rest.endIndex
    if start > rest.startIndex { out.append(Piece(text: plain(rest[..<start]), link: link, open: open)) }
    guard start < rest.endIndex, let end = rest[start...].firstIndex(of: ">") else { break }
    let element = rest[start..<end]
    if element.hasPrefix("<a ") { link = value("href", element); open = value("data-open", element) } else if element.hasPrefix("</a") { link = nil; open = nil }
    rest = rest[rest.index(after: end)...]
  }
  return out
}

/// Returns the link of Markdown, `[words](address)`, that contains the position `at` of `text`, with the range of all of it.
public func link(in text: NSString, at: Int) -> (address: String, range: NSRange)? {
  guard at < text.length else { return nil }
  let line = text.lineRange(for: NSRange(location: at, length: 0))
  return links(in: text, line).first { NSLocationInRange(at, $0.range) }
}
private let LINK = try! NSRegularExpression(pattern: #"!?\[(?:[^\[\]\n\\]|\\.)*\]\((<[^>\n]*>|(?:[^\s()\\]|\\.|\([^\s()]*\))*)(?:\s+"[^"\n]*")?\)"#)
/// Returns all such links in a part of `text`.
public func links(in text: NSString, _ part: NSRange) -> [(address: String, range: NSRange)] {
  LINK.matches(in: text as String, range: part).map { found in
    let to = text.substring(with: found.range(at: 1))
    return (to.hasPrefix("<") ? String(to.dropFirst().dropLast()) : to, found.range)
  }
}
