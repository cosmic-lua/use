import Host
import Inside
import UIKit

/// Draws the windows that static/home/apps/windows/main.tl holds, and reports the actions of the person to it. The page has a tag and columns, a column has
/// a tag and windows, and a window has a tag and a body. The page makes no decisions about them. This is the form of static/app.js for the iPhone and the iPad.
final class Page: UIView, Owner, UIScrollViewDelegate, UIGestureRecognizerDelegate {
  let id = "page"
  var page: Page? { self }
  var active: Bool { true }
  private let root: URL, keys: Keychain
  /// The folder with cosmic and the files of the machine.
  let parts: URL
  private var machine: Machine?
  private(set) var look: Look
  /// The theme. The app keeps it, so that the next start has its colors at once.
  private var style: Style { didSet { if style != oldValue { UserDefaults.standard.set(try? JSONEncoder().encode(style), forKey: "theme") }; dress(); room() } }

  private var strip = Strip(), windows: [String: WindowView] = [:], columns: [String: ColumnView] = [:]
  /// The active window.
  private(set) weak var current: WindowView?
  private(set) lazy var tag_ = Tag(look: look, owner: self)
  private let bar = UIView(), under = UIView(), numbers: Numbers, status: Status, across = Pages()
  /// On a phone, the tag of the page is one row that moves to the side.
  private let slide = Slide()
  let drawings = Drawings()
  /// Covers the view that draws the pictures.
  private let cover = UIView()
  private var failure: Failure?
  private var map: Map?
  /// The list of the program below a tag, in which the person chooses.
  private let choices: Choices
  private var shortcuts: [String: String] = [:]
  /// The words of the tags of which the person has an own version. The program does them.
  private(set) var theirs: Set<String> = []
  /// The height of the part that the keyboard covers.
  var covered = 0.0
  /// Whether one window fills the page, as on a phone. static/style.css uses the same width.
  private var small: Bool { bounds.width <= 600 }

  /// The number of the last call, the last call of each path that the program has not processed, and the last one that it has.
  private var calls = 0, writing: [String: Int] = [:], seen = 0
  /// The number of jumps before this position.
  private var step = 0
  /// The number of the last swipe that the app has shown already. The layouts that come before its answer have an older view, so the last of them waits.
  private var sure = 0, later: [Message.Column]?
  /// How many windows a column shows.
  private var rows = 3
  private var rooming: Timer?, swiped = false

  init(root: URL, parts: URL, keys: Keychain) {
    self.root = root; self.parts = parts; self.keys = keys
    style = UserDefaults.standard.data(forKey: "theme").flatMap { try? JSONDecoder().decode(Style.self, from: $0) } ?? Style(); look = Look(style, dark: true); numbers = Numbers(look: look); status = Status(look: look); choices = Choices(look: look)
    super.init(frame: UIScreen.main.bounds)
    for one in [bar, slide, numbers, status, under, across, choices] { addSubview(one) }
    slide.addSubview(tag_)
    across.delegate = self
    let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched)); pinch.delegate = self; addGestureRecognizer(pinch); self.pinch = pinch
    let pan = UIPanGestureRecognizer(target: self, action: #selector(panned)); pan.maximumNumberOfTouches = 1; pan.delegate = self; across.addGestureRecognizer(pan); self.pan = pan
    let beside = Beside(); across.addGestureRecognizer(beside); beside.rests = { [weak self] in self?.rested($0) }; beside.begins = { [weak self] in self?.scrolls(from: $0) }; beside.moves = { [weak self] in self?.scrolled($0) }; beside.ends = { [weak self] in self?.scrolled($0, ends: true) }; beside.rested = { [weak self] in self?.halted.forEach { $0.isEnabled = true }; self?.halted = [] }
    status.follow = { [weak self] piece in
      guard let self, let to = piece.link else { return }
      if to.hasPrefix("!") { self.tag_.press(to.dropFirst().removingPercentEncoding ?? String(to.dropFirst())) } else { self.write("page/ctl", "plumb \(piece.open ?? WindowView.address(to))") }
    }
    numbers.go = { [weak self] in self?.go(column: $0) }
    drawings.stand(in: self); insertSubview(cover, at: 1); drawings.came = { [weak self] in self?.windows.values.forEach { $0.sheet.pictured() } }
  }
  required init?(coder: NSCoder) { fatalError() }

  // MARK: The machine

  /// Starts the machine. With `plain` it runs the original of each program.
  func start(plain: Bool = false) {
    failure?.removeFromSuperview(); failure = nil; folds(); lay([]); pictures = [:]; strip.first = nil
    (writing, calls, seen, step, sure, later) = ([:], 0, 0, 0, 0, nil); status.pieces = []; tag_.put("Loading cosmic"); tag_.words = []
    do {
      let machine = Machine(try Inside(root: root, parts: parts, plain: plain), first: "/boot/main.tl"); self.machine = machine
      machine.heard = { [weak self, weak machine] all in guard let self else { return }
        // A message can end this machine.
        for one in all where machine === self.machine { self.heard(one) }
        self.setNeedsLayout()
      }
      machine.keeps = { [keys] in try keys.keep($0, for: $1) }
      machine.failed = { [weak self, weak machine] why, faults in if let self, machine === self.machine { self.failed(why, faults) } }
      try machine.start(keys: keys.all()); room()
    } catch { failed("The machine did not start: \(error.localizedDescription)", "") }
  }
  /// Ends the machine, after its programs have stored their state.
  func stop() { let machine = machine; self.machine = nil; machine?.stop() }
  /// Says why there is no machine, and gives the ways to start it. A change of the person in one of the programs can be the reason, which the original programs can repair.
  private func failed(_ why: String, _ faults: String) {
    machine = nil; tag_.put(why); status.pieces = []; folds(); lay([]); failure?.removeFromSuperview()
    let view = Failure(look: look, faults: faults, [Piece(text: "Start again", link: "!again"), Piece(text: " "), Piece(text: "Use the original files", link: "!plain")]); failure = view; addSubview(view)
    view.start = { [weak self] plain in self?.start(plain: plain) }; setNeedsLayout()
  }

  /// Writes `data` to `path`, as a program does.
  /// `lines` is the number of lines that the person has ended in a text for a program, and `at` the cursor in a text with closed sections.
  func write(_ path: String, _ data: String, lines: Int = 0, at: Int? = nil) {
    calls += 1
    // A line of `ctl` does not change a text here, so it needs no confirmation.
    if !path.hasSuffix("/ctl") { writing[path] = calls }
    var more = lines > 0 ? ["lines": lines] : [:]; if let at { more["at"] = at }
    // The last update of the text in which the person made this change. The program keeps what others have added since.
    if path.hasSuffix("/body"), let on = windows[String(path.dropLast(5))]?.on { more["on"] = on }
    machine?.call(path, data, n: calls, more)
  }
  /// The box with the full time of a short one.
  weak var full: Full?
  /// Says something to the person in the tag of the page.
  private func say(_ text: String) { write("page/status", text) }
  /// The pictures in the texts, by path, with the version of each file. An SVG has its text.
  private var pictures: [String: (stamp: String, image: UIImage?, xml: String?)] = [:]
  /// Returns the picture in a file. If the file is new or has changed, requests it.
  func picture(_ file: String, _ stamp: String) -> UIImage? {
    let known = pictures[file]
    if known?.stamp != stamp { pictures[file] = (stamp, known?.image, known?.xml); write("page/ctl", "picture \(file)") }
    return known?.image ?? known?.xml.flatMap { drawings.picture($0, for: file) }
  }
  /// Stores a key of the person outside of the machine, and lets the programs of the machine use it.
  func keep(_ key: String, for host: String, then: () -> Void = {}) {
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
    do { try keys.keep(key, for: host); machine?.keep(key, for: host); then() } catch { say("This device could not store the key: \(error.localizedDescription)") }
  }

  private func heard(_ it: Message) {
    // A text that the person has changed since is outdated.
    if let file = ["tag": "tag", "body": "body", "more": "body", "cursor": it.body == true ? "body" : "tag"][it.kind], writing["\(it.id ?? "page")/\(file)"] != nil { return }
    let one = it.id.flatMap { windows[$0] }, column = it.id.flatMap { columns[$0] }, its = it.id == "page" ? tag_ : one?.tag_ ?? column?.tag_
    switch it.kind {
    case "did":
      seen = it.n ?? 0; writing = writing.filter { $0.value > seen }
      if let error = it.error { NSLog("%@", error) }
      if let rows = later, settled { later = nil; lay(rows) }
    case "ready": accessibilityIdentifier = "ready"
    case "keep": if let host = it.host, let key = it.key { keep(key, for: host) }
    case "restart": stop(); start()
    case "lock": say("This app cannot lock the machine yet")
    case "map": show_map()
    case "talk": say("This app cannot listen or speak yet")
    case "hush", "spoken", "level", "said": break

    case "layout":
      if settled { lay(it.columns ?? [], next: it.id) } else {
        later = it.columns
        // A new window gets its text next, so it must be there. The column in view stays that of the swipe.
        if writing["page/layout"] == nil { let first = strip.first; lay(it.columns ?? [], next: it.id, first: first) }
      }
    case "strip": rows = it.rows ?? rows
    case "tag":
      // A line that the program puts there was not typed now.
      if let its { let line = its.line; its.put(it.text ?? ""); if its.line != line { its.fresh = false } }
    case "words":
      let ranges = { (all: [[Int]]?) in (all ?? []).compactMap { $0.count == 2 && $0[0] <= $0[1] && $0[1] <= its!.content.length ? NSRange(location: $0[0], length: $0[1] - $0[0]) : nil } }
      if let its { its.dim = ranges(it.dim); its.words = ranges(it.ranges).filter { !its.dim.contains($0) } }
      one?.name = it.name ?? ""
    case "choices": its?.choices = it.choices ?? []; its?.chosen = it.at ?? 0; setNeedsLayout()
    case "status":
      if it.id == "page" { status.pieces = pieces(it.html ?? "") }
      if let id = it.id, let one = columns[id] { one.status.pieces = pieces(it.html ?? ""); setNeedsLayout() }
      if let one { one.status.pieces = pieces(it.html ?? ""); one.work = it.work ?? ""; one.says.pieces = (it.says ?? "").isEmpty ? [] : [Piece(text: it.says!)]; one.setNeedsLayout() }
    case "state": if let state = it.state { one?.take(state) }
    case "body":
      // The output of another run shows from its start, and the window follows it.
      if it.anew == true { one?.follows = true; one?.top = 0 }
      one?.set(it.text ?? "", n: it.n); room()
    case "more": one?.add(it.text ?? "", n: it.n); room()
    case "html": one?.draw(it.html ?? ""); room()
    case "times": windows.values.forEach { $0.sheet.tell(it.times?.all ?? [:]) }
    case "picture":
      if let file = it.name {
        let data = it.data.flatMap { Data(base64Encoded: $0) }, image = data.flatMap { UIImage(data: $0) }
        pictures[file]?.image = image; pictures[file]?.xml = image == nil ? data.flatMap { String(data: $0, encoding: .utf8) }.flatMap { $0.contains("<svg") ? $0 : nil } : nil
        windows.values.forEach { $0.sheet.pictured() }
      }
    case "marks": one?.mark(it.text ?? "")
    case "colors": one?.color(it.colors?.all, units: it.units)
    case "info": write("page/info", Facts.text("app for the iPhone and iPad", size: bounds.size, scale: Double(traitCollection.displayScale), disk: root.appendingPathComponent("disk"), locked: false, keys: keys.all().keys.filter { !$0.contains(" ") }.sorted()))
    case "sections": one?.outline(it.sections ?? [], units: it.units)
    case "finds": one?.found((it.ranges ?? []).filter { $0.count == 2 })
    case "theme": if let theme = it.theme { style = theme }
    case "shortcuts": shortcuts = it.shortcuts?.all ?? [:]; theirs = Set(it.own ?? [])

    case "focus": if let one { jump(one) }
    // The program has brought it into view.
    case "came": if map == nil { if let one, small { jump(one) } else { meet(one) } }
    case "show": if let one, let from = it.from, let to = it.to { if it.jump == true { jump(one) { one.show(from, to) } } else { one.show(from, to) } }
    case "select": if let from = it.from, let to = it.to { one?.chosen(from, to) }
    case "light": if let from = it.from, let to = it.to { one?.light(from, to) }
    case "latest": one?.latest()
    case "top": if let one { one.follows = false; one.top = 0; one.place() }
    case "cursor":
      // With a place, the cursor is in the text already.
      if let to = it.to { if it.body != true { its?.fresh = true }; if let text = it.body == true ? one?.body : its, text.isFirstResponder { text.selectedRange = NSRange(location: min(to, text.content.length), length: 0) } }
      else if let one, one.state.console { one.write(); one.follows = true }
      else { its?.focus() }
    case "place":
      guard let one, !(it.how == "lost" && current != nil), let place = it.data.flatMap({ try? JSONDecoder().decode(Where.self, from: Data($0.utf8)) }) else { return }
      if it.how == "before" { one.before = place } else if it.how == "lost", !visible(one) { write("\(one.id)/ctl", "focus") } else { one.restore(place) }
    case "back": back()
    case "act": one?.tag_.acts(it.how ?? "")
    // A command that needs the page. The words of a comment that the person types now belong to it.
    case "does": _ = its?.act(it.how ?? "", here: one?.asking != nil && its?.isFirstResponder == true, asked: true)
    case "entered": one?.entered(it.how ?? "", it.text ?? "")
    case "browse": if let url = it.text.flatMap(URL.init(string:)) { UIApplication.shared.open(url) }
    default: NSLog("the app does not know the message %@", it.kind)
    }
  }

  // MARK: Columns and windows

  /// Whether the program has answered all changes of the layout by the person.
  private var settled: Bool { seen >= sure && writing["page/layout"] == nil }
  /// Shows exactly the columns and windows that `rows` lists. The program says which of them are in view. With `next`, the next message goes to that part.
  private func lay(_ rows: [Message.Column], next: String? = nil, first: String? = nil) {
    let shown = rows.filter { $0.seen == true }; strip.columns = rows; strip.first = rows.first { $0.id == first }?.id ?? shown.first?.id ?? rows.first?.id
    // The program knows the width, so its shares hold as they are.
    strip.narrowest = 1; if !shown.isEmpty { strip.count = shown.count; strip.shares = shown.map { max($0.size, 0.0001) } }
    var left = Set(windows.keys).union(columns.keys)
    for row in rows {
      if columns[row.id] == nil { let one = ColumnView(id: row.id, page: self); columns[row.id] = one; across.addSubview(one) }
      left.remove(row.id)
      for its in row.windows {
        if windows[its.id] == nil { windows[its.id] = WindowView(id: its.id, page: self) }
        let one = windows[its.id]!, rows = columns[row.id]!.rows; if one.superview !== rows { rows.addSubview(one) }; one.how = its.how; left.remove(its.id)
      }
    }
    for id in left { windows.removeValue(forKey: id)?.removeFromSuperview(); columns.removeValue(forKey: id)?.removeFromSuperview() }
    if let one = current, windows[one.id] !== one { current = nil }
    room(); setNeedsLayout(); layoutIfNeeded(); leaves(); if next == nil { meet() }
  }
  func dress() {
    look = Look(style, dark: style.scheme == "dark" || (style.scheme != "light" && traitCollection.userInterfaceStyle == .dark))
    backgroundColor = look.top; cover.backgroundColor = look.top; bar.backgroundColor = look.top; under.backgroundColor = look.line; across.backgroundColor = look.paper; tag_.look = look; numbers.look = look; status.look = look; choices.look = look
    windows.values.forEach { $0.dress() }; columns.values.forEach { $0.dress() }; setNeedsLayout()
    window?.rootViewController?.setNeedsStatusBarAppearanceUpdate()
  }
  override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); setNeedsLayout(); room() }
  private var laid = CGSize.zero

  override func layoutSubviews() {
    super.layoutSubviews()
    let safe = safeAreaInsets, left = safe.left, wide = max(bounds.width - safe.left - safe.right, 1), right = min(status.wide, wide * 0.5), middle = min(numbers.wide, wide * (small ? 0.36 : 0.5))
    let free = max(wide - right - middle, 60), row = small ? max(tag_.row, free) : free, high = tag_.height(in: row) + 1, top = safe.top + high
    cover.frame = bounds; bar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: top); under.frame = CGRect(x: 0, y: top - 1, width: bounds.width, height: 1)
    slide.frame = CGRect(x: left, y: safe.top, width: free, height: high - 1); tag_.frame = CGRect(x: 0, y: 0, width: row, height: high - 1); slide.contentSize = tag_.frame.size
    if slide.contentOffset.x > row - free { slide.contentOffset.x = row - free }
    numbers.frame = CGRect(x: left + wide - right - middle, y: safe.top, width: max(middle - 8, 0), height: high - 1); status.frame = CGRect(x: left + wide - right, y: safe.top, width: max(right - 8, 0), height: high - 1)
    let room = CGSize(width: wide, height: max(bounds.height - top - covered, 0)), floor = covered > 0 ? 0 : safe.bottom
    across.stands { across.frame = CGRect(origin: CGPoint(x: left, y: top), size: room) }
    failure?.frame = across.frame
    choices.stand(holder(self) as? Tag, in: across.frame, of: self)
    if laid != room { laid = room; if machine != nil { write("page/room", json(space)) }; self.room() }
    strip.width = wide; strip.single = small
    for (n, column) in strip.columns.enumerated() { columns[column.id]!.handle.label = String(n + 1); for (k, one) in column.windows.enumerated() { windows[one.id]!.handle.label = letter(k) } }
    across.backgroundColor = map == nil ? look.paper : look.column
    if let map {
      across.stands { across.contentSize = room; across.contentOffset = .zero; across.isScrollEnabled = false }
      map.stand(in: across.frame, small: small, strip, strip.columns.map { (columns[$0.id]!, $0.windows.map { windows[$0.id]! }) })
    } else {
      for one in columns.values where !one.transform.isIdentity { one.transform = .identity }
      small ? alone(room, floor) : beside(room, floor)
    }
    let shown = strip.seen
    numbers.all = strip.columns.enumerated().map { n, column in
      let states = column.windows.compactMap { windows[$0.id]?.work }
      return Numbers.One(state: Numbers.states.first { states.contains($0) }, seen: shown.contains(n), empty: column.windows.isEmpty)
    }
  }
  /// One window fills the page. The columns stand beside each other, and a swipe moves between them.
  private func alone(_ room: CGSize, _ floor: CGFloat) {
    across.stands { across.contentSize = CGSize(width: room.width * CGFloat(strip.columns.count), height: room.height) }
    across.isScrollEnabled = strip.columns.count > 1
    for (n, column) in strip.columns.enumerated() {
      let view = columns[column.id]!, all = column.windows.map { windows[$0.id]! }
      view.isHidden = false; view.small = !all.isEmpty; view.frame = CGRect(x: room.width * CGFloat(n), y: 0, width: room.width, height: room.height)
      view.above.all = []; view.below.all = []; all.forEach { $0.isHidden = false; $0.rest(floor, bounces: false) }; view.stand(all, all.map { _ in room.height }, line: false)
    }
    if !across.busy { across.contentOffset = CGPoint(x: room.width * CGFloat(strip.at), y: 0) }
  }
  /// As many columns as fit stand beside each other, with their windows below each other.
  private func beside(_ room: CGSize, _ floor: CGFloat) {
    across.stands { across.contentSize = room; across.contentOffset = .zero }; across.isScrollEnabled = false
    let shown = strip.seen, widths = strip.widths; var x = 0.0
    for (n, column) in strip.columns.enumerated() where !shown.contains(n) { columns[column.id]!.isHidden = true }
    for (place, n) in shown.enumerated() {
      let column = strip.columns[n], width = place == shown.count - 1 ? room.width - x : widths[place].rounded(), view = columns[column.id]!, line = place > 0, wide = width - (line ? 1 : 0)
      let first = column.windows.firstIndex { $0.seen == true } ?? 0, last = column.windows.lastIndex { $0.seen == true } ?? column.windows.count - 1, its = column.windows.isEmpty ? [] : Array(column.windows[first...last]), all = its.map { windows[$0.id]! }
      let letters = { (from: Int, to: Int) -> [Others.One] in
        (from..<max(from, to)).map { n in let id = column.windows[n].id, work = self.windows[id]!.work; return Others.One(id: id, letter: letter(n), state: Numbers.states.contains(work) ? work : nil) }
      }
      view.above.all = letters(0, first); view.below.all = letters(last + 1, column.windows.count)
      for one in column.windows { let shows = its.contains { $0.id == one.id }; windows[one.id]!.isHidden = !shows; if !shows { windows[one.id]!.widen(wide) } }
      view.isHidden = false; view.small = false; view.frame = CGRect(x: x, y: 0, width: width, height: room.height)
      all.forEach { $0.widen(wide); $0.rest($0 === all.last && view.below.all.isEmpty ? floor : 0, bounces: true) }
      view.stand(all, divided(view.free(room.height, in: wide), shares: its.map(\.size), least: Strip.lowest, most: all.map { $0.most }).map { CGFloat($0) }, line: line)
      x += width
    }
  }
  /// The space for the columns, from which the program finds how many of them fit.
  private var space: [String: Any] { ["width": across.bounds.width, "least": look.style.number("column_width", 320), "single": small] }
  /// Reports the space, which the program uses to place a new window: the height of each column, and of the tag and the full text of each window.
  func room() {
    guard rooming == nil else { return }
    rooming = .scheduledTimer(withTimeInterval: 0.06, repeats: false) { [weak self] _ in
      guard let self else { return }
      self.rooming = nil; self.setNeedsLayout(); self.layoutIfNeeded()
      // The windows out of view get the width of the place where they would be, so that their heights are right.
      let shown = self.strip.seen
      for (n, column) in self.strip.columns.enumerated() where !self.small && !shown.contains(n) { column.windows.forEach { self.windows[$0.id]?.widen(self.strip.width(of: n).rounded()) } }
      let columns = self.strip.columns.enumerated().map { n, one in
        let view = self.columns[one.id]!, wide = self.strip.width(of: n) - (self.strip.at == n ? 0 : 1)
        return ["id": one.id, "height": self.small ? self.across.bounds.height : view.free(self.across.bounds.height, in: wide)] as [String: Any]
      }
      let all = self.windows.values.map { one in
        var its: [String: Any] = ["id": one.id, "tag": one.barHeight, "text": one.textHeight]
        if !self.small && self.map == nil && self.visible(one) { its["high"] = one.bounds.height }
        if !self.small && one.most.isFinite { its["most"] = one.most }
        return its
      }
      self.write("page/room", json(self.space.merging(["zone": TimeZone.current.identifier, "parts": columns + all]) { $1 }))
    }
  }

  // MARK: The view

  /// A tap or a command shows its result at once. Only a swipe moves the page.
  private func shift() { folds(); UIView.performWithoutAnimation { setNeedsLayout(); layoutIfNeeded() }; leaves() }
  /// A text that is not in view any more loses the cursor, and the keyboard goes.
  private func leaves() {
    guard !strip.columns.isEmpty, let one = holder(self), one !== self, one.isDescendant(of: across), let column = columns[strip.columns[strip.at].id] else { return }
    if !small {
      if let its = windows.values.first(where: { one.isDescendant(of: $0) }) { if !visible(its) { endEditing(true) } }
      else if !strip.seen.contains(where: { columns[strip.columns[$0].id].map { one.isDescendant(of: $0) } ?? false }) { endEditing(true) }
      return
    }
    if !one.isDescendant(of: last(strip.columns[strip.at]) ?? column) { endEditing(true) }
  }
  /// Moves the view by `by` columns.
  private func turn(by: Int) { write("page/ctl", "turn \(by)") }
  /// Whether a window is in view. On a phone, each one of the column is.
  func visible(_ one: WindowView) -> Bool { strip.seen.contains { strip.columns[$0].windows.contains { $0.id == one.id && (small || $0.seen == true) } } }
  /// Goes to the column with the number `n`, from 1: to the window in it where the person was last.
  func go(column n: Int) {
    guard strip.columns.indices.contains(n - 1) else { return }
    folds(); setNeedsLayout(); write("page/ctl", "column \(n)")
  }
  private func last(_ column: Message.Column) -> WindowView? {
    if let one = columns[column.id]?.last, column.windows.contains(where: { $0.id == one.id }) { return one }
    return column.windows.first.flatMap { windows[$0.id] }
  }
  /// Shows a window that the program has brought into view.
  func sees(_ one: WindowView) { if let n = strip.column(of: one.id) { columns[strip.columns[n].id]!.last = one; shift() } }
  /// If the active window left the view, makes a window in view active: `one`, or the last one of the person.
  private func meet(_ one: WindowView? = nil) {
    guard map == nil, let current, !visible(current) else { return }
    let all = strip.seen.compactMap { n -> WindowView? in
      let column = strip.columns[n]; if let one = last(column), visible(one) { return one }
      return column.windows.first { $0.seen == true }.flatMap { windows[$0.id] }
    }
    if let one = one.flatMap({ visible($0) ? $0 : nil }) ?? all.first { choose(one); one.place() }
  }
  /// Makes a window active.
  func choose(_ one: WindowView) {
    full?.removeFromSuperview()
    if current !== one {
      current?.saw(); let was = current; current = one
      // The keyboard belongs to the window that the person left.
      if let was, was.body.isFirstResponder || was.tag_.isFirstResponder { was.endEditing(true) }
      was?.tag_.color(); one.tag_.color()
      // The program goes to this window when the person comes back to its column.
      write("\(one.id)/ctl", "held \(json(one.dot))")
      if let n = strip.column(of: one.id) { columns[strip.columns[n].id]?.last = one }
    }
    one.saw()
  }
  /// Jumps to a window, which `go` shows. `Back` returns from there.
  func jump(_ to: WindowView, _ go: () -> Void = {}) {
    let from = current.flatMap { windows[$0.id] == nil ? nil : $0.position }
    sees(to); go(); choose(to)
    guard let from else { return }
    write("page/ctl", "jumped \(json(["n": step, "from": from, "to": to.position]))"); step += 1
  }
  func back() { if step > 0 { step -= 1; write("page/ctl", "go \(step)") } }

  // The person moved to another column or window by a swipe. The one in view is the active one.
  func scrollViewWillBeginDragging(_ view: UIScrollView) { (view as? Pages)?.begins() }
  func scrollViewWillEndDragging(_ view: UIScrollView, withVelocity speed: CGPoint, targetContentOffset to: UnsafeMutablePointer<CGPoint>) { if let view = view as? Pages { to.pointee = view.lifts(speed) } }
  func scrollViewDidEndDragging(_ view: UIScrollView, willDecelerate _: Bool) { if map == nil { (view as? Pages)?.ends { [weak self] in self?.stopped(view) } } }
  private func stopped(_ view: UIScrollView) {
    guard small, map == nil, !strip.columns.isEmpty else { return }
    func place(_ at: CGFloat, _ size: CGFloat, _ count: Int) -> Int { max(0, min(Int((at / max(size, 1)).rounded()), count - 1)) }
    if view === across {
      let n = place(view.contentOffset.x, view.bounds.width, strip.columns.count), by = n - strip.at
      if by != 0 { strip.first = strip.columns[n].id; turn(by: by); sure = calls }
    }
    else if let column = columns.values.first(where: { $0.rows === view }), let its = strip.columns.first(where: { $0.id == column.id }), !its.windows.isEmpty { column.last = windows[its.windows[place(view.contentOffset.y, view.bounds.height, its.windows.count)].id] }
    if let one = last(strip.columns[strip.at]) { choose(one); one.place() }
    setNeedsLayout(); leaves()
  }
  // MARK: The map

  /// Shows the map, or closes it.
  func show_map() {
    if map != nil { return unmap() }
    guard !strip.columns.isEmpty else { return }
    endEditing(true); full?.removeFromSuperview()
    let map = Map(self); self.map = map; insertSubview(map, aboveSubview: across); UIView.performWithoutAnimation { setNeedsLayout(); layoutIfNeeded() }
  }
  /// Closes the map, and shows the window or the column `id`, or the active window. The program first brings it into view.
  func unmap(_ id: String? = nil) {
    if let one = id.flatMap({ windows[$0] }) ?? (id == nil ? current.flatMap { visible($0) ? nil : $0 } : nil) { write("\(one.id)/ctl", "focus") }
    else if let id, let n = strip.column(of: id) { go(column: n + 1) } else { shift() }
  }
  private func folds() { map?.removeFromSuperview(); map = nil }
  /// Returns the view of a window or a column.
  func shape(of id: String) -> UIView? { windows[id] ?? columns[id] }
  /// Moves a window to a place in the column `column`, or a column to the number `column`.
  func move(_ id: String, _ column: Int, _ at: Int) {
    if windows[id] != nil {
      strip.move(window: id, into: column, at: at)
      if let n = strip.column(of: id), let k = strip.columns[n].windows.firstIndex(where: { $0.id == id }) { strip.columns[n].windows[k].seen = nil }
    } else { strip.move(column: id, to: column); strip.first = strip.columns[min(strip.at, max(strip.more, 0))].id }
    // The same places stay in view.
    for n in strip.columns.indices {
      let all = strip.columns[n].windows, many = small ? all.count : min(all.count, rows), from = min(all.firstIndex { $0.seen == true } ?? 0, all.count - many)
      strip.columns[n].seen = strip.seen.contains(n); for k in all.indices { strip.columns[n].windows[k].seen = k >= from && k < from + many }
    }
    setNeedsLayout(); keep()
  }
  /// Reports the columns, the windows and their sizes after the person changed them.
  private func keep() {
    room()
    let share = { (size: Double) in max(size, 0.001) }, seen = strip.seen, widths = strip.widths, all = max(widths.reduce(0, +), 1)
    write("page/layout", json(strip.columns.enumerated().map { n, one in
      let windows = one.windows.map { one in ["id": one.id, "size": share(one.size), "seen": one.seen == true].merging(one.how.map { ["how": $0] } ?? [:]) { $1 } as [String: Any] }
      return ["id": one.id, "size": share(seen.firstIndex(of: n).map { widths[$0] / all } ?? 0), "seen": seen.contains(n), "windows": windows] as [String: Any]
    }))
  }
  private var pinch: UIPinchGestureRecognizer?, fingers: [CGPoint] = []
  /// Two fingers that go together show the map, and two that go apart open the window under them. On the page both must move, because one finger that rests is
  /// another gesture (`Beside`).
  @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
    if pinch.state == .began { fingers = (0..<pinch.numberOfTouches).map { pinch.location(ofTouch: $0, in: self) } }
    guard halted.isEmpty, pinch.state == .changed, fingers.count == 2, pinch.numberOfTouches == 2 else { return }
    let now = (0..<2).map { pinch.location(ofTouch: $0, in: self) }, both = zip(fingers, now).allSatisfy { hypot($0.x - $1.x, $0.y - $1.y) > 10 }
    if map == nil, both, pinch.scale < 0.75 { fingers = []; show_map() }
    else if let map, pinch.scale > 1.3 { let at = pinch.location(in: map); fingers = []; unmap(map.part(at: at)) }
  }
  func gestureRecognizer(_ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer) -> Bool { one === pinch }

  private var pan: UIPanGestureRecognizer?
  override func gestureRecognizerShouldBegin(_ one: UIGestureRecognizer) -> Bool {
    guard one === pan, let pan else { return super.gestureRecognizerShouldBegin(one) }
    let way = pan.velocity(in: self); return !small && strip.more > 0 && abs(way.x) > abs(way.y)
  }
  /// On an iPad, a swipe to the side moves the view by one column.
  @objc private func panned(_ pan: UIPanGestureRecognizer) {
    if map != nil { return }
    if pan.state == .began { swiped = false }
    let way = pan.translation(in: self).x
    if !swiped && abs(way) > 60 { swiped = true; turn(by: way < 0 ? 1 : -1) }
  }

  // MARK: A finger that scrolls beside one that stays still

  /// The column where it scrolls, its windows on a phone, and whether the scroll has gone to another window.
  private var scroll: (column: String, rows: Pages?, done: Bool)?
  /// The text below the finger that stays still, and its cursor then.
  private var below: (text: Reader, at: Int, typed: Bool)?
  private func rested(_ at: CGPoint) {
    let text = windows.values.first { $0.window != nil && !$0.isHidden && $0.superview?.superview?.isHidden == false && $0.bounds.contains($0.convert(at, from: across)) }?.view
    below = text.flatMap { $0.selectedRange.length == 0 ? ($0, $0.selectedRange.location, $0.isFirstResponder) : nil }
  }
  /// The scrolls that iOS does, which stop for that time. iOS stops them only for the first swipe of the second finger.
  private var halted: [UIGestureRecognizer] = []
  private func scrolls(from at: CGPoint) {
    if halted.isEmpty {
      halted = ([across] + columns.values.map(\.rows) + windows.values.flatMap { [$0.body, $0.sheet] as [UIScrollView] }).map(\.panGestureRecognizer).filter(\.isEnabled)
      halted.forEach { $0.isEnabled = false }
    }
    // The finger that stays still has selected a word or moved the cursor, which is not what the person wants here.
    if let (text, at, typed) = below {
      for one in text.gestureRecognizers ?? [] where one.state == .began || one.state == .changed { one.isEnabled = false; one.isEnabled = true }
      let was = NSRange(location: min(at, text.content.length), length: 0); if text.selectedRange != was { text.selectedRange = was }
      if !typed && text.isFirstResponder { text.resignFirstResponder() }
    }
    let n = map != nil ? nil : small ? strip.columns.isEmpty ? nil : strip.at : strip.seen.first { columns[strip.columns[$0].id]!.frame.contains(at) }
    scroll = n.map { let id = strip.columns[$0].id; return (id, small ? columns[id]?.rows : nil, false) }
  }
  /// The finger has moved by `y` points down. On a phone, the windows follow it.
  private func scrolled(_ y: CGFloat, ends: Bool = false) {
    guard let its = scroll else { return }
    if let rows = its.rows {
      if ends { rows.leave(-y, 60) { [weak self] in self?.stopped(rows) } } else { rows.follow(-y) }
    } else if !its.done && abs(y) > 60, let n = strip.column(of: its.column) { scroll?.done = true; step(by: y < 0 ? 1 : -1, in: strip.columns[n]) }
    if ends { scroll = nil }
  }
  /// Goes to the next window below or above in `column`, and the program makes it larger. In a column that is not active, this is the window where the
  /// person was last.
  private func step(by: Int, in column: Message.Column) {
    guard let last = last(column) else { return }
    let all = column.windows, next = last === current ? all.firstIndex { $0.id == last.id }! + by : nil
    if let next, !all.indices.contains(next) { return }
    let one = next.map { windows[all[$0].id]! } ?? last
    choose(one); one.place(); write("\(one.id)/ctl", "raise")
  }

  // MARK: Keys

  /// Returns the view in `view` that has the keys.
  private func holder(_ view: UIView) -> UIView? {
    if view.isFirstResponder { return view }
    for one in view.subviews { if let found = holder(one) { return found } }
    return nil
  }
  /// Takes the keys if no text has them, so that the shortcuts of a keyboard still work.
  func rests() { DispatchQueue.main.async { if self.window != nil, self.holder(self) == nil { self.becomeFirstResponder() } } }
  /// Scrolls the cursor into view, above the keyboard.
  func shows() {
    if let text = holder(self) as? Reader { text.scrollRangeToVisible(text.selectedRange) } else if let field = holder(self) as? UITextField, let text = field.superview as? UIScrollView { text.scrollRectToVisible(field.frame.insetBy(dx: 0, dy: -16), animated: false) }
  }
  override var canBecomeFirstResponder: Bool { true }
  /// The person's file `shortcuts`, for a keyboard.
  override var keyCommands: [UIKeyCommand]? {
    if holder(self) is UITextField { return nil }
    let names = ["enter": "\r", "escape": UIKeyCommand.inputEscape, "tab": "\t", "backspace": "\u{8}", "arrowup": UIKeyCommand.inputUpArrow, "arrowdown": UIKeyCommand.inputDownArrow, "arrowleft": UIKeyCommand.inputLeftArrow, "arrowright": UIKeyCommand.inputRightArrow]
    let more: [String: UIKeyModifierFlags] = ["cmd": .command, "ctrl": .control, "alt": .alternate, "shift": .shift]
    return shortcuts.keys.map { name in
      var all = name.components(separatedBy: "+"); let key = all.removeLast()
      let one = UIKeyCommand(action: #selector(shortcut), input: names[key] ?? key, modifierFlags: all.reduce(into: []) { $0.formUnion(more[$1] ?? []) }, propertyList: name)
      one.wantsPriorityOverSystemBehavior = true; return one
    }
  }
  @objc private func shortcut(_ one: UIKeyCommand) {
    guard let name = one.propertyList as? String, let does = shortcuts[name] else { return }
    let tags = [tag_] + columns.values.map(\.tag_) + windows.values.map(\.tag_)
    (tags.first { $0.isFirstResponder } ?? current?.tag_ ?? tag_).key(does)
  }
}

/// What the page shows when there is no machine: the ways to start it, and what its programs wrote.
private final class Failure: UIView {
  var start: (_ plain: Bool) -> Void = { _ in }
  private let line: Status, text: Text
  init(look: Look, faults: String, _ ways: [Piece]) {
    line = Status(look: look); text = Text(look: look)
    super.init(frame: .zero)
    accessibilityIdentifier = "failure"; backgroundColor = look.paper; text.isEditable = false; text.put(faults); line.pieces = ways
    line.follow = { [weak self] piece in self?.start(piece.link == "!plain") }
    addSubview(line); addSubview(text)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layoutSubviews() { super.layoutSubviews(); line.frame = CGRect(x: 16, y: 8, width: min(line.wide, bounds.width - 32), height: 40); text.frame = CGRect(x: 16, y: 56, width: max(bounds.width - 32, 0), height: max(bounds.height - 56, 0)) }
}

/// A small box over a window with the time in full that the words at `box` show as a short one. It moves nothing.
final class Full: UIView {
  var time: Int
  let text: String, place: CGRect
  /// `time` is the place of the words in their text.
  init(_ text: String, time: Int, at box: CGRect, in window: UIView, _ look: Look) {
    self.time = time; self.text = text; place = box; super.init(frame: .zero)
    let words = UILabel(), space = 4.0; words.text = text; words.font = look.face(look.size * 0.82, bold: false, mono: false); words.textColor = look.text; words.numberOfLines = 0; words.accessibilityIdentifier = "full time"
    let size = words.sizeThatFits(CGSize(width: window.bounds.width - 2 * space - 18, height: .greatestFiniteMagnitude)), wide = size.width.rounded(.up) + 18, high = size.height.rounded(.up) + 10
    backgroundColor = look.paper; layer.borderColor = look.line.cgColor; layer.borderWidth = 1; layer.cornerRadius = look.round; layer.shadowOpacity = 0.25; layer.shadowRadius = 8; layer.shadowOffset = CGSize(width: 0, height: 4)
    words.frame = CGRect(x: 9, y: 5, width: wide - 18, height: high - 10); addSubview(words)
    let above = box.minY - space - high
    frame = CGRect(x: max(space, min(box.minX, window.bounds.width - wide - space)), y: above < space ? box.maxY + space : above, width: wide, height: high)
    window.addSubview(self)
  }
  required init?(coder: NSCoder) { fatalError() }
}
