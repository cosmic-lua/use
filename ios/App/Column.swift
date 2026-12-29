import Host
import UIKit

/// A column: its windows, and its tag above them. On a phone it has no tag, one window fills it, and a vertical swipe moves to the next.
final class ColumnView: UIView, Owner {
  let id: String
  weak var page: Page?
  private(set) lazy var tag_ = Tag(look: page!.look, owner: self)
  /// The windows stand in this.
  let rows = Pages()
  private let bar = UIView(), under = UIView(), side = UIView()
  /// The window where the person was last. On a phone it is the one in view.
  weak var last: WindowView?
  var small = false

  init(id: String, page: Page) {
    self.id = id; self.page = page; super.init(frame: .zero); clipsToBounds = true
    for one in [bar, tag_, under, rows, side] { addSubview(one) }
    rows.delegate = page; dress()
  }
  required init?(coder: NSCoder) { fatalError() }
  func dress() { guard let look = page?.look else { return }; bar.backgroundColor = look.column; under.backgroundColor = look.line; side.backgroundColor = look.line; tag_.look = look }

  var active: Bool { true }
  func barHeight(in width: CGFloat) -> CGFloat { small ? 0 : tag_.height(in: max(width, 60)) + 1 }
  /// Puts the windows `all` below each other. `sizes` has their heights.
  func stand(_ all: [WindowView], _ sizes: [CGFloat], line: Bool) {
    let high = barHeight(in: bounds.width), left = line ? 1.0 : 0, wide = bounds.width - left
    for one in [bar, tag_, under] { one.isHidden = small }
    side.isHidden = !line; side.frame = CGRect(x: 0, y: 0, width: 1, height: bounds.height)
    bar.frame = CGRect(x: left, y: 0, width: wide, height: high); under.frame = CGRect(x: left, y: high - 1, width: wide, height: 1); tag_.frame = CGRect(x: left, y: 0, width: wide, height: max(high - 1, 0))
    let place = CGRect(x: left, y: high, width: wide, height: max(bounds.height - high, 0))
    rows.stands { rows.frame = place; rows.contentSize = CGSize(width: wide, height: small ? CGFloat(all.count) * place.height : place.height) }
    rows.isScrollEnabled = small && all.count > 1
    var y = 0.0
    for (one, size) in zip(all, sizes) {
      if one.superview !== rows { rows.addSubview(one) }
      one.frame = CGRect(x: 0, y: y.rounded(), width: wide, height: (y + size).rounded() - y.rounded()); y += size
    }
    guard !rows.busy else { return }
    rows.contentOffset = CGPoint(x: 0, y: small ? CGFloat(all.firstIndex { $0 === last } ?? 0) * place.height : 0)
  }
}

/// A scroll view that stops at each page. While its own layout changes, its delegate hears nothing.
final class Pages: UIScrollView {
  init() {
    super.init(frame: .zero)
    isPagingEnabled = true; showsVerticalScrollIndicator = false; showsHorizontalScrollIndicator = false; contentInsetAdjustmentBehavior = .never; bounces = false; scrollsToTop = false; isDirectionalLockEnabled = true
  }
  required init?(coder: NSCoder) { fatalError() }
  /// Whether the person moves it, or it still moves after that.
  var busy: Bool { isTracking || isDragging || isDecelerating }
  func stands(_ change: () -> Void) { let was = delegate; delegate = nil; change(); delegate = was }
}

/// The numbers of the columns. Those in view stand out, and a tap goes to a column.
final class Numbers: UIStackView {
  struct One: Equatable { let state: String?, seen: Bool }
  /// The sign for a column out of view, by the most urgent state of its programs.
  static let signs = [("blocked", "?"), ("error", "!"), ("done", "✓"), ("working", "…")]
  var look: Look { didSet { make() } }
  var all: [One] = [] { didSet { if all != oldValue { make() } } }
  var go: (Int) -> Void = { _ in }
  init(look: Look) { self.look = look; super.init(frame: .zero); alignment = .center; spacing = 0 }
  required init(coder: NSCoder) { fatalError() }
  private func make() {
    arrangedSubviews.forEach { $0.removeFromSuperview() }
    guard all.count > 1 else { return }
    for (n, one) in all.enumerated() {
      var its = UIButton.Configuration.plain(); let sign = one.seen ? "" : Self.signs.first { $0.0 == one.state }?.1 ?? ""
      its.attributedTitle = AttributedString("\(n + 1)\(sign)", attributes: AttributeContainer([.font: look.mono, .foregroundColor: one.seen ? look.ink : look.soft]))
      its.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10); its.background.cornerRadius = look.round
      if one.seen { its.background.backgroundColor = look.tag; its.background.strokeColor = look.line }
      let button = UIButton(configuration: its, primaryAction: UIAction { [weak self] _ in self?.go(n + 1) }); button.accessibilityIdentifier = "column \(n + 1)"; addArrangedSubview(button)
    }
  }
  var wide: CGFloat { arrangedSubviews.isEmpty ? 0 : systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width + 8 }
}
