import Foundation

/// A heading in a text, which goes from `at` to before `from`, and its section, which goes from there to before `to`. All positions are in UTF-16 units.
public struct Section: Decodable, Sendable, Equatable {
  public var at: Int, from: Int, to: Int, closed: Bool
  public init(at: Int, from: Int, to: Int, closed: Bool) { self.at = at; self.from = from; self.to = to; self.closed = closed }
  /// Whether the section is closed and has the position `n` in it.
  public func hides(_ n: Int) -> Bool { closed && n > from && n <= to }
}

extension [Section] {
  /// The parts of the text that the closed sections hide, in order. A section inside a closed one is not listed.
  public var hidden: [Section] {
    var past = 0
    return filter { one in let its = one.closed && one.at >= past && one.to > one.from; if its { past = one.to }; return its }
  }
  /// Returns the sections after `now` units replaced the part `range` of the text, until the program sends the next ones. What was hidden stays hidden,
  /// unless the change replaced all of it.
  public func moved(_ range: NSRange, _ now: Int) -> [Section] {
    let from = range.location, past = NSMaxRange(range), to = { (at: Int) in at >= past ? at + now - range.length : Swift.min(at, from) }
    return filter { $0.from >= past || $0.from < from || $0.to > past }.map { Section(at: to($0.at), from: to($0.from), to: to($0.to), closed: $0.closed) }
  }
}
