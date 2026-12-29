/// An open comment on words of a window (`Remark` in static/home/lib/host.tl).
public typealias Remark = Message.Remark

extension Message.Remark {
  /// Moves the words behind a change of the text, as those of a mark.
  public mutating func edited(at: Int, was: Int, now: Int) { on.edited(at: at, was: was, now: now) }
}
