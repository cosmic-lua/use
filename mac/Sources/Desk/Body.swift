import AppKit
import Host

/// The source of a text, with its syntax colors.
final class Body: Reader {
  var colors = Colors() { didSet { needsDisplay = true } }

  override func changes(_ range: NSRange, _ length: Int) {
    super.changes(range, length); owner?.ink.edited(at: range.location, was: range.length, now: length)
    if !colors.isEmpty { colors.edited(at: range.location, was: range.length, now: length) }
  }
  override func shouldChangeText(in range: NSRange, replacementString text: String?) -> Bool { owner?.types(); return super.shouldChangeText(in: range, replacementString: text) }
  override func didChangeText() { super.didChangeText(); owner?.typed() }

  // The colors of the text in sight are looked up while it is drawn.
  override func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any], forDrawingToScreen: Bool, atCharacterIndex at: Int, effectiveRange: NSRangePointer?) -> [NSAttributedString.Key: Any]? {
    let (kind, end) = colors.color(at: at)
    if let effectiveRange { effectiveRange.pointee = NSRange(location: at, length: max(min(NSMaxRange(effectiveRange.pointee), end) - at, 1)) }
    return kind.map { attributes.merging([.foregroundColor: look.color(of: $0)]) { $1 } } ?? attributes
  }

  override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
  // The window takes files that are dropped (WindowView).
  override var acceptableDragTypes: [NSPasteboard.PasteboardType] { isEditable ? [.string] : [] }
}
