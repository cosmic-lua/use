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
  override func keyDown(with event: NSEvent) { owner?.keyed(); super.keyDown(with: event) }
  override func unmarkText() { super.unmarkText(); owner?.composed() }
  override func resignFirstResponder() -> Bool { let did = super.resignFirstResponder(); if did { owner?.left() }; return did }
  override func doCommand(by selector: Selector) {
    guard let owner, owner.state.console else { return super.doCommand(by: selector) }
    switch selector {
    case #selector(insertNewline(_:)), #selector(insertNewlineIgnoringFieldEditor(_:)), #selector(insertLineBreak(_:)): owner.types(); owner.enters()
    // Above the last line there is nothing to complete.
    case #selector(insertTab(_:)): if owner.isLast(selectedRange().location) { owner.complete("next") }
    case #selector(insertBacktab(_:)): if owner.completes { owner.complete("last") }
    case #selector(cancelOperation(_:)) where owner.completes: owner.complete("back")
    default: super.doCommand(by: selector)
    }
  }
  override func paste(_ sender: Any?) {
    // The lines that end in pasted text run, if it goes to the last line.
    guard let owner, owner.state.console, let text = NSPasteboard.general.string(forType: .string) else { return super.paste(sender) }
    pastes(text, owner)
  }
  func pastes(_ text: String, _ owner: WindowView) {
    let all = text.replacing(/\r\n?/, with: "\n")
    if owner.isLast(NSMaxRange(selectedRange())) { owner.ends = all.utf8.count { $0 == 10 } }
    insertText(all, replacementRange: selectedRange()); owner.ends = 0
  }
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
