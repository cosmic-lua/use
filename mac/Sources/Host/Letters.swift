import Foundation

/// The places of the shown words of a rendered text in its source, so that an address means the same in both. The program sends them (`Host.Places` in
/// static/home/lib/host.tl).
public struct Letters {
  public let shown: NSString
  /// Words that both have: their place and length in the rendered text, and in the source. If the lengths differ, as for a time or an image, the words stand as a
  /// whole for their source. All places rise.
  private struct Run {
    let at: Int, long: Int, from: Int, taken: Int
    var end: Int { at + long }
    var past: Int { from + taken }
    var whole: Bool { long != taken }
  }
  private var runs: [Run] = [], made: [Paper.Made] = []
  /// The pictures, each with the number of its element and its place there.
  private var pictures: [[Int]: NSRange] = [:]

  /// `papers` has the look of each block of `rendered`.
  public init(_ shown: NSString, _ papers: [Paper], _ rendered: Rendered) {
    self.shown = shown; var start = 0, base = rendered.ahead
    for (n, paper) in papers.enumerated() {
      defer { start += paper.text.length }
      made += paper.made.map { Paper.Made(range: NSRange(location: $0.range.location + start, length: $0.range.length), copy: $0.copy) }
      guard n < rendered.blocks.count else { continue }
      let its = rendered.blocks[n].places; var all: [(at: Int, from: Int, long: Int, whole: Int)] = [], at = 0, from = base; base += rendered.blocks[n].size
      for k in stride(from: 0, to: its.count - 3, by: 4) {
        at += its[k]; from += its[k + 1]; let long = its[k + 2], whole = its[k + 3]
        all.append((at, from, long, whole)); if whole > 0 { pictures[[n, at]] = NSRange(location: from, length: whole) }
        at += long; from += whole > 0 ? whole : long
      }
      var first = 0
      for one in paper.known where one.long > 0 && one.range.length > 0 {
        while first < all.count, all[first].at + all[first].long <= one.at { first += 1 }
        for run in all[first...] {
          let from = max(run.at, one.at), to = min(run.at + run.long, one.at + one.long), here = one.range.location + start; if from >= to { break }
          if run.whole > 0 { if one.long == one.range.length { runs.append(Run(at: here + from - one.at, long: to - from, from: run.from, taken: run.whole)) } }
          else if one.long == one.range.length { runs.append(Run(at: here + from - one.at, long: to - from, from: run.from + from - run.at, taken: to - from)) }
          else { runs.append(Run(at: here, long: one.range.length, from: run.from + from - run.at, taken: to - from)); break }
        }
      }
    }
  }

  /// Returns the number of the first run for which `past` is true. It is then true for all behind it.
  private func first(_ past: (Run) -> Bool) -> Int { var low = 0, high = runs.count; while low < high { let mid = (low + high) / 2; if past(runs[mid]) { high = mid } else { low = mid + 1 } }; return low }

  /// Returns the place in the source for a place in the rendered text.
  public func from(_ at: Int) -> Int {
    let n = first { $0.end > at }, before = n > 0 ? runs[n - 1] : nil
    if n < runs.count, runs[n].at <= at { return runs[n].from + (runs[n].whole ? 0 : at - runs[n].at) }
    // Behind the last words of a paragraph, their end is meant, and not the next paragraph.
    if let before, n == runs.count || shown.rangeOfCharacter(from: .newlines, range: NSRange(location: before.end, length: min(at, shown.length) - before.end)).location == NSNotFound { return before.past }
    return n < runs.count ? runs[n].from : 0
  }
  /// Returns the part of the source that a part of the rendered text shows, or nil if nothing of it is from the source.
  public func source(_ range: NSRange) -> NSRange? {
    let a = first { $0.end > range.location }, b = first { $0.at >= NSMaxRange(range) } - 1; if a > b { return nil }
    let one = runs[a], last = runs[b], from = one.from + (one.whole ? 0 : max(range.location - one.at, 0))
    return NSRange(location: from, length: last.from + (last.whole ? last.taken : min(NSMaxRange(range) - last.at, last.long)) - from)
  }
  /// Returns where the rendered text shows a part of the source.
  public func shows(_ part: NSRange) -> NSRange? {
    let a = first { $0.past > part.location }, b = first { $0.from >= NSMaxRange(part) } - 1; if a > b { return nil }
    let one = runs[a], last = runs[b], from = one.at + (one.whole ? 0 : max(part.location - one.from, 0))
    return NSRange(location: from, length: last.at + (last.whole ? last.long : min(NSMaxRange(part) - last.from, last.taken)) - from)
  }
  /// Returns the part of the source for the picture at the place `at` of an element (`Node.at`).
  public func picture(_ element: Int, _ at: Int) -> NSRange? { pictures[[element, at]] }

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
