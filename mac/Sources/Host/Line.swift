/// A piece of a line, such as the status of a window, with the address of its link.
public struct Piece: Equatable {
  public var text: String, link: String?, open: String?
  public init(text: String, link: String? = nil, open: String? = nil) { self.text = text; self.link = link; self.open = open }
}

/// Reads the HTML of one line, as the window program writes it (`Shown.line`): words and links. Other elements only give their words.
public func pieces(_ html: String) -> [Piece] {
  func walk(_ node: Node, _ link: Node?) -> [Piece] {
    node.name.isEmpty ? [Piece(text: node.text, link: link?["href"], open: link?["data-open"])] : node.kids.flatMap { walk($0, node.name == "a" ? node : link) }
  }
  return tree(html).flatMap { walk($0, nil) }
}
