/// An open comment on words of a window (`Remark` in static/home/lib/host.tl).
public struct Remark: Decodable, Sendable {
  public struct Said: Decodable, Sendable, Equatable { public var at: String, by: String?, text: String, html: String }
  public var id: String, on: Mark.Spot, says: [Said], pale: Bool?, folded: Bool?
  /// Whether another closed it while the person types an answer.
  public var closed: Bool?
  /// Moves the words behind a change of the text, as those of a mark.
  public mutating func edited(at: Int, was: Int, now: Int) { on.edited(at: at, was: was, now: now) }
}
