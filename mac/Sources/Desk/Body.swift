import AppKit
import Host

/// The source of a text, with its syntax colors.
final class Body: Reader {
  var colors = Colors() { didSet { needsDisplay = true } }
  /// The distance of the tab stops, in letters. The program finds it, so that columns line up (`Lines.tab` in static/home/lib/lines.tl).
  var tab = 8 {
    didSet {
      if tab == oldValue { return }
      textStorage!.addAttribute(.paragraphStyle, value: stops, range: NSRange(location: 0, length: content.length)); typingAttributes = attributes
    }
  }
  private var stops: NSParagraphStyle {
    let one = NSMutableParagraphStyle(); one.tabStops = []; one.defaultTabInterval = CGFloat(tab) * ("0" as NSString).size(withAttributes: [.font: look.mono]).width; return one
  }
  override var attributes: [NSAttributedString.Key: Any] { super.attributes.merging([.paragraphStyle: stops]) { $1 } }

  /// The headings of the text and their sections, and those of them that are closed. All positions stay those of the whole text: a closed section only takes no space.
  private(set) var sections: [Section] = [], parts: [Section] = []
  /// Takes the sections, and shows the open ones.
  func outline(_ new: [Section]) {
    sections = new; let was = parts; parts = content.contains("\r") ? [] : new.hidden; sign(); if was == parts { return }
    let at = selectedRange(); if at.length == 0, let one = parts.first(where: { $0.hides(at.location) }) { setSelectedRange(NSRange(location: one.from, length: 0)) }
    let manager = layoutManager!, all = NSRange(location: 0, length: content.length)
    manager.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil); manager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
    sizeToFit(); needsDisplay = true
  }
  /// Finds the letters where the signs stand.
  func sign() {
    signs = content.contains("\r") ? [] : sections.filter { one in one.to > one.from && one.from <= content.length && one.from > one.at && !parts.contains { one.at >= $0.from && one.at < $0.to } }.map { one in
      // The sign of a heading with a line below it is at its words.
      let line = content.range(of: "\n", options: .backwards, range: NSRange(location: one.at, length: one.from - one.at - 1)).location
      return Sign(at: one.at, after: (line == NSNotFound || line == one.at ? one.from : line) - 1, closed: one.closed)
    }
  }
  /// Returns the hidden lines that have a letter of `range`: those from after the heading to the line break at the end of the section.
  private func gone(_ range: NSRange) -> [NSRange] { parts.compactMap { let its = NSRange(location: $0.from + 1, length: $0.to - $0.from); return NSIntersectionRange(its, range).length > 0 ? its : nil } }
  override var folded: Bool { !parts.isEmpty }
  override func hides(_ range: NSRange) -> Bool { !parts.isEmpty && gone(range).contains { NSLocationInRange(range.location, $0) } }
  // The letters of a closed section are not drawn. Its line breaks stay, and `hides` gives its lines no height.
  @objc(layoutManager:shouldGenerateGlyphs:properties:characterIndexes:font:forGlyphRange:)
  func layoutManager(_ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>, properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>, font: NSFont, forGlyphRange range: NSRange) -> Int {
    if parts.isEmpty || range.length == 0 { return 0 }
    let first = characterIndexes[0], gone = gone(NSRange(location: first, length: characterIndexes[range.length - 1] - first + 1)); if gone.isEmpty { return 0 }
    var its = Array(UnsafeBufferPointer(start: properties, count: range.length))
    for n in its.indices where content.character(at: characterIndexes[n]) != 10 && gone.contains(where: { NSLocationInRange(characterIndexes[n], $0) }) { its[n] = .null }
    manager.setGlyphs(glyphs, properties: its, characterIndexes: characterIndexes, font: font, forGlyphRange: range); return range.length
  }
  private var cursor = 0, editing = false
  // The cursor jumps over a closed section, but not in the middle of an edit: the program opens a section that the edit reaches.
  override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
    var ranges = ranges
    if ranges.count == 1, case let at = ranges[0].rangeValue, at.length == 0 {
      if !editing, !hasMarkedText(), let one = parts.first(where: { $0.hides(at.location) }) { ranges = [NSValue(range: NSRange(location: at.location > cursor && one.to < content.length ? one.to + 1 : one.from, length: 0))] }
      cursor = ranges[0].rangeValue.location
    }
    super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
  }

  override func changes(_ range: NSRange, _ length: Int) {
    if !sections.isEmpty {
      sections = sections.moved(range, length); parts = parts.moved(range, length)
      let move = { (at: Int) in at < NSMaxRange(range) ? at : at + length - range.length }
      signs = signs.compactMap { NSLocationInRange($0.after, range) || $0.after >= content.length ? nil : Sign(at: move($0.at), after: move($0.after), closed: $0.closed) }
    }
    super.changes(range, length); owner?.shift(range, length); owner?.ink.edited(at: range.location, was: range.length, now: length); owner?.remarks.edited(at: range.location, was: range.length, now: length)
    if !colors.isEmpty { colors.edited(at: range.location, was: range.length, now: length) }
  }
  override func shouldChangeText(in range: NSRange, replacementString text: String?) -> Bool { editing = true; return super.shouldChangeText(in: range, replacementString: text) }
  override func keyDown(with event: NSEvent) { owner?.keyed(); super.keyDown(with: event) }
  override func unmarkText() { super.unmarkText(); owner?.composed() }
  override func resignFirstResponder() -> Bool { let did = super.resignFirstResponder(); if did { owner?.left() }; return did }
  override func doCommand(by selector: Selector) {
    guard let owner, owner.state.console else { return super.doCommand(by: selector) }
    switch selector {
    case #selector(insertNewline(_:)), #selector(insertNewlineIgnoringFieldEditor(_:)), #selector(insertLineBreak(_:)): owner.enters()
    // Above the last line there is nothing to complete.
    case #selector(insertTab(_:)): if owner.isLast(selectedRange().location) { owner.complete("next") }
    case #selector(insertBacktab(_:)): if owner.completes { owner.complete("last") }
    case #selector(cancelOperation(_:)) where owner.completes: owner.complete("back")
    default: super.doCommand(by: selector)
    }
  }
  override func paste(_ sender: Any?) {
    // The lines that end in pasted text run, if it goes to the last line.
    guard let owner, owner.state.console, let text = pasted else { return super.paste(sender) }
    pastes(); pastes(text, owner)
  }
  func pastes(_ text: String, _ owner: WindowView) {
    if owner.isLast(NSMaxRange(selectedRange())) { owner.ends = text.utf8.count { $0 == 10 } }
    insertText(text, replacementRange: selectedRange()); owner.ends = 0
  }
  override func didChangeText() { super.didChangeText(); editing = false; owner?.typed() }

  // The colors of the text in sight are looked up while it is drawn.
  override func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any], forDrawingToScreen: Bool, atCharacterIndex at: Int, effectiveRange: NSRangePointer?) -> [NSAttributedString.Key: Any]? {
    let (kind, end) = colors.color(at: at)
    if let effectiveRange { effectiveRange.pointee = NSRange(location: at, length: max(min(NSMaxRange(effectiveRange.pointee), end) - at, 1)) }
    return kind.map { attributes.merging([.foregroundColor: look.color(of: $0)]) { $1 } } ?? attributes
  }

  // The window takes files that are dropped (WindowView).
  override var acceptableDragTypes: [NSPasteboard.PasteboardType] { isEditable ? [.string] : [] }
}
