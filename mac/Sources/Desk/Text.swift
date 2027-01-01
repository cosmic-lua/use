import AppKit
import Host

/// A text view with one font, whose lines all have the same height. It uses TextKit 1, because it draws colors by position faster than TextKit 2 (a text of
/// 1 MiB, measured on an M4: 11 ms against 17 ms for each letter), and because the height of a text is exact.
class Text: NSTextView, NSLayoutManagerDelegate {
  private let storage = NSTextStorage()
  var look: Look { didSet { dressed() } }
  var lineHeight: CGFloat { look.high }
  var baseFont: NSFont { look.mono }
  /// The place of the baseline in a line.
  var base: CGFloat { ((lineHeight - baseFont.ascender + baseFont.descender) / 2 + baseFont.ascender).rounded() }

  init(look: Look) {
    self.look = look
    let manager = Manager(), container = NSTextContainer(size: NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
    container.widthTracksTextView = true; container.lineFragmentPadding = 0
    manager.addTextContainer(container); storage.addLayoutManager(manager)
    super.init(frame: .zero, textContainer: container)
    manager.delegate = self; manager.usesFontLeading = false
    isRichText = false; importsGraphics = false; usesFontPanel = false; usesFindBar = false; drawsBackground = false
    isAutomaticQuoteSubstitutionEnabled = false; isAutomaticDashSubstitutionEnabled = false; isAutomaticTextReplacementEnabled = false; isAutomaticSpellingCorrectionEnabled = false
    isContinuousSpellCheckingEnabled = false; isGrammarCheckingEnabled = false; isAutomaticLinkDetectionEnabled = false; isAutomaticDataDetectionEnabled = false; isAutomaticTextCompletionEnabled = false
    inlinePredictionType = .no; smartInsertDeleteEnabled = false
    minSize = .zero; maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude); isVerticallyResizable = true; isHorizontallyResizable = false
    dressed()
  }
  override init(frame: NSRect, textContainer: NSTextContainer?) { fatalError("use init(look:)") }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }

  var attributes: [NSAttributedString.Key: Any] { [.font: look.mono, .foregroundColor: look.text] }
  func dressed() {
    font = look.mono; textColor = look.text; insertionPointColor = look.text; typingAttributes = attributes
    selectedTextAttributes = [.backgroundColor: look.pick]
    storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
    needsDisplay = true
  }

  /// The keys that cut and paste while the button is down.
  var chord: Chord? { didSet { oldValue?.stop() } }
  /// Lets AppKit select by a drag from `event`. Returns whether a key of the chord ended the drag.
  final func drags(_ event: NSEvent, _ page: Page?) -> Bool {
    let chord = Chord(self, page); self.chord = chord
    super.mouseDown(with: event); return chord.ended()
  }
  /// A drag moves the selected text. Option then means a copy of it, and no cut.
  override func dragSelection(with event: NSEvent, offset: NSSize, slideBack: Bool) -> Bool { chord = nil; return super.dragSelection(with: event, offset: offset, slideBack: slideBack) }
  /// Cuts or pastes for a key of a chord. A rendered text cannot change, so there Option copies and Cmd does nothing.
  func does(_ key: NSEvent.ModifierFlags) {
    if key == .option { if isEditable { cut(nil) } else { copy(nil) }; return }
    guard isEditable else { return }
    let from = selectedRange().location; paste(nil)
    let past = NSMaxRange(selectedRange()); if past > from { setSelectedRange(NSRange(location: from, length: past - from)) }
  }
  /// The page that shows this text.
  private var home: Page? { var at = superview; while let one = at { if let page = one as? Page { return page }; at = one.superview }; return nil }
  /// Does `act`. If it copied something, the history of the clipboard keeps that.
  func copies(_ act: () -> Void) { let was = NSPasteboard.general.changeCount; act(); if NSPasteboard.general.changeCount != was { home?.kept("copy") } }
  /// The history keeps what is pasted.
  func pastes() { home?.kept("paste") }
  override func copy(_ sender: Any?) { copies { super.copy(sender) } }
  override func cut(_ sender: Any?) { copies { super.cut(sender) } }

  /// The text. A position in it is a number of UTF-16 units, as in the messages.
  var content: NSString { storage.mutableString }

  /// Sets the text, and replaces only the part that differs. So the selection and the colors stay with their words, and only that part is laid out again.
  func put(_ text: String) {
    if content.isEqual(to: text) { return }
    let (range, words) = difference(content, text); replace(range, with: words)
  }
  /// Replaces a part of the text for the program. The cursor stays before the same words, and at the end of the text if it was there.
  func replace(_ range: NSRange, with text: String) { replace(range, with: NSAttributedString(string: text, attributes: attributes)) }
  final func replace(_ range: NSRange, with text: NSAttributedString) {
    let was = selectedRange(), last = was.length == 0 && was.location == storage.length, now = text.length
    changes(range, now)
    storage.replaceCharacters(in: range, with: text)
    // At an insertion, the cursor and the start of a selection move behind the new words, and the end of a selection stays before them.
    let place = { (n: Int, end: Bool) in n < range.location || end && n == range.location ? n : n >= NSMaxRange(range) ? n + now - range.length : min(n, range.location + now) }
    let from = last ? storage.length : place(was.location, false)
    setSelectedRange(NSRange(location: from, length: was.length == 0 ? 0 : max(place(NSMaxRange(was), true) - from, 0)))
    needsDisplay = true
  }
  /// Is called before `length` units replace the part `range` of the text.
  func changes(_ range: NSRange, _ length: Int) {
    if !rooms.isEmpty { rooms = Dictionary(rooms.map { ($0.key < range.location ? $0.key : max($0.key + length - range.length, 0), $0.value) }) { $0 + $1 } }
  }
  override func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool {
    let may = super.shouldChangeText(in: range, replacementString: replacementString)
    if may, let replacementString { changes(range, (replacementString as NSString).length) }
    return may
  }

  func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>, lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>, in container: NSTextContainer, forGlyphRange: NSRange) -> Bool {
    var room: CGFloat = 0
    if folded || !rooms.isEmpty {
      let line = manager.characterRange(forGlyphRange: forGlyphRange, actualGlyphRange: nil)
      if hides(line) { rect.pointee.size.height = 0; used.pointee.size.height = 0; baselineOffset.pointee = 0; return true }
      room = rooms.first { NSLocationInRange($0.key, line) }?.value ?? 0
    }
    rect.pointee.size.height = lineHeight + room; used.pointee.size.height = lineHeight
    baselineOffset.pointee = pixel(rect.pointee.minY + base) - rect.pointee.minY
    return true
  }
  /// Moves a baseline to a whole pixel, as the browser does, because the height of a line need not be whole.
  func pixel(_ y: CGFloat) -> CGFloat { let scale = window?.backingScaleFactor ?? 1; return (y * scale).rounded() / scale }
  /// Whether the text has lines without a height, and whether the line `range` is one.
  var folded: Bool { false }
  func hides(_ range: NSRange) -> Bool { false }
  /// The free space below lines of the text, by the position of the last letter of each, and below the whole text.
  private(set) var rooms: [Int: CGFloat] = [:], foot: CGFloat = 0
  /// Makes free space, which the text itself does not know.
  func make(rooms new: [Int: CGFloat], foot: CGFloat) {
    let other = Set(rooms.keys).union(new.keys).filter { rooms[$0] != new[$0] && $0 < storage.length }; if other.isEmpty && foot == self.foot { return }
    rooms = new; self.foot = foot; other.forEach { layoutManager!.invalidateLayout(forCharacterRange: content.paragraphRange(for: NSRange(location: $0, length: 0)), actualCharacterRange: nil) }
    sizeToFit(); needsDisplay = true
  }
  override func setConstrainedFrameSize(_ size: NSSize) { super.setConstrainedFrameSize(NSSize(width: size.width, height: (full ?? size.height) + foot)) }
  /// The height of this view without `foot`, or nil for that of AppKit, which counts the empty line behind the last line break with a height that changes.
  var full: CGFloat? { nil }
  /// Gives this view the height of the lines that have their place already. `sizeToFit` can change its width too, and so its text.
  func settles() {
    guard let full else { return }
    let high = max(full + foot, minSize.height); if frame.height != high { setFrameSize(NSSize(width: frame.width, height: high)) }
  }
  /// The free space below the line of a letter.
  func room(at: Int) -> CGFloat { rooms.isEmpty ? 0 : rooms.first { NSLocationInRange($0.key, line(at)) }?.value ?? 0 }
  /// The part of the text that stands in one line with the letter `at`.
  func line(_ at: Int) -> NSRange {
    var glyphs = NSRange(); let manager = layoutManager!; _ = manager.lineFragmentRect(forGlyphAt: manager.glyphIndexForCharacter(at: at), effectiveRange: &glyphs)
    return manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
  }
  /// Returns the attributes for drawing the text at a position, and the part up to which they are the same.
  func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any], forDrawingToScreen: Bool, atCharacterIndex at: Int, effectiveRange: NSRangePointer?) -> [NSAttributedString.Key: Any]? { attributes }
  /// The height of the whole text for the present width, without the space around it.
  var textHeight: CGFloat {
    layoutManager!.ensureLayout(for: textContainer!); return laid + foot
  }
  /// The height of the text, or `most` if it has more. The lines below `most` get their places later, while the app is idle.
  func textHeight(to most: CGFloat) -> CGFloat {
    layoutManager!.ensureLayout(forBoundingRect: NSRect(x: 0, y: 0, width: textContainer!.size.width, height: most), in: textContainer!)
    return layoutManager!.firstUnlaidCharacterIndex() < content.length ? most : min(textHeight, most)
  }
  /// The height of the lines that have their place already.
  var laid: CGFloat {
    // An empty last line has its own height, which the rule above does not reach.
    let manager = layoutManager!, extra = manager.extraLineFragmentRect
    return max(extra.height > 0 ? extra.minY + lineHeight : manager.usedRect(for: textContainer!).maxY, lineHeight)
  }

  /// Returns the position of the letter at `point` of this view. The letter itself is meant, and not the nearer side of it.
  func letter(at point: NSPoint) -> Int {
    guard storage.length > 0 else { return 0 }
    let place = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y), manager = layoutManager!
    if manager.extraLineFragmentRect.height > 0 && place.y >= manager.extraLineFragmentRect.minY { return storage.length }
    return manager.characterIndexForGlyph(at: manager.glyphIndex(for: place, in: textContainer!))
  }
  /// Returns the rectangles of a part of the text in this view, one for each line.
  func boxes(_ range: NSRange) -> [NSRect] {
    guard NSMaxRange(range) <= storage.length, range.length > 0 else { return [] }
    let manager = layoutManager!, glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil), origin = textContainerOrigin
    var out: [NSRect] = []
    manager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: textContainer!) { box, _ in out.append(box.offsetBy(dx: origin.x, dy: origin.y)) }
    // The space below a line does not belong to its words.
    for (at, room) in rooms where at < storage.length {
      let bottom = manager.lineFragmentRect(forGlyphAt: manager.glyphIndexForCharacter(at: at), effectiveRange: nil).maxY + origin.y
      for n in out.indices where abs(out[n].maxY - bottom) < 1 { out[n].size.height = max(out[n].height - room, 0) }
    }
    return out
  }
  /// Fills the background of those parts of the text that `rect` shows.
  func fill(_ ranges: [NSRange], _ color: NSColor, in rect: NSRect) {
    guard !ranges.isEmpty else { return }
    let seen = shown(rect); color.setFill()
    for range in ranges { for box in boxes(NSIntersectionRange(range, seen)) where box.intersects(rect) { box.fill(using: .sourceOver) } }
  }
  /// Returns the part of the text in `rect`.
  func shown(_ rect: NSRect) -> NSRange {
    let manager = layoutManager!, origin = textContainerOrigin
    return manager.characterRange(forGlyphRange: manager.glyphRange(forBoundingRect: rect.offsetBy(dx: -origin.x, dy: -origin.y), in: textContainer!), actualGlyphRange: nil)
  }
}

/// Draws the selection in the color of the style. AppKit makes it gray in a text without the cursor, but here it stays in sight.
private final class Manager: NSLayoutManager {
  override func fillBackgroundRectArray(_ boxes: UnsafePointer<NSRect>, count: Int, forCharacterRange range: NSRange, color: NSColor) {
    // This also draws the lines of tables and quotes, which keep their color.
    guard let pick = (firstTextView as? Text)?.look.pick, [pick, .selectedTextBackgroundColor, .unemphasizedSelectedTextBackgroundColor].contains(where: { $0 == color || Self.same($0, color) }) else { return super.fillBackgroundRectArray(boxes, count: count, forCharacterRange: range, color: color) }
    // A rendered text draws its own.
    if firstTextView is Sheet { return }
    pick.setFill()
    // The lines of a selection meet at whole pixels.
    let text = firstTextView as? Text
    for n in 0..<count { let box = boxes[n], top = text?.pixel(box.minY) ?? box.minY; NSRect(x: box.minX, y: top, width: box.width, height: (text?.pixel(box.maxY) ?? box.maxY) - top).fill(using: .sourceOver) }
  }
  /// Whether two colors look the same. AppKit can give one of its own colors here in another form.
  private static func same(_ a: NSColor, _ b: NSColor) -> Bool {
    guard let a = a.usingColorSpace(.sRGB), let b = b.usingColorSpace(.sRGB) else { return false }
    return abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent) + abs(a.blueComponent - b.blueComponent) + abs(a.alphaComponent - b.alphaComponent) < 0.01
  }
  override func drawBackground(forGlyphRange glyphs: NSRange, at origin: NSPoint) { super.drawBackground(forGlyphRange: glyphs, at: origin); (firstTextView as? Sheet)?.pick(characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)) }
  /// Draws the line under a link as style.css does: one point thin, and a fifth of the size of the letters below them.
  override func drawUnderline(forGlyphRange range: NSRange, underlineType: NSUnderlineStyle, baselineOffset: CGFloat, lineFragmentRect line: NSRect, lineFragmentGlyphRange: NSRange, containerOrigin origin: NSPoint) {
    guard let storage = textStorage, let container = textContainer(forGlyphAt: range.location, effectiveRange: nil), storage.attribute(Sheet.face, at: characterIndexForGlyph(at: range.location), effectiveRange: nil) != nil else {
      return super.drawUnderline(forGlyphRange: range, underlineType: underlineType, baselineOffset: baselineOffset, lineFragmentRect: line, lineFragmentGlyphRange: lineFragmentGlyphRange, containerOrigin: origin)
    }
    storage.enumerateAttributes(in: characterRange(forGlyphRange: range, actualGlyphRange: nil)) { its, part, _ in
      guard let font = its[.font] as? NSFont, let color = (its[.underlineColor] ?? its[.foregroundColor]) as? NSColor else { return }
      var glyphs = glyphRange(forCharacterRange: part, actualCharacterRange: nil)
      // The space at which a line breaks has no line below it.
      if NSMaxRange(glyphs) >= NSMaxRange(lineFragmentGlyphRange) {
        let last = storage.mutableString.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: .backwards, range: part); if last.location == NSNotFound { return }
        glyphs = glyphRange(forCharacterRange: NSRange(location: part.location, length: NSMaxRange(last) - part.location), actualCharacterRange: nil)
      }
      let box = boundingRect(forGlyphRange: glyphs, in: container)
      // A time has dots below it, which say that there is more.
      let dots = its[.underlineStyle] as? Int == NSUnderlineStyle([.single, .patternDot]).rawValue
      let y = (origin.y + line.minY + location(forGlyphAt: glyphs.location).y + font.pointSize * 0.2).rounded()
      color.setFill()
      if dots { for x in stride(from: (origin.x + box.minX).rounded(), to: origin.x + box.maxX, by: 2) { NSRect(x: x, y: y, width: 1, height: 1).fill(using: .sourceOver) }; return }
      NSRect(x: origin.x + box.minX, y: y, width: box.width, height: 1).fill(using: .sourceOver)
    }
  }
}
