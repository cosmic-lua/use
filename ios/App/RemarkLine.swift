import Host
import UIKit

/// The line of an open comment beside its words (mac/Sources/Host/Remark.swift). A tap opens the comment in a window.
final class RemarkLine: UIButton, RemarkSign {
  private unowned let owner: WindowView
  private var id = ""
  init(_ owner: WindowView) {
    self.owner = owner; super.init(frame: .zero); contentHorizontalAlignment = .left; accessibilityIdentifier = "comment sign"
    addAction(UIAction { [weak self] _ in if let self { self.owner.page?.write("\(self.owner.id)/ctl", "talk \(self.id)") } }, for: .touchUpInside)
  }
  required init?(coder: NSCoder) { fatalError() }
  var place: CGRect? { superview === owner.view ? frame : nil }
  func leaves() { removeFromSuperview() }
  func shows(_ one: Remark, left: CGFloat, middle: CGFloat, tall: CGFloat, wide: CGFloat?) {
    guard let look = owner.page?.look else { return }
    let style = NSMutableParagraphStyle(); style.lineBreakMode = .byTruncatingTail
    let words = NSAttributedString(string: wide == nil ? "◂" : "◂ \(one.line)", attributes: [.font: look.sans.withSize(look.mono.pointSize), .foregroundColor: look.soft.withAlphaComponent(0.75), .paragraphStyle: style])
    id = one.id; alpha = one.pale == true ? 0.6 : 1; accessibilityLabel = "Comment: \(one.line)"
    // Without an animation of the button's title.
    if attributedTitle(for: .normal) != words { UIView.performWithoutAnimation { setAttributedTitle(words, for: .normal); titleLabel?.lineBreakMode = .byTruncatingTail; layoutIfNeeded() } }
    if superview !== owner.view { owner.view.addSubview(self) }
    let new = CGRect(x: left, y: (middle - tall / 2).rounded(), width: wide.map { min(words.size().width.rounded(.up) + 4, $0) } ?? 28, height: tall); if frame != new { frame = new }
  }
}
