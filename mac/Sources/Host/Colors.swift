import Foundation

/// The syntax colors of a text: sorted ranges that do not overlap, each with the name of its color. The windows look them up while they draw, so a text
/// with many colors costs only what is in sight.
public struct Colors {
  public private(set) var from: [Int] = [], to: [Int] = [], kind: [String] = []
  public init() {}
  /// Reads the message `colors`: for each color the distance from the start of the last range, then the length.
  public init(_ colors: [String: [Int]]) {
    var all: [(Int, Int, String)] = []
    for (kind, places) in colors {
      var at = 0
      for n in stride(from: 0, to: places.count - 1, by: 2) { at += places[n]; all.append((at, at + places[n + 1], kind)) }
    }
    all.sort { $0.0 < $1.0 }
    from = all.map(\.0); to = all.map(\.1); kind = all.map(\.2)
  }
  /// Gives sorted ranges that do not overlap the same color.
  public init(_ ranges: [NSRange], kind: String) { from = ranges.map(\.location); to = ranges.map { NSMaxRange($0) }; self.kind = ranges.map { _ in kind } }
  public var isEmpty: Bool { from.isEmpty }
  /// Returns the number of the first range that ends after `at`.
  public func first(after at: Int) -> Int {
    var low = 0, high = to.count
    while low < high { let mid = (low + high) / 2; if to[mid] <= at { low = mid + 1 } else { high = mid } }
    return low
  }
  /// Returns the color at `at`, and the position up to which it is the same.
  public func color(at: Int) -> (kind: String?, end: Int) {
    let n = first(after: at)
    if n == from.count { return (nil, .max) }
    return from[n] <= at ? (kind[n], to[n]) : (nil, from[n])
  }
  /// Moves the ranges after a change of the text: `was` units at `at` became `now` units.
  public mutating func edited(at: Int, was: Int, now: Int) {
    for n in first(after: at)..<from.count { (from[n], to[n]) = moved((from[n], to[n]), at: at, was: was, now: now) }
  }
}

/// Returns where a range of a text is after `was` units at `at` became `now` units.
public func moved(_ range: (Int, Int), at: Int, was: Int, now: Int) -> (Int, Int) {
  func place(_ n: Int, end: Bool) -> Int { n <= at && !(n == at && !end && was == 0) ? n : n >= at + was ? n + now - was : at + (end ? 0 : now) }
  let from = place(range.0, end: false)
  return (from, max(from, place(range.1, end: true)))
}
