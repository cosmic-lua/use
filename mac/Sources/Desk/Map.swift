import AppKit
import Host

/// All windows, small, each with its name. The windows themselves are drawn, on a larger area that is scaled down. This view lies above them, so nothing in a
/// window reacts to the mouse. A press on a window opens it, and a drag moves a window or a column. This is the native form of `map` in static/app.js.
final class Map: NSView {
  private weak var page: Page?
  /// The height of the bar above a column, with its number.
  private static let bar = 22.0
  struct Part { let id: String, column: Int, box: NSRect, name: String }
  /// The windows and the columns, with their places in this view.
  private(set) var windows: [Part] = [], columns: [Part] = []
  private(set) var mark: NSRect?, over: String?, dragged: (id: String, by: NSPoint)?
  /// The call for a drag that has ended. What was dragged stays where the person left it until the program has moved it.
  private(set) var dropped: Int? { didSet { waits?(dropped != nil) } }
  /// Learns when a drag waits for the program, and when it does no more, to measure that time.
  var waits: ((Bool) -> Void)?
  /// The zoom goes from the page (0) to the map (1). `anchor` is the place on the page of the window from which it starts or at which it ends.
  private(set) var part = 1.0
  private var anchor: (id: String, box: NSRect)?, clock: Timer?
  private var closing = false
  /// The part to which the map zooms in when the program has brought it into view, and whether the person chose it.
  private(set) var goes: String?
  private var chosen = false
  /// The first column in view when the map opened, until a drag. If it is still there, the map closes to the same view.
  private var first: String?

  init(_ page: Page) {
    self.page = page; first = page.strip.first; super.init(frame: page.area.frame)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
  }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }

  /// Places all windows, in the order of the numbers of their columns, and scales them. The page calls this in place of its own layout.
  func stand() {
    guard let page else { return }
    let strip = page.strip, area = page.area, wide = strip.columns.indices.map { strip.width(of: $0).rounded() }, room = area.frame.size
    frame = area.frame; area.color = page.look.column
    let whole = max(wide.reduce(0, +), 1), size = max(min((room.width - 24) / whole, (room.height - Self.bar - 24) / max(room.height, 1), 0.85), 0.01)
    let small = NSRect(x: -(room.width / size - whole) / 2, y: -(Self.bar + (room.height - Self.bar - room.height * size) / 2) / size, width: room.width / size, height: room.height / size)
    windows = []; columns = []
    var x = 0.0
    for (n, column) in strip.columns.enumerated() {
      let all = column.windows.map { page.windows[$0.id]! }, above = page.columns[column.id]!.barHeight, sizes = divided(room.height - above, shares: column.windows.map(\.size), least: Strip.lowest, most: all.map { $0.most }); var y = above
      // The tag of the column is in the map too, scaled like the windows.
      let tag = page.columns[column.id]!; if tag.superview !== area { area.addSubview(tag) }
      tag.isHidden = false; tag.above.isHidden = true; tag.below.isHidden = true; tag.handle.label = String(n + 1); tag.place = NSRect(x: x + 1, y: 0, width: wide[n] - 1, height: room.height); tag.stand()
      for (k, one) in all.enumerated() {
        one.isHidden = false; one.frame = NSRect(x: x + 1, y: y.rounded(), width: wide[n] - 1, height: (y + sizes[k]).rounded() - y.rounded()); y += sizes[k]
        windows.append(Part(id: one.id, column: n, box: one.frame, name: String(one.tag_.text.prefix { !$0.isWhitespace && $0 != "|" })))
      }
      columns.append(Part(id: column.id, column: n, box: NSRect(x: x, y: 0, width: wide[n], height: room.height), name: String(n + 1))); x += wide[n]
    }
    // At the start of the zoom, the window of the anchor is where the page has it.
    let from = anchor.flatMap { at in (windows + columns).first { $0.id == at.id }.map { NSRect(x: $0.box.minX - at.box.minX, y: $0.box.minY - at.box.minY, width: room.width, height: room.height) } } ?? small
    let between = { (a: CGFloat, b: CGFloat) in a + (b - a) * self.part }
    let seen = NSRect(x: between(from.minX, small.minX), y: between(from.minY, small.minY), width: between(from.width, small.width), height: between(from.height, small.height))
    area.bounds = seen
    let zoom = room.width / seen.width
    let place = { (part: Part) in Part(id: part.id, column: part.column, box: NSRect(x: (part.box.minX - seen.minX) * zoom, y: (part.box.minY - seen.minY) * zoom, width: part.box.width * zoom, height: part.box.height * zoom), name: part.name) }
    windows = windows.map(place); columns = columns.map(place)
    if let dragged { for one in moving(dragged.id) { page.windows[one]?.frame.origin.x += dragged.by.x / zoom; page.windows[one]?.frame.origin.y += dragged.by.y / zoom }; page.columns[dragged.id]?.frame.origin.x += dragged.by.x / zoom; page.columns[dragged.id]?.frame.origin.y += dragged.by.y / zoom }
    area.needsDisplay = true; needsDisplay = true
  }
  /// The windows that move with the window or column `id`.
  private func moving(_ id: String) -> [String] { page?.strip.columns.first { $0.id == id }?.windows.map(\.id) ?? [id] }

  override func draw(_ dirty: NSRect) {
    guard let page, part == 1 else { return }
    let look = page.look, held = dragged.map { moving($0.id) + [$0.id] } ?? []
    func words(_ text: String, in box: NSRect, high: CGFloat) {
      let string = NSAttributedString(string: text, attributes: [.font: look.mono, .foregroundColor: look.ink]), size = string.size(), wide = min(size.width + 18, box.width * 0.96)
      let back = NSRect(x: box.midX - wide / 2, y: box.midY - high / 2, width: wide, height: high)
      look.tag.setFill(); let edge = NSBezierPath(roundedRect: back, xRadius: look.round, yRadius: look.round); edge.fill(); look.line.setStroke(); edge.stroke()
      string.draw(with: NSRect(x: back.minX + min(9, wide / 4), y: back.midY - size.height / 2, width: back.width - 2 * min(9, wide / 4), height: size.height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
    for one in columns where dragged?.id != one.id {
      let box = NSRect(x: one.box.minX, y: one.box.minY - 19, width: one.box.width, height: 16), edge = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3), name = NSAttributedString(string: one.name, attributes: [.font: look.bold, .foregroundColor: look.ink]), size = name.size()
      (over == one.id ? look.top : look.tag).setFill(); edge.fill(); look.line.setStroke(); edge.stroke()
      name.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
    }
    for one in windows {
      let box = held.contains(one.id) ? one.box.offsetBy(dx: dragged!.by.x, dy: dragged!.by.y) : one.box, bright = one.id == over || one.id == page.current?.id
      (bright ? look.link : look.line).setStroke(); let edge = NSBezierPath(rect: box); edge.lineWidth = bright ? 2 : 1; edge.stroke()
      if !one.name.isEmpty { words(one.name, in: box, high: min(26, max(box.height, 1))) }
    }
    if let mark { look.link.setFill(); NSBezierPath(roundedRect: mark, xRadius: 2, yRadius: 2).fill() }
  }

  /// Returns the window or the column at a point. The bar of a column belongs to it.
  private func hit(_ point: NSPoint) -> String? {
    windows.first { $0.box.contains(point) }?.id ?? columns.first { NSRect(x: $0.box.minX, y: $0.box.minY - Self.bar, width: $0.box.width, height: $0.box.height + Self.bar).contains(point) }?.id
  }
  override func mouseMoved(with event: NSEvent) { let now = hit(convert(event.locationInWindow, from: nil)); if now != over { over = now; needsDisplay = true } }
  override func mouseExited(with event: NSEvent) { over = nil; needsDisplay = true }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

  /// The place for the window or column `id` at `point`: the number of its new column and its place there, or its new number, and a line that marks it.
  private func place(_ id: String, _ point: NSPoint) -> (column: Int, at: Int, mark: NSRect) {
    if columns.contains(where: { $0.id == id }) {
      let all = columns.filter { $0.id != id }, at = all.filter { point.x > $0.box.midX }.count, side = at < all.count ? all[at].box.minX : all.last?.box.maxX ?? 0
      return (at, 0, NSRect(x: side - 2, y: columns[0].box.minY, width: 4, height: columns[0].box.height))
    }
    let far = { (one: Part) in max(one.box.minX - point.x, point.x - one.box.maxX, 0) }, to = columns.min { far($0) < far($1) }!
    let all = windows.filter { $0.column == to.column && $0.id != id }, at = all.filter { point.y > $0.box.midY }.count
    return (to.column, at, NSRect(x: to.box.minX, y: (at < all.count ? all[at].box.minY : all.last?.box.maxY ?? to.box.minY) - 2, width: to.box.width, height: 4))
  }
  /// Follows the mouse that was pressed: a click opens the window or column under it, and a drag moves it. Escape ends the drag.
  override func mouseDown(with event: NSEvent) {
    guard !closing, let page else { return }
    window?.makeFirstResponder(self); drops()
    guard let id = hit(convert(event.locationInWindow, from: nil)) else { return close() }
    let start = convert(event.locationInWindow, from: nil); var to: (column: Int, at: Int, mark: NSRect)?
    defer { if dropped == nil { dragged = nil }; mark = nil; page.needsLayout = true }
    while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .keyDown]) {
      // The program can close what is dragged.
      guard (windows + columns).contains(where: { $0.id == id }) else { return }
      if next.type == .keyDown { if next.keyCode == 53 { return }; continue }
      if next.type == .leftMouseUp { page.speed.hears(next); break }
      let at = convert(next.locationInWindow, from: nil)
      if to == nil && hypot(at.x - start.x, at.y - start.y) < 6 { continue }
      to = place(id, at); mark = to!.mark; dragged = (id, NSPoint(x: at.x - start.x, y: at.y - start.y)); NSCursor.closedHand.set()
      page.needsLayout = true; page.layoutSubtreeIfNeeded()
    }
    guard let to else { return close(id) }
    // The place is among the others there, from 1.
    page.write("\(id)/ctl", columns.contains { $0.id == id } ? "move \(to.column + 1)" : "move \(columns[to.column].id) \(to.at + 1)"); dropped = page.calls; first = nil
  }
  /// The program has sent a layout, or it has done the call `n`.
  func drops(_ n: Int = .max) { if let dropped, n >= dropped { self.dropped = nil; dragged = nil; page?.needsLayout = true } }
  override func keyDown(with event: NSEvent) { if event.keyCode == 53 { close() } else { super.keyDown(with: event) } }

  // MARK: The zoom

  /// Zooms out from the active window.
  func open(from one: WindowView) { anchor = (one.id, one.frame); go(from: 0, to: 1) }
  /// Zooms in to the window or column `id`, or back to the active window. The program first brings its column into view.
  func close(_ id: String? = nil) {
    guard !closing, let page else { return }
    if let to = id ?? page.current?.id, id != nil || page.strip.first != first, !page.shows(to) {
      goes = to; chosen = id != nil; page.write("\(to)/ctl", page.windows[to] == nil ? "show" : "focus"); return
    }
    zoom(id)
  }
  /// The program has brought the window or column `id` into view.
  func came(_ id: String) { let own = goes == id && !chosen; goes = nil; if !closing { zoom(own ? nil : id) } }
  private func zoom(_ id: String?) {
    guard let page else { return }
    closing = true; mark = nil; over = nil
    let to = id ?? page.current?.id
    // The page lays out its columns for a moment, which gives the place at which the zoom ends.
    page.map = nil; page.needsLayout = true; page.layoutSubtreeIfNeeded()
    anchor = to.flatMap { to in page.windows[to].map { (to, $0.frame) } ?? page.columns[to].map { (to, NSRect(x: $0.place.minX, y: 0, width: $0.place.width, height: page.area.frame.height)) } }
    page.map = self; page.needsLayout = true
    go(from: 1, to: anchor == nil ? 1 : 0) { [weak page, self] in
      removeFromSuperview(); page?.map = nil; page?.needsLayout = true; page?.layoutSubtreeIfNeeded()
      if let one = id.flatMap({ page?.windows[$0] }) { page?.jump(one) } else { page?.window?.makeFirstResponder(page?.current?.view) }
    }
  }
  private func go(from: Double, to: Double, then: @escaping () -> Void = {}) {
    let start = ProcessInfo.processInfo.systemUptime, time = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || from == to ? 0 : 0.22
    clock?.invalidate()
    let step = { [weak self] in
      guard let self else { return }
      let gone = time == 0 ? 1 : min((ProcessInfo.processInfo.systemUptime - start) / time, 1)
      self.part = from + (to - from) * gone * gone * (3 - 2 * gone); self.page?.needsLayout = true; self.page?.layoutSubtreeIfNeeded()
      if gone == 1 { self.clock?.invalidate(); self.clock = nil; then() }
    }
    let clock = Timer(timeInterval: 1 / 60, repeats: true) { _ in step() }
    self.clock = clock; RunLoop.main.add(clock, forMode: .common); step()
  }
}

extension Page {
  /// Shows the map, or closes it.
  func show_map() {
    if let map { return map.close() }
    guard let one = current.flatMap({ windows[$0.id] }) ?? first else { return }
    needsLayout = true; layoutSubtreeIfNeeded()
    let map = Map(self); self.map = map; addSubview(map, positioned: .above, relativeTo: nil); window?.makeFirstResponder(map); map.open(from: one)
  }
  /// Whether a window or a column is in view.
  func shows(_ id: String) -> Bool { windows[id].map(visible) ?? strip.seen.contains { strip.columns[$0].id == id } }
}
