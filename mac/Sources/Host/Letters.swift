import Foundation

/// The places of the letters of a rendered text in its source, so that an address means the same in both. The rendered text has the order of the source, so the
/// search for each part begins behind the one before it. Only letters and digits count, because Markdown shows them unchanged.
public struct Letters {
  public let shown: NSString, source: NSString
  /// For each letter that both have: its place in the rendered text, and in the source. Both rise.
  private var here: [Int] = [], there: [Int] = [], bare: [unichar] = []
  private let made: [Paper.Made]

  private static func counts(_ one: unichar) -> Bool { one > 160 || (48...57).contains(one) || (65...90).contains(one) || (97...122).contains(one) }
  private static func space(_ one: unichar) -> Bool { one == 32 || (9...13).contains(one) || one == 160 || one == 0x2028 }
  private static func letters(_ text: NSString, _ range: NSRange? = nil) -> (bare: [unichar], at: [Int]) {
    let range = range ?? NSRange(location: 0, length: text.length)
    var all = [unichar](repeating: 0, count: range.length); text.getCharacters(&all, range: range)
    let at = all.indices.filter { counts(all[$0]) }
    return (at.map { all[$0] }, at.map { $0 + range.location })
  }
  /// Returns the first place of `part` in `all`, not before `from`.
  private static func find(_ part: [unichar], in all: [unichar], from: Int) -> Int? {
    guard let first = part.first, all.count >= part.count + from else { return nil }
    return all.withUnsafeBufferPointer { all in part.withUnsafeBufferPointer { part in
      for at in from...(all.count - part.count) where all[at] == first { var n = 1; while n < part.count && all[at + n] == part[n] { n += 1 }; if n == part.count { return at } }
      return nil
    } }
  }

  public init(_ shown: NSString, known: [Paper.Known], made: [Paper.Made], source: String) {
    self.shown = shown; self.source = source as NSString; self.made = made
    let all = Self.letters(self.source); var from = 0
    for one in known {
      let its = one.full.map { Self.letters($0 as NSString) } ?? Self.letters(shown, one.range)
      guard let found = Self.find(its.bare, in: all.bare, from: from) else { continue }
      from = found + its.bare.count
      // The letters of a full time lie behind those of the short one.
      here += one.full == nil ? its.at : its.at.indices.map { one.range.location + $0 * one.range.length / its.at.count }
      there += all.at[found..<from]; bare += its.bare
    }
  }

  /// Returns the number of the first letter whose place in `all` is not before `at`.
  private func first(_ all: [Int], _ at: Int) -> Int { var low = 0, high = all.count; while low < high { let mid = (low + high) / 2; if all[mid] < at { low = mid + 1 } else { high = mid } }; return low }

  /// Returns the place in the source for a place in the rendered text.
  public func from(_ at: Int) -> Int {
    let n = first(here, at); if n < here.count && here[n] == at { return there[n] }
    let before = n > 0 ? there[n - 1] : -1; guard n < here.count else { return max(before, 0) }
    let after = there[n]
    guard at < shown.length, !Self.space(shown.character(at: at)), after > before + 1 else { return after }
    let found = source.range(of: shown.substring(with: NSRange(location: at, length: 1)), options: .literal, range: NSRange(location: before + 1, length: after - before - 1))
    return found.location == NSNotFound ? after : found.location
  }
  /// Returns the part of the source that a part of the rendered text shows, or nil if it has no letter.
  public func source(_ range: NSRange) -> NSRange? {
    let a = first(here, range.location), b = first(here, NSMaxRange(range)); if a >= b { return nil }
    return NSRange(location: there[a], length: there[b - 1] + 1 - there[a])
  }
  /// Returns where the rendered text shows the letters of a part of the source.
  public func shows(_ part: NSRange) -> NSRange? {
    let a = first(there, part.location), b = first(there, NSMaxRange(part)); if a >= b { return nil }
    return NSRange(location: here[a], length: here[b - 1] + 1 - here[a])
  }
  /// Returns where the rendered text shows `part` of the source, with the signs at both ends. If the part does not have the letters of `text`, returns the
  /// nearest place that has them.
  public func find(_ part: NSRange?, _ text: String = "") -> NSRange? {
    let wanted = Self.letters(text as NSString).bare
    if let part, let range = shows(part) {
      let whole = marks(range, part)
      if wanted.isEmpty || Self.letters(words(whole) as NSString).bare == wanted { return whole }
    }
    if wanted.isEmpty { return nil }
    let near = part.map { first(there, $0.location) } ?? 0
    var best: Int?, from = 0
    while let at = Self.find(wanted, in: bare, from: from) { if best == nil || abs(at - near) < abs(best! - near) { best = at } else { break }; from = at + 1 }
    return best.map { NSRange(location: here[$0], length: here[$0 + wanted.count - 1] + 1 - here[$0]) }
  }
  /// Extends `range` over the signs at both ends that `part` of the source has too.
  private func marks(_ range: NSRange, _ part: NSRange) -> NSRange {
    var from = range.location, to = NSMaxRange(range); let a = first(there, part.location), b = first(there, NSMaxRange(part)) - 1
    func walk(_ step: Int, _ start: Int, _ rest: [unichar], _ found: (Int) -> Void) {
      var at = start, rest = rest[...]
      while !rest.isEmpty && at >= 0 && at < shown.length {
        if let own = own(at) { at = step > 0 ? NSMaxRange(own) : own.location - 1; continue }
        let sign = shown.character(at: at)
        if !Self.space(sign) { guard !Self.counts(sign), let n = rest.firstIndex(of: sign) else { return }; rest = rest[(n + 1)...]; found(at) }
        at += step
      }
    }
    func signs(_ from: Int, _ to: Int) -> [unichar] { from < to ? (from..<to).map { source.character(at: $0) } : [] }
    walk(1, to, signs(there[b] + 1, NSMaxRange(part))) { to = $0 + 1 }
    walk(-1, from - 1, signs(part.location, there[a]).reversed()) { from = $0 }
    return NSRange(location: from, length: to - from)
  }
  /// Returns the part that is not from the source at a place, such as the sign of a list.
  private func own(_ at: Int) -> NSRange? {
    var low = 0, high = made.count; while low < high { let mid = (low + high) / 2; if NSMaxRange(made[mid].range) <= at { low = mid + 1 } else { high = mid } }
    return low < made.count && made[low].range.location <= at ? made[low].range : nil
  }
  /// Returns the words of a part of the rendered text, as a copy has them.
  public func words(_ range: NSRange) -> String {
    var out = "", at = range.location; let end = NSMaxRange(range)
    for one in made where NSIntersectionRange(one.range, range).length > 0 {
      if one.range.location > at { out += shown.substring(with: NSRange(location: at, length: one.range.location - at)) }
      out += one.copy; at = NSMaxRange(one.range)
    }
    return (at < end ? out + shown.substring(with: NSRange(location: at, length: end - at)) : out).replacingOccurrences(of: "\u{2028}", with: "\n")
  }
}

/// Returns the only part of `old` that differs from `text`, and the words that `text` has in its place.
public func difference(_ old: NSString, _ text: String) -> (range: NSRange, words: String) {
  let new = text as NSString
  var a = [unichar](repeating: 0, count: old.length), b = [unichar](repeating: 0, count: new.length)
  old.getCharacters(&a, range: NSRange(location: 0, length: a.count)); new.getCharacters(&b, range: NSRange(location: 0, length: b.count))
  var from = 0, end = 0; let most = min(a.count, b.count)
  while from < most && a[from] == b[from] { from += 1 }
  while end < most - from && a[a.count - 1 - end] == b[b.count - 1 - end] { end += 1 }
  // Half of a surrogate pair is no text.
  if from > 0 && UTF16.isLeadSurrogate(a[from - 1]) { from -= 1 }
  if end > 0 && UTF16.isTrailSurrogate(a[a.count - end]) { end -= 1 }
  return (NSRange(location: from, length: a.count - from - end), new.substring(with: NSRange(location: from, length: b.count - from - end)))
}
