import AppKit
import Host

/// The line of an open comment beside its words (mac/Sources/Host/Remark.swift). A press opens the comment in a window.
final class RemarkLine: Press, RemarkSign {
  private unowned let owner: WindowView
  init(_ owner: WindowView) { self.owner = owner; super.init(); side = 3 }
  required init?(coder: NSCoder) { fatalError() }
  var place: CGRect? { superview === owner.view ? frame : nil }
  func leaves() { removeFromSuperview() }
  func shows(_ one: Remark, left: CGFloat, middle: CGFloat, tall: CGFloat, wide: CGFloat?) {
    guard let look = owner.page?.look else { return }; let id = one.id
    set(wide == nil ? "◂" : "◂ \(one.line)", look.face(look.mono.pointSize, bold: false, mono: false), look.soft.withAlphaComponent(0.75)); light = look.link
    if toolTip != one.line { toolTip = one.line; name = "Comment: \(one.line)" }
    alphaValue = one.pale == true ? 0.6 : 1; does = { [weak owner] _ in if let owner { owner.page?.write("\(owner.id)/ctl", "talk \(id)") } }
    if superview !== owner.view { owner.view.addSubview(self) }
    let new = NSRect(x: left, y: (middle - tall / 2).rounded(), width: wide.map { min(self.wide, $0) } ?? 18, height: tall); if frame != new { frame = new; needsDisplay = true }
  }
  /// The color of the words under the mouse.
  private var light = NSColor.linkColor
  /// Words that have too little room end with `…`.
  override func draw(_ dirty: NSRect) {
    let its = NSMutableAttributedString(attributedString: words), all = NSRange(location: 0, length: its.length), style = NSMutableParagraphStyle(), high = its.size().height.rounded(.up); style.lineBreakMode = .byTruncatingTail
    its.addAttribute(.paragraphStyle, value: style, range: all); if over { its.addAttribute(.foregroundColor, value: light, range: all) }
    its.draw(in: NSRect(x: side, y: ((bounds.height - high) / 2).rounded(), width: bounds.width - side, height: high))
  }
}
