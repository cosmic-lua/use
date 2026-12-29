import Host
import UIKit

/// A column: its windows, and its tag above them. On a phone it has no tag, one window fills it, and a vertical swipe moves to the next.
final class ColumnView: UIView, Owner {
  let id: String
  weak var page: Page?
  private(set) lazy var tag_ = Tag(look: page!.look, owner: self)
  /// The matches of a completion in the tag.
  private(set) lazy var status = Status(look: page!.look)
  /// The windows stand in this.
  let rows = Pages()
  let handle: Handle
  /// The letters of the windows above and below those in view.
  let above: Others, below: Others
  private let bar = UIView(), under = UIView(), side = UIView()
  /// The window where the person was last. On a phone it is the one in view.
  weak var last: WindowView?
  var small = false

  init(id: String, page: Page) {
    self.id = id; self.page = page; handle = Handle(look: page.look); above = Others(look: page.look); below = Others(look: page.look); super.init(frame: .zero); clipsToBounds = true
    handle.addAction(UIAction { [weak self] _ in if let self { self.page?.write("\(self.id)/ctl", "size") } }, for: .touchUpInside)
    for one in [bar, handle, tag_, status, under, rows, above, below, side] { addSubview(one) }
    for one in [above, below] { one.go = { [weak self] id in self?.page?.write("\(id)/ctl", "focus") } }
    status.follow = { [weak self] piece in if let to = piece.link, to.hasPrefix("!") { self?.tag_.press(to.dropFirst().removingPercentEncoding ?? String(to.dropFirst())) } }
    rows.delegate = page; dress()
  }
  required init?(coder: NSCoder) { fatalError() }
  func dress() { guard let look = page?.look else { return }; bar.backgroundColor = look.column; under.backgroundColor = look.line; side.backgroundColor = look.line; tag_.look = look; status.look = look; handle.look = look; above.look = look; below.look = look }

  var active: Bool { true }
  private func right(_ width: CGFloat) -> CGFloat { min(status.wide, width * 0.5) }
  func barHeight(in width: CGFloat) -> CGFloat { small ? 0 : tag_.height(in: max(width - right(width) - Handle.wide, 60)) + 1 }
  /// The height that the windows have, of `room` points.
  func free(_ room: CGFloat, in width: CGFloat) -> CGFloat { max(room - barHeight(in: width) - above.high - below.high, 0) }
  /// Puts the windows `all` below each other. `sizes` has their heights. In the map, all of them are in view, with the space `map` between them.
  func stand(_ all: [WindowView], _ sizes: [CGFloat], line: Bool, map: CGFloat? = nil) {
    let high = barHeight(in: bounds.width - (line ? 1 : 0)), left = line ? 1.0 : 0, wide = bounds.width - left
    for one in [bar, handle, tag_, status, under] { one.isHidden = small }; let right = right(wide)
    side.isHidden = !line; side.frame = CGRect(x: 0, y: 0, width: 1, height: bounds.height)
    bar.frame = CGRect(x: left, y: 0, width: wide, height: high); under.frame = CGRect(x: left, y: high - 1, width: wide, height: 1); handle.frame = CGRect(x: left, y: 0, width: Handle.wide, height: max(high - 1, 0)); tag_.frame = CGRect(x: left + Handle.wide, y: 0, width: max(wide - right - Handle.wide, 60), height: max(high - 1, 0))
    status.frame = CGRect(x: left + wide - right, y: 0, width: max(right - 8, 0), height: max(high - 1, 0))
    let top = map == nil ? above.high : 0, foot = map == nil ? below.high : 0
    above.isHidden = top == 0; below.isHidden = foot == 0
    above.frame = CGRect(x: left, y: high, width: wide, height: top); below.frame = CGRect(x: left, y: bounds.height - foot, width: wide, height: foot)
    let place = CGRect(x: left, y: high + top, width: wide, height: max(bounds.height - high - top - foot, 0))
    rows.stands { rows.frame = place; rows.contentSize = CGSize(width: wide, height: small && map == nil ? CGFloat(all.count) * place.height : place.height) }
    rows.isScrollEnabled = small && map == nil && all.count > 1
    var y = 0.0
    for (one, size) in zip(all, sizes) {
      if one.superview !== rows { rows.addSubview(one) }
      one.frame = CGRect(x: 0, y: y.rounded(), width: wide, height: (y + size).rounded() - y.rounded()); y += size + (map ?? 0)
    }
    if map != nil { rows.stands { rows.contentOffset = .zero }; return }
    guard !rows.busy else { return }
    rows.contentOffset = CGPoint(x: 0, y: small ? CGFloat(all.firstIndex { $0 === last } ?? 0) * place.height : 0)
  }
}

/// A scroll view that stops at each page. While its own layout changes, its delegate hears nothing.
final class Pages: UIScrollView {
  /// The page where the swipe began, and the one where it ends. The view is on the way there while `turning`.
  private var from = 0, goal = 0, turning = false
  /// Whether it follows a finger that is on another part of the page (`Beside`).
  private var follows = false
  init() {
    super.init(frame: .zero)
    decelerationRate = .fast; showsVerticalScrollIndicator = false; showsHorizontalScrollIndicator = false; contentInsetAdjustmentBehavior = .never; bounces = false; scrollsToTop = false; isDirectionalLockEnabled = true
  }
  required init?(coder: NSCoder) { fatalError() }
  /// Whether the person moves it, or it still moves after that.
  var busy: Bool { isTracking || isDragging || isDecelerating || turning || follows }
  func stands(_ change: () -> Void) { let was = delegate; delegate = nil; change(); delegate = was }

  private var across: Bool { contentSize.width > bounds.width + 1 }
  private var one: CGFloat { max(across ? bounds.width : bounds.height, 1) }
  private var at: CGFloat { across ? contentOffset.x : contentOffset.y }
  private var count: Int { Int(((across ? contentSize.width : contentSize.height) / one).rounded()) }
  func begins() { from = Int((at / one).rounded()) }
  /// The finger leaves at `speed`. A quick swipe goes one page on, and a slow one to the nearer page.
  func lifts(_ speed: CGPoint) -> CGPoint {
    let far = at - CGFloat(from) * one, speed = across ? speed.x : speed.y
    let on = abs(far) > 1 && (abs(speed) > 0.2 ? (speed > 0) == (far > 0) : abs(far) > one / 2)
    goal = max(0, min(from + (on ? far > 0 ? 1 : -1 : 0), count - 1)); return contentOffset
  }
  private func place(_ to: CGFloat) -> CGPoint { across ? CGPoint(x: to, y: 0) : CGPoint(x: 0, y: to) }
  /// Follows a finger that began on another part of the page, by at most one page. `by` is the way from its start.
  func follow(_ by: CGFloat) {
    if !follows { layer.removeAllAnimations(); begins(); follows = true }
    contentOffset = place(max(0, min(CGFloat(from) * one + max(-one, min(by, one)), CGFloat(count - 1) * one)))
  }
  /// That finger leaves. After `enough` points, the view goes one page on, and else back.
  func leave(_ by: CGFloat, _ enough: CGFloat, _ done: @escaping () -> Void) {
    follow(by); follows = false
    goal = max(0, min(from + (abs(by) >= enough ? by > 0 ? 1 : -1 : 0), count - 1)); ends(done)
  }
  /// Goes the rest of the way. The iOS way for pages takes about twice this time.
  func ends(_ done: @escaping () -> Void) {
    let place = self.place(CGFloat(goal) * one)
    if place == contentOffset { return done() }
    turning = true; setContentOffset(contentOffset, animated: false)
    UIView.animate(withDuration: 0.14, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) { self.contentOffset = place } completion: { _ in self.turning = false; done() }
  }
}

/// Holds one row that can be wider than this view, and moves to the side then. It fades out at an edge where more follows.
final class Slide: UIScrollView {
  private let fade = CAGradientLayer()
  init() {
    super.init(frame: .zero)
    showsVerticalScrollIndicator = false; showsHorizontalScrollIndicator = false; contentInsetAdjustmentBehavior = .never; scrollsToTop = false; bounces = false
    fade.startPoint = CGPoint(x: 0, y: 0.5); fade.endPoint = CGPoint(x: 1, y: 0.5)
  }
  required init?(coder: NSCoder) { fatalError() }
  // A swipe can begin on a button.
  override func touchesShouldCancel(in view: UIView) -> Bool { true }
  override func layoutSubviews() {
    super.layoutSubviews()
    let left = contentOffset.x > 1, right = contentOffset.x + bounds.width < contentSize.width - 1
    guard left || right, bounds.width > 0 else { layer.mask = nil; return }
    CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
    let part = min(28 / bounds.width, 0.5), clear = UIColor.clear.cgColor, full = UIColor.black.cgColor
    fade.frame = bounds; fade.colors = [left ? clear : full, full, full, right ? clear : full]; fade.locations = [0, part, 1 - part, 1].map { NSNumber(value: Double($0)) }
    if layer.mask !== fade { layer.mask = fade }
  }
}

/// The numbers of the columns. One frame is around those in view, or two if the first column follows the last one on an iPad, and a tap goes to a column. If there is no space for all, they move to the side.
final class Numbers: UIView {
  struct One: Equatable { let state: String?, seen: Bool, empty: Bool }
  /// The states of a program that a number shows, the most urgent first.
  static let states = ["blocked", "error", "working", "done"]
  var look: Look { didSet { make() } }
  var all: [One] = [] { didSet { if all != oldValue { make() } } }
  var go: (Int) -> Void = { _ in }
  private let slide = Slide(), frames = [UIView(), UIView()]
  private var each: [Number] = [], shown: [One] = []
  init(look: Look) { self.look = look; super.init(frame: .zero); addSubview(slide); for one in frames { slide.addSubview(one); one.layer.borderWidth = 1 } }
  required init(coder: NSCoder) { fatalError() }
  private func make() {
    each.forEach { $0.removeFromSuperview() }; each = []; shown = []
    for one in frames { one.isHidden = all.count < 2; one.backgroundColor = look.tag; one.layer.borderColor = look.soft.cgColor; one.layer.cornerRadius = look.round }
    guard all.count > 1 else { return }
    for (n, one) in all.enumerated() {
      let number = Number("\(n + 1)", "column", one, look); number.addAction(UIAction { [weak self] _ in self?.go(n + 1) }, for: .touchUpInside); slide.addSubview(number); each.append(number)
    }
    setNeedsLayout()
  }
  var wide: CGFloat { each.isEmpty ? 0 : each.reduce(8) { $0 + $1.wide + 3 } }
  override func layoutSubviews() {
    super.layoutSubviews()
    var x = 0.0
    for one in each { one.frame = CGRect(x: x, y: 0, width: one.wide, height: bounds.height); x += one.wide + 3 }
    let same = slide.frame == bounds && shown == all; slide.frame = bounds; slide.contentSize = CGSize(width: x, height: bounds.height)
    if same { return }
    shown = all
    var runs: [CGRect] = [], beside = false
    for (one, its) in zip(each, all) { if its.seen { if beside { runs[runs.count - 1] = runs.last!.union(one.frame) } else { runs.append(one.frame) } }; beside = its.seen }
    for (n, one) in frames.enumerated() { one.frame = n < runs.count ? runs[n].insetBy(dx: 0, dy: 4) : .zero }
    if let first = runs.last { slide.scrollRectToVisible(first.insetBy(dx: -14, dy: 0), animated: false) }
  }
}

/// A thin bar with the letters of windows that are out of view. A letter shows the state of its program, and a tap goes to its window.
final class Others: UIView {
  struct One: Equatable { let id: String, letter: String, state: String? }
  var look: Look { didSet { make() } }
  var all: [One] = [] { didSet { if all != oldValue { make() } } }
  var go: (String) -> Void = { _ in }
  var high: CGFloat { all.isEmpty ? 0 : 34 }
  private let slide = Slide(), lines = [UIView(), UIView()]
  private var each: [Number] = []
  init(look: Look) { self.look = look; super.init(frame: .zero); addSubview(slide); for one in lines { addSubview(one) }; make() }
  required init(coder: NSCoder) { fatalError() }
  private func make() {
    backgroundColor = look.column; for one in lines { one.backgroundColor = look.line }
    each.forEach { $0.removeFromSuperview() }
    each = all.map { one in
      let letter = Number(one.letter, "letter", Numbers.One(state: one.state, seen: false, empty: false), look); letter.addAction(UIAction { [weak self] _ in self?.go(one.id) }, for: .touchUpInside); slide.addSubview(letter); return letter
    }
    setNeedsLayout()
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    var x = 8.0
    for one in each { one.frame = CGRect(x: x, y: 0, width: max(one.wide, 34), height: bounds.height); x += max(one.wide, 34) + 3 }
    slide.frame = bounds; slide.contentSize = CGSize(width: x, height: bounds.height)
    lines[0].frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1); lines[1].frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
  }
}

/// The number of a column, or the letter of a window. It takes a touch on the full height of the tag. The state has the form of static/style.css: filled if a program waits for the
/// person, a line with dashes below while one works, a full line after its end, and a wave after an error. The number of an empty column is dim.
private final class Number: UIControl {
  let wide: CGFloat
  private let words = UILabel(), back = UIView(), mark = CAShapeLayer(), sign: String?
  init(_ name: String, _ kind: String, _ one: Numbers.One, _ look: Look) {
    let blocked = one.state == "blocked"; sign = one.state
    words.text = name; words.font = look.mono; words.textAlignment = .center; words.textColor = blocked ? look.paper : one.empty ? look.soft.withAlphaComponent(0.5) : one.seen ? look.ink : look.soft
    wide = max(words.intrinsicContentSize.width.rounded(.up) + 16, 26)
    super.init(frame: .zero)
    back.isUserInteractionEnabled = false; back.layer.cornerRadius = look.round; back.backgroundColor = blocked ? look.gone : nil
    mark.fillColor = nil; mark.lineWidth = sign == "error" ? 1.5 : 2; mark.strokeColor = (sign == "error" ? look.gone : look.link).cgColor
    if sign == "working" { mark.lineDashPattern = [3, 2] }
    addSubview(back); layer.addSublayer(mark); addSubview(words)
    isAccessibilityElement = true; accessibilityTraits = one.seen ? [.button, .selected] : .button; accessibilityLabel = "\(kind.capitalized) \(name)" + (sign.map { ", \($0)" } ?? (one.empty ? ", empty" : "")); accessibilityIdentifier = "\(kind) \(name)"
  }
  required init?(coder: NSCoder) { fatalError() }
  override var isHighlighted: Bool { didSet { words.alpha = isHighlighted ? 0.5 : 1 } }
  override func layoutSubviews() {
    super.layoutSubviews()
    words.frame = bounds; back.frame = bounds.insetBy(dx: 4, dy: 7)
    let line = UIBezierPath(), left = bounds.midX - 6.5, y = bounds.maxY - 8
    if ["working", "done"].contains(sign) { line.move(to: CGPoint(x: left, y: y)); line.addLine(to: CGPoint(x: left + 13, y: y)) }
    if sign == "error" { line.move(to: CGPoint(x: left, y: y)); for n in 1...4 { let to = left + 13 * CGFloat(n) / 4; line.addQuadCurve(to: CGPoint(x: to, y: y), controlPoint: CGPoint(x: to - 13 / 8, y: y + (n % 2 == 0 ? 3 : -3))) } }
    mark.path = line.cgPath
  }
}

/// The list below a tag: a tap on a line chooses it.
final class Choices: UIScrollView {
  var look: Look { didSet { shown = [] } }
  private var shown: [Message.Choice] = [], chosen = 0, lines: [Line] = []
  private weak var tag_: Tag?
  init(look: Look) { self.look = look; super.init(frame: .zero); isHidden = true; bounces = false; contentInsetAdjustmentBehavior = .never; accessibilityIdentifier = "choices" }
  required init?(coder: NSCoder) { fatalError() }
  override func touchesShouldCancel(in view: UIView) -> Bool { true }
  /// Shows the list of `tag` below it, or above it if there is more space, in the part `place` of `page`. Without a tag or a list, it shows nothing.
  func stand(_ tag: Tag?, in place: CGRect, of page: UIView) {
    guard let tag, tag.lists, !tag.choices.isEmpty else { isHidden = true; shown = []; return }
    let anew = tag !== tag_ || shown != tag.choices || chosen != tag.chosen
    if anew { (tag_, shown, chosen) = (tag, tag.choices, tag.chosen); make() }
    let high = max(look.tall + 18, 40), full = high * CGFloat(lines.count), its = tag.convert(tag.bounds, to: page), foot = max(its.maxY + 1, place.minY)
    let below = max(place.maxY - foot, 0), above = max(its.minY - 1 - place.minY, 0), up = full > below && above > below, size = min(full, up ? above : below)
    isHidden = false; backgroundColor = look.tag
    frame = CGRect(x: place.minX, y: up ? its.minY - 1 - size : foot, width: place.width, height: size); contentSize = CGSize(width: place.width, height: full)
    for (n, one) in lines.enumerated() { one.frame = CGRect(x: 0, y: high * CGFloat(n), width: place.width, height: high) }
    // The person can scroll the list, so only a new one moves to its chosen line.
    if anew { contentOffset = .zero }
    if anew, lines.indices.contains(chosen - 1) { scrollRectToVisible(lines[chosen - 1].frame, animated: false) }
  }
  private func make() {
    lines.forEach { $0.removeFromSuperview() }
    lines = shown.enumerated().map { n, one in
      let line = Line(one, chosen: n + 1 == chosen, look); line.addAction(UIAction { [weak self] _ in self?.tag_?.pick(n + 1) }, for: .touchUpInside); addSubview(line); return line
    }
  }
  private final class Line: UIControl {
    private let words = UILabel(), note = UILabel(), under = UIView(), plain: UIColor?
    private let look: Look
    init(_ one: Message.Choice, chosen: Bool, _ look: Look) {
      self.look = look; plain = chosen ? look.pick : nil; super.init(frame: .zero)
      words.text = one.text; words.font = look.mono; words.textColor = one.here == true ? look.link : look.ink; words.lineBreakMode = .byTruncatingMiddle
      note.text = one.note; note.font = look.mono; note.textColor = look.soft; note.textAlignment = .right
      backgroundColor = plain; under.backgroundColor = look.line; for one in [words, note, under] { addSubview(one) }
      isAccessibilityElement = true; accessibilityTraits = chosen ? [.button, .selected] : .button; accessibilityLabel = one.text; accessibilityValue = one.note
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isHighlighted: Bool { didSet { backgroundColor = isHighlighted ? look.pick : plain } }
    override func layoutSubviews() {
      super.layoutSubviews()
      let right = min(note.intrinsicContentSize.width, bounds.width * 0.4), pad = look.pad
      words.frame = CGRect(x: pad, y: 0, width: max(bounds.width - 2 * pad - right - (right > 0 ? 12 : 0), 0), height: bounds.height)
      note.frame = CGRect(x: bounds.width - pad - right, y: 0, width: right, height: bounds.height); under.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
    }
  }
}
