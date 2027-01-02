import CoreText
import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The letters of a tag that are not in sight: those before the line, while that has a list, or the commands, while nobody uses the tag (`rest` of the message
/// `words` in static/home/lib/host.tl). Then `…` stands for them. The text itself keeps them, so that each position in it stays right.
public struct Hidden: Equatable {
  public var range = NSRange(location: 0, length: 0)
  /// Whether `…` stands for the letters.
  public var sign = false
  public init() {}
  /// The letters before `line`, if the line has a list.
  public init(before line: Int) { range.length = line }
  /// The part `rest` of `text`, if the bar comes after it. Without a bar, all of a tag shows.
  public init(_ rest: NSRange?, of text: NSString) {
    guard let rest, rest.length > 0, NSMaxRange(rest) < text.length, text.range(of: "|", range: NSRange(location: NSMaxRange(rest), length: text.length - NSMaxRange(rest))).length > 0 else { return }
    range = rest; sign = true
  }
  /// Whether a command has letters in sight.
  public func shows(_ word: NSRange) -> Bool { NSIntersectionRange(word, range).length == 0 }
  /// The letters up to the end of `…`: a press on them is for the commands.
  public var head: NSRange { NSRange(location: 0, length: range.location + 1) }
  /// The text as it is in sight.
  public func seen(_ text: NSString) -> String { NSMaxRange(range) > text.length ? text as String : text.replacingCharacters(in: range, with: sign ? "…" : "") }

  /// Gives the layout of a text its glyphs without the hidden ones. Returns their number, or 0 if none of these is hidden.
  public func glyphs(_ manager: NSLayoutManager, _ glyphs: UnsafePointer<CGGlyph>, _ properties: UnsafePointer<NSLayoutManager.GlyphProperty>, _ letters: UnsafePointer<Int>, _ font: CTFont, _ part: NSRange) -> Int {
    guard range.length > 0, (0..<part.length).contains(where: { NSLocationInRange(letters[$0], range) }) else { return 0 }
    var all = (0..<part.length).map { glyphs[$0] }, its = (0..<part.length).map { NSLocationInRange(letters[$0], range) ? .null : properties[$0] }
    if sign, let first = (0..<part.length).first(where: { letters[$0] == range.location }) {
      var dots: [UniChar] = [0x2026], one: [CGGlyph] = [0]
      if CTFontGetGlyphsForCharacters(font, &dots, &one, 1) { all[first] = one[0]; its[first] = [] }
    }
    manager.setGlyphs(all, properties: its, characterIndexes: letters, font: font as Font, forGlyphRange: part)
    return part.length
  }
  #if os(macOS)
  typealias Font = NSFont
  #else
  typealias Font = UIFont
  #endif
}
