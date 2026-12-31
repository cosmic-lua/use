import Foundation

/// The rendered text of a window: its blocks as the program sent them, each with its element, and the length of the source before the first one
/// (`Host.Block` in static/home/lib/host.tl).
public struct Rendered {
  public private(set) var blocks: [Message.Block] = [], nodes: [Node] = [], ahead = 0
  /// Makes one from HTML whose words have no places.
  public init(_ html: String = "") { nodes = tree(html).filter { !$0.name.isEmpty || !$0.text.allSatisfy(\.isWhitespace) }; blocks = nodes.map { _ in Message.Block(html: "", places: [], size: 0) } }
  /// Puts `new` in the place of `gone` blocks from the number `from` on, or of all.
  public mutating func take(_ new: [Message.Block], from first: Int = 1, gone: Int? = nil, ahead: Int = 0) {
    let from = min(max(first - 1, 0), blocks.count), past = min(from + max(gone ?? blocks.count, 0), blocks.count)
    blocks.replaceSubrange(from..<past, with: new); nodes.replaceSubrange(from..<past, with: new.map { tree($0.html).first { !$0.name.isEmpty } ?? Node() }); self.ahead = ahead
  }
}
