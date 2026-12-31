import Host
import UIKit

/// The text of a message, in the font of a rendered text. The keyboard helps with words here, as in other apps.
final class Letter: Text {
  override var attributes: [NSAttributedString.Key: Any] { [.font: look.sans, .foregroundColor: look.text] }
  override var lineHeight: CGFloat { (look.size * 1.45).rounded() }
  override init(look: Look) {
    super.init(look: look); autocorrectionType = .default; autocapitalizationType = .sentences; spellCheckingType = .default; inlinePredictionType = .default
    textContainerInset = UIEdgeInsets(top: 6, left: 8, bottom: 6, right: 8); layer.borderWidth = 1; accessibilityIdentifier = "message"
  }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }
}

/// The field below the text of a window for messages to its program, and the button `Send`. Enter breaks the line there, because a message can have several.
final class Writer: UIView, UITextViewDelegate {
  private weak var owner: WindowView?
  let field: Letter
  private let send = UIButton(type: .system), empty = UILabel()
  private static let side: CGFloat = 60
  init(_ owner: WindowView, _ look: Look) {
    self.owner = owner; field = Letter(look: look); super.init(frame: .zero)
    field.delegate = self; empty.text = "Message"; send.setTitle("Send", for: .normal); send.accessibilityIdentifier = "send"
    for one in [field, empty, send] { addSubview(one) }
    send.addAction(UIAction { [weak self] _ in self?.sends() }, for: .touchUpInside); dress(look)
  }
  required init?(coder: NSCoder) { fatalError() }
  func dress(_ look: Look) {
    backgroundColor = look.paper; field.look = look; field.backgroundColor = look.field; field.layer.cornerRadius = look.round; edge()
    empty.font = look.sans; empty.textColor = look.soft; send.titleLabel?.font = look.mono; send.tintColor = look.link; setNeedsLayout()
  }
  private func edge() { field.layer.borderColor = (field.isFirstResponder ? field.look.link : field.look.line).cgColor }

  /// Shows the text that the program has.
  func put(_ text: String) { if field.text != text { field.put(text); shows() } }
  private func shows() { empty.isHidden = field.content.length > 0; setNeedsLayout(); owner?.setNeedsLayout() }
  /// Sends the message. If `now` is true, the program stops its work for it. The app empties the field at once, so that the next letters belong to the next message.
  func sends(now: Bool = false) {
    if field.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { field.becomeFirstResponder(); return }
    if let owner { owner.page?.write("\(owner.id)/ctl", now ? "say now" : "say") }; put("")
  }
  /// Does a shortcut that is for the text of the field, or for the message. Returns false for the others.
  func key(_ what: String) -> Bool {
    switch what {
    case "Run", "Now": sends(now: what == "Now")
    case "All": field.selectAll(nil)
    case "Undo": field.undoManager?.undo()
    case "Redo": field.undoManager?.redo()
    default: return false
    }
    return true
  }

  /// The space at the end of the screen, which stays free below the field.
  var floor: CGFloat = 0 { didSet { if floor != oldValue { setNeedsLayout() } } }
  /// The height for a width, without that space. The field grows with its text, up to a third of the window with the height `room`.
  func high(in wide: CGFloat, of room: CGFloat) -> CGFloat {
    let width = max(wide - field.look.pad - Self.side, 40); if field.frame.width != width { field.frame.size.width = width }
    return min(field.textHeight + 12 + 12, max(room / 3, 60)).rounded()
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    let pad = field.look.pad; field.frame = CGRect(x: pad, y: 4, width: max(bounds.width - pad - Self.side, 40), height: max(bounds.height - floor - 12, 0))
    empty.frame = CGRect(x: pad + 8, y: 10, width: field.frame.width - 16, height: field.lineHeight)
    send.frame = CGRect(x: bounds.width - Self.side, y: field.frame.maxY - 36, width: Self.side, height: 36)
  }
  func textViewDidChange(_: UITextView) { if let owner { owner.page?.write("\(owner.id)/draft", field.text) }; shows() }
  func textViewDidBeginEditing(_: UITextView) { edge(); owner?.choose() }
  func textViewDidEndEditing(_: UITextView) { edge(); owner?.page?.rests() }
}
