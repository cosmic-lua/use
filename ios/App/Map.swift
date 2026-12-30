import Host
import UIKit

/// All windows, small, each with its name. The windows themselves are shown, scaled down. This view lies above them, so nothing in a window reacts to a
/// touch. A tap on a window opens it, and a drag moves a window or a column. This is the form of `map` in static/app.js for the iPhone and the iPad. It
/// comes and goes at once, as all that a tap changes.
final class Map: UIView {
  private weak var page: Page?
  /// The height of the bar above a column, with its number, and the space between the windows of a phone.
  private static let bar = 24.0, gap = 28.0
  private struct Part { let id: String, column: Int, box: CGRect, name: String }
  /// The windows and the columns, with their places in this view.
  private var windows: [Part] = [], columns: [Part] = []
  private var mark: CGRect?, held: Part?, ghost: UIView?
  /// The call for a drag that has ended. What was dragged stays where the person left it until the program has moved it.
  private var dropped: Int?

  init(_ page: Page) {
    self.page = page; super.init(frame: .zero)
    isOpaque = false; backgroundColor = .clear; contentMode = .redraw; accessibilityIdentifier = "map"
    addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    let drag = UIPanGestureRecognizer(target: self, action: #selector(dragged)); drag.maximumNumberOfTouches = 1; addGestureRecognizer(drag)
  }
  required init?(coder: NSCoder) { fatalError() }

  /// Places the windows of all columns in `place`, in the order of the numbers of the columns, and scales them. The page calls this in place of its own layout.
  /// On a phone, which is `small`, each window has the size of the page.
  func stand(in place: CGRect, small: Bool, _ strip: Strip, _ views: [(column: ColumnView, windows: [WindowView])]) {
    frame = place
    let room = place.size, gap = small ? Self.gap : 0
    let sizes: [CGSize] = views.enumerated().map { n, one in small ? CGSize(width: room.width, height: (room.height + gap) * CGFloat(max(one.windows.count, 1)) - gap) : CGSize(width: strip.width(of: n).rounded(), height: room.height) }
    let wide = max(sizes.reduce(0) { $0 + $1.width } + gap * CGFloat(max(sizes.count - 1, 0)), 1), high = max(sizes.map(\.height).max() ?? 1, 1)
    let size = max(min((room.width - 24) / wide, (room.height - Self.bar - 24) / high, 0.85), 0.01)
    var x = (room.width - wide * size) / 2; let y = Self.bar + (room.height - Self.bar - high * size) / 2
    windows = []; columns = []
    for (n, (column, all)) in views.enumerated() {
      let its = sizes[n], box = CGRect(x: x, y: y, width: its.width * size, height: its.height * size)
      column.isHidden = false; column.small = small && !all.isEmpty
      column.bounds = CGRect(origin: .zero, size: its); column.center = CGPoint(x: box.midX, y: box.midY); column.transform = CGAffineTransform(scaleX: size, y: size)
      all.forEach { $0.isHidden = false }
      if !small { all.forEach { $0.widen(its.width) } }
      let heights = small ? all.map { _ in room.height } : divided(room.height - column.barHeight(in: its.width), shares: strip.columns[n].windows.map(\.size), least: Strip.lowest, most: all.map { $0.most }).map { CGFloat($0) }
      column.stand(all, heights, line: false, map: gap)
      for one in all { let its = one.frame.offsetBy(dx: column.rows.frame.minX, dy: column.rows.frame.minY); windows.append(Part(id: one.id, column: n, box: CGRect(x: x + its.minX * size, y: y + its.minY * size, width: its.width * size, height: its.height * size), name: one.name)) }
      columns.append(Part(id: column.id, column: n, box: box, name: String(n + 1))); x += box.width + gap * size
    }
    // The program can close what the finger holds.
    if let id = held?.id, !(windows + columns).contains(where: { $0.id == id }) { ends() }
    accessibilityElements = windows.map { part in
      let one = UIAccessibilityElement(accessibilityContainer: self); one.accessibilityLabel = part.name; one.accessibilityIdentifier = "map \(part.name)"; one.accessibilityTraits = .button; one.accessibilityFrameInContainerSpace = part.box; return one
    }
    setNeedsDisplay()
  }

  override func draw(_: CGRect) {
    guard let page else { return }
    let look = page.look
    for one in columns {
      let box = CGRect(x: one.box.minX, y: one.box.minY - 21, width: one.box.width, height: 18).insetBy(dx: 0.5, dy: 0.5), edge = UIBezierPath(roundedRect: box, cornerRadius: 3), words = NSAttributedString(string: one.name, attributes: [.font: look.mono.withSize(12), .foregroundColor: look.ink]), size = words.size()
      look.tag.setFill(); edge.fill(); look.line.setStroke(); edge.stroke(); words.draw(at: CGPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
    }
    for one in windows {
      let bright = one.id == page.current?.id, edge = UIBezierPath(rect: one.box); (bright ? look.link : look.line).setStroke(); edge.lineWidth = bright ? 2 : 1; edge.stroke()
      if one.name.isEmpty { continue }
      // A narrow window has only the last part of its path.
      let font = look.mono.withSize(min(look.mono.pointSize, 13)), all = { NSAttributedString(string: $0, attributes: [.font: font, .foregroundColor: look.ink]) }, most = one.box.width * 0.96, full = all(one.name)
      let words = full.size().width + 12 <= most ? full : all(one.name.split(separator: "/").last.map(String.init) ?? one.name), size = words.size(), wide = min(size.width + 12, most), high = min(24, one.box.height)
      let back = CGRect(x: one.box.midX - wide / 2, y: one.box.midY - high / 2, width: wide, height: high), plate = UIBezierPath(roundedRect: back, cornerRadius: look.round), side = min(6, wide / 8)
      look.tag.setFill(); plate.fill(); look.line.setStroke(); plate.stroke()
      words.draw(with: CGRect(x: back.minX + side, y: back.midY - size.height / 2, width: back.width - 2 * side, height: size.height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
    }
    if let mark { look.link.setFill(); UIBezierPath(roundedRect: mark, cornerRadius: 2).fill() }
  }

  /// Returns the window or the column at a point. The bar of a column belongs to it.
  private func hit(_ point: CGPoint) -> Part? {
    windows.first { $0.box.contains(point) } ?? columns.first { CGRect(x: $0.box.minX, y: $0.box.minY - Self.bar, width: $0.box.width, height: $0.box.height + Self.bar).contains(point) }
  }
  /// Returns the id of the window or the column at a point.
  func part(at point: CGPoint) -> String? { hit(point)?.id }
  @objc private func tapped(_ tap: UITapGestureRecognizer) { page?.unmap(part(at: tap.location(in: self))) }

  /// The place for `part` at `point`: the number of its new column and its place there, or its new number, and a line that marks it.
  private func place(_ part: Part, _ point: CGPoint) -> (column: Int, at: Int, mark: CGRect)? {
    if columns.contains(where: { $0.id == part.id }) {
      let all = columns.filter { $0.id != part.id }, at = all.filter { point.x > $0.box.midX }.count, side = at < all.count ? all[at].box.minX : all.last?.box.maxX ?? 0
      return (at, 0, CGRect(x: side - 2, y: part.box.minY, width: 4, height: bounds.height - 2 * part.box.minY + Self.bar))
    }
    let far = { (one: Part) in max(one.box.minX - point.x, point.x - one.box.maxX, 0) }
    guard let to = columns.min(by: { far($0) < far($1) }) else { return nil }
    let all = windows.filter { $0.column == to.column && $0.id != part.id }, at = all.filter { point.y > $0.box.midY }.count
    return (to.column, at, CGRect(x: to.box.minX, y: (at < all.count ? all[at].box.minY : all.last?.box.maxY ?? to.box.minY) - 2, width: to.box.width, height: 4))
  }
  @objc private func dragged(_ pan: UIPanGestureRecognizer) {
    let at = pan.location(in: self), by = pan.translation(in: self)
    if pan.state == .began, let part = hit(CGPoint(x: at.x - by.x, y: at.y - by.y)) {
      ends(); held = part; ghost = page?.shape(of: part.id)?.snapshotView(afterScreenUpdates: false)
      if let ghost { ghost.alpha = 0.8; ghost.layer.borderColor = page?.look.link.cgColor; ghost.layer.borderWidth = 1; addSubview(ghost) }
    }
    guard let held else { return }
    let to = place(held, at)
    switch pan.state {
    case .began, .changed: ghost?.frame = held.box.offsetBy(dx: by.x, dy: by.y); mark = to?.mark; setNeedsDisplay()
    case .ended:
      guard let page, let to else { return ends() }
      // The place is among the others there, from 1.
      page.write("\(held.id)/ctl", columns.contains { $0.id == held.id } ? "move \(to.column + 1)" : "move \(columns[to.column].id) \(to.at + 1)")
      dropped = page.calls; self.held = nil; mark = nil; setNeedsDisplay()
    default: ends()
    }
  }
  private func ends() { ghost?.removeFromSuperview(); ghost = nil; held = nil; mark = nil; dropped = nil; setNeedsDisplay() }
  /// The program has sent a layout, or it has done the call `n`.
  func drops(_ n: Int = .max) { if let dropped, n >= dropped { ends() } }
}

/// The box at the start of a tag, with the number of the column or the letter of the window. That of a window shows the state of its program, with the forms of
/// static/style.css.
final class Handle: UIControl {
  var look: Look { didSet { setNeedsDisplay() } }
  var label = "" { didSet { if label != oldValue { accessibilityValue = label; setNeedsDisplay() } } }
  /// The state of the program, and the words for it.
  var state: String? { didSet { if state != oldValue { setNeedsDisplay() } } }
  var about = "" { didSet { if about != oldValue { accessibilityHint = about.isEmpty ? nil : about } } }
  /// The width of the box with the space around it.
  static let wide = 36.0
  init(look: Look) { self.look = look; super.init(frame: .zero); isOpaque = false; backgroundColor = .clear; contentMode = .redraw; isAccessibilityElement = true; accessibilityTraits = .button; accessibilityLabel = "Handle"; accessibilityIdentifier = "handle" }
  required init?(coder: NSCoder) { fatalError() }
  override var isHighlighted: Bool { didSet { setNeedsDisplay() } }
  override func draw(_: CGRect) {
    let words = NSAttributedString(string: label, attributes: [.font: look.face(11, bold: true, mono: true), .foregroundColor: state == "blocked" ? look.paper : look.ink]), size = words.size(), wide = max(18, size.width + 8)
    let box = CGRect(x: 12, y: ((look.tall + 14 - 18) / 2).rounded(), width: min(wide, bounds.width - 14), height: 18).insetBy(dx: 0.5, dy: 0.5)
    (state == "blocked" ? look.gone : look.paper).setFill(); UIRectFill(box); (isHighlighted ? look.link : state == "blocked" || state == "error" ? look.gone : look.soft).setStroke(); UIBezierPath(rect: box).stroke()
    words.draw(at: CGPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
    // A line on the lower edge: with gaps while the program works, full after its end, and as teeth after an error.
    guard let state, ["working", "done", "error"].contains(state), let context = UIGraphicsGetCurrentContext() else { return }
    let line = CGRect(x: box.minX - 0.5, y: box.maxY - 1.5, width: box.width + 1, height: 3); context.saveGState(); defer { context.restoreGState() }
    context.clip(to: line); look.tag.setFill(); UIRectFill(line); (state == "error" ? look.gone : look.link).setFill()
    if state == "done" { UIRectFill(line); return }
    for x in stride(from: line.minX, to: line.maxX, by: 6) {
      if state == "working" { UIRectFill(CGRect(x: x, y: line.minY, width: 4, height: 3)); continue }
      let tooth = UIBezierPath(); tooth.move(to: CGPoint(x: x, y: line.maxY)); tooth.addLine(to: CGPoint(x: x + 3, y: line.minY)); tooth.addLine(to: CGPoint(x: x + 6, y: line.maxY)); tooth.close(); tooth.fill()
    }
  }
}
