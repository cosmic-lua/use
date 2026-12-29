import AppKit

/// A text view with one font, whose lines all have the same height. It uses TextKit 1, because it draws colors by position faster than TextKit 2 (a text of
/// 1 MiB, measured on an M4: 11 ms against 17 ms for each letter), and because the height of a text is exact.
class Text: NSTextView, NSLayoutManagerDelegate {
  private let storage = NSTextStorage()
  var look: Look { didSet { dressed() } }
  var lineHeight: CGFloat { look.high }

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

  /// The words that speech recognition writes now. They can still change.
  var spoken: NSRange? { didSet { if spoken != oldValue { needsDisplay = true } } }
  override func drawBackground(in rect: NSRect) { super.drawBackground(in: rect); if let spoken { fill([spoken], look.link.withAlphaComponent(0.16), in: rect) } }

  /// The text. A position in it is a number of UTF-16 units, as in the messages.
  var content: NSString { storage.mutableString }

  /// Sets the text, and replaces only the part that differs. So the selection and the colors stay with their words, and only that part is laid out again.
  func put(_ text: String) {
    let new = text as NSString, old = content
    if old.isEqual(to: text) { return }
    var a = [unichar](repeating: 0, count: old.length), b = [unichar](repeating: 0, count: new.length)
    old.getCharacters(&a, range: NSRange(location: 0, length: a.count)); new.getCharacters(&b, range: NSRange(location: 0, length: b.count))
    var from = 0, end = 0; let most = min(a.count, b.count)
    while from < most && a[from] == b[from] { from += 1 }
    while end < most - from && a[a.count - 1 - end] == b[b.count - 1 - end] { end += 1 }
    // Half of a surrogate pair is no text.
    if from > 0 && UTF16.isLeadSurrogate(a[from - 1]) { from -= 1 }
    if end > 0 && UTF16.isTrailSurrogate(a[a.count - end]) { end -= 1 }
    replace(NSRange(location: from, length: a.count - from - end), with: new.substring(with: NSRange(location: from, length: b.count - from - end)))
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
  func changes(_ range: NSRange, _ length: Int) {}
  override func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool {
    let may = super.shouldChangeText(in: range, replacementString: replacementString)
    if may, let replacementString { changes(range, (replacementString as NSString).length) }
    return may
  }

  func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>, lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>, in container: NSTextContainer, forGlyphRange: NSRange) -> Bool {
    let font = look.mono
    rect.pointee.size.height = lineHeight; used.pointee.size.height = lineHeight
    baselineOffset.pointee = ((lineHeight - font.ascender + font.descender) / 2 + font.ascender).rounded()
    return true
  }
  /// Returns the attributes for drawing the text at a position, and the part up to which they are the same.
  func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any], forDrawingToScreen: Bool, atCharacterIndex at: Int, effectiveRange: NSRangePointer?) -> [NSAttributedString.Key: Any]? { attributes }
  /// The height of the whole text for the present width, without the space around it.
  var textHeight: CGFloat {
    let manager = layoutManager!; manager.ensureLayout(for: textContainer!)
    // An empty last line has its own height, which the rule above does not reach.
    let extra = manager.extraLineFragmentRect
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
    for n in 0..<count { boxes[n].fill(using: .sourceOver) }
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
      let y = (origin.y + line.minY + location(forGlyphAt: glyphs.location).y + font.pointSize * 0.2).rounded()
      color.setFill(); NSRect(x: origin.x + box.minX, y: y, width: box.width, height: 1).fill(using: .sourceOver)
    }
  }
}
