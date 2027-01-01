import Host
import UIKit

/// A text view whose lines all have the same height. It uses TextKit 1, which draws what stands behind the words by their position.
class Text: UITextView, NSLayoutManagerDelegate {
  private let storage = NSTextStorage()
  var look: Look { didSet { dressed() } }
  var lineHeight: CGFloat { look.high }

  init(look: Look) {
    self.look = look
    let manager = Manager(), container = NSTextContainer(size: CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
    container.widthTracksTextView = true; container.lineFragmentPadding = 0
    manager.addTextContainer(container); storage.addLayoutManager(manager)
    super.init(frame: .zero, textContainer: container)
    manager.delegate = self; manager.usesFontLeading = false; backgroundColor = .clear; contentInsetAdjustmentBehavior = .never
    autocorrectionType = .no; autocapitalizationType = .none; smartQuotesType = .no; smartDashesType = .no; smartInsertDeleteType = .no; spellCheckingType = .no; inlinePredictionType = .no
    dressed()
  }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }

  var attributes: [NSAttributedString.Key: Any] { [.font: look.mono, .foregroundColor: look.text] }
  func dressed() {
    tintColor = look.link; keyboardAppearance = look.dark ? .dark : .light; indicatorStyle = look.dark ? .white : .black; typingAttributes = attributes
    storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length)); setNeedsDisplay()
  }

  /// The text. A position in it is a number of UTF-16 units, as in the messages.
  var content: NSString { storage.mutableString }

  /// Sets the text, and replaces only the part that differs, so that the selection stays with its words.
  func put(_ text: String) {
    if content.isEqual(to: text) { return }
    let (range, new) = difference(content, text); replace(range, with: NSAttributedString(string: new, attributes: attributes))
  }
  /// Replaces a part of the text for the program. The cursor stays beside the same words, and at the end of the text if it was there.
  func replace(_ range: NSRange, with text: NSAttributedString) {
    let was = selectedRange, last = was.length == 0 && was.location == storage.length, now = text.length
    changes(range, now)
    // The cursor of a word that is not finished yet, such as in Japanese, would be at a wrong place.
    if markedTextRange != nil { unmarkText() }
    storage.replaceCharacters(in: range, with: text)
    // The positions in the undo steps of iOS would be wrong now.
    undoManager?.removeAllActions()
    let place = { (n: Int) in n <= range.location ? n : n >= NSMaxRange(range) ? n + now - range.length : min(n, range.location + now) }
    let from = last ? storage.length : place(was.location)
    selectedRange = NSRange(location: from, length: last ? 0 : max(place(NSMaxRange(was)) - from, 0))
    typingAttributes = attributes; setNeedsDisplay()
  }
  /// Is called before `length` units replace the part `range` of the text.
  func changes(_ range: NSRange, _ length: Int) {
    if !rooms.isEmpty { rooms = Dictionary(rooms.map { ($0.key < range.location ? $0.key : max($0.key + length - range.length, 0), $0.value) }) { $0 + $1 } }
  }

  /// The free space below lines of the text, by the position of the last letter of each, and below the whole text.
  private(set) var rooms: [Int: CGFloat] = [:], foot: CGFloat = 0
  /// Makes free space, which the text itself does not know.
  func make(rooms new: [Int: CGFloat], foot: CGFloat) {
    let other = Set(rooms.keys).union(new.keys).filter { rooms[$0] != new[$0] && $0 < storage.length }; if other.isEmpty && foot == self.foot { return }
    let top = contentOffset; rooms = new; textContainerInset.bottom += foot - self.foot; self.foot = foot
    // iOS takes the new height of its text only after an edit.
    storage.beginEditing(); for at in other { storage.edited(.editedAttributes, range: content.paragraphRange(for: NSRange(location: at, length: 0)), changeInLength: 0) }; storage.endEditing()
    contentOffset = top; setNeedsLayout(); setNeedsDisplay()
  }
  /// The free space below the line with the letters `range`.
  private func room(_ range: NSRange) -> CGFloat { rooms.isEmpty ? 0 : rooms.first { NSLocationInRange($0.key, range) }?.value ?? 0 }
  /// Returns the line with the letter `at`, as wide as the text and without the free space above and below it.
  func line(of at: Int) -> CGRect {
    var box = layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: at), effectiveRange: nil).offsetBy(dx: textContainerInset.left, dy: textContainerInset.top)
    box.size.height = min(box.height, lineHeight); return box
  }
  // The cursor is not higher than the letters beside it.
  override func caretRect(for position: UITextPosition) -> CGRect { var box = super.caretRect(for: position); if !rooms.isEmpty, box.height > lineHeight { box.size.height = lineHeight }; return box }

  /// Whether the letters `range`, a line, take no space.
  func hides(_ range: NSRange) -> Bool { false }
  func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<CGRect>, lineFragmentUsedRect used: UnsafeMutablePointer<CGRect>, baselineOffset: UnsafeMutablePointer<CGFloat>, in container: NSTextContainer, forGlyphRange line: NSRange) -> Bool {
    let letters = manager.characterRange(forGlyphRange: line, actualGlyphRange: nil)
    if hides(letters) { rect.pointee.size.height = 0; used.pointee.size.height = 0; baselineOffset.pointee = 0; return true }
    rect.pointee.size.height = lineHeight + room(letters); used.pointee.size.height = lineHeight
    baselineOffset.pointee = ((lineHeight - look.mono.ascender + look.mono.descender) / 2 + look.mono.ascender).rounded()
    return true
  }
  /// The page that shows this text.
  private var home: Page? { var at = superview; while let one = at { if let page = one as? Page { return page }; at = one.superview }; return nil }
  /// Does `act`. If it copied something, the history of the clipboard keeps that.
  func copies(_ act: () -> Void) { let was = UIPasteboard.general.changeCount; act(); if UIPasteboard.general.changeCount != was { home?.kept("copy") } }
  override func copy(_ sender: Any?) { copies { super.copy(sender) } }
  override func cut(_ sender: Any?) { copies { super.cut(sender) } }
  override func paste(_ sender: Any?) { home?.kept("paste"); super.paste(sender) }

  /// The height of the whole text for the present width, without the space around it.
  var textHeight: CGFloat {
    layoutManager.ensureLayout(for: textContainer)
    let extra = layoutManager.extraLineFragmentRect
    return max(extra.height > 0 ? extra.minY + lineHeight : layoutManager.usedRect(for: textContainer).maxY, lineHeight) + foot
  }

  /// Returns the position of the letter at `point` of this view, or nil if there is none.
  func letter(at point: CGPoint) -> Int? {
    guard storage.length > 0 else { return nil }; let at = nearest(point)
    return boxes(NSRange(location: at, length: 1)).contains { $0.insetBy(dx: -4, dy: -4).contains(point) } ? at : nil
  }
  /// Returns the position of the letter that is nearest to `point`.
  func nearest(_ point: CGPoint) -> Int {
    if storage.length == 0 { return 0 }
    return layoutManager.characterIndexForGlyph(at: layoutManager.glyphIndex(for: CGPoint(x: point.x - textContainerInset.left, y: point.y - textContainerInset.top), in: textContainer))
  }
  /// Is called when the view has another width.
  func widened() {}
  /// Returns the rectangles of a part of the text in this view, one for each line.
  func boxes(_ range: NSRange) -> [CGRect] {
    guard NSMaxRange(range) <= storage.length, range.length > 0 else { return [] }
    let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil); var out: [CGRect] = []
    layoutManager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: textContainer) { [textContainerInset] box, _ in out.append(box.offsetBy(dx: textContainerInset.left, dy: textContainerInset.top)) }
    // The space below a line does not belong to its words.
    for (at, room) in rooms where at < storage.length { let foot = line(of: at).maxY + room; for n in out.indices where abs(out[n].maxY - foot) < 1 { out[n].size.height = max(out[n].height - room, 0) } }
    return out
  }
  /// Draws behind the words that `range` shows. `origin` is the place of the text in this view.
  func behind(_ range: NSRange, _ origin: CGPoint) {}
  /// Fills the background of those parts of the text that `seen` shows.
  func fill(_ ranges: [NSRange], _ color: UIColor, in seen: NSRange) {
    for range in ranges { for box in boxes(NSIntersectionRange(range, seen)) { color.setFill(); UIRectFillUsingBlendMode(box, .normal) } }
  }
}

private final class Manager: NSLayoutManager {
  override func drawBackground(forGlyphRange glyphs: NSRange, at origin: CGPoint) {
    super.drawBackground(forGlyphRange: glyphs, at: origin)
    (delegate as? Text)?.behind(characterRange(forGlyphRange: glyphs, actualGlyphRange: nil), origin)
  }
}

/// A row of keys above the keyboard, for what a phone's keyboard does not have.
final class Row: UIInputView {
  private let all = UIStackView()
  init(_ keys: [(name: String, does: () -> Void)]) {
    super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 44), inputViewStyle: .keyboard)
    all.distribution = .fillProportionally; all.spacing = 4; all.translatesAutoresizingMaskIntoConstraints = false; addSubview(all)
    NSLayoutConstraint.activate([all.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 6), all.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -6), all.topAnchor.constraint(equalTo: topAnchor, constant: 4), all.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)])
    for (name, does) in keys {
      var its = UIButton.Configuration.gray(); its.title = name; its.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 6, bottom: 4, trailing: 6); its.baseForegroundColor = .label
      all.addArrangedSubview(UIButton(configuration: its, primaryAction: UIAction { _ in does() }))
    }
  }
  required init?(coder: NSCoder) { fatalError() }
}
