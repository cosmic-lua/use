import AppKit
import Host
import UniformTypeIdentifiers

/// Draws the windows that static/home/apps/windows/main.tl holds, and reports the actions of the person to it. The page has a tag and columns, a column has
/// a tag and windows, and a window has a tag and a body. The page makes no decisions about them. This is the native form of static/app.js.
public final class Page: NSView, Owner, Stage {
  public let id = "page"
  var page: Page? { self }
  var active: Bool { false }
  /// The machine and its environment.
  public let session: Session
  /// Gives the key of this app for the computer of the person.
  private let pass: Seal
  /// Asks the person for the code that `cosmic machine --page` printed. Returns nil if they cancel.
  public lazy var code: @MainActor () async -> String? = { [weak self] in await self?.asksCode() }
  private(set) var look: Look
  /// The theme. The app keeps it, so that the next start has its colors at once.
  public var style: Style { didSet { dress(); room() } }

  /// When other columns come into view, the place from which the pointer came is another part of the page.
  var strip = Strip() { didSet { if strip.first != oldValue.first { hand.forget() } } }
  private(set) var windows: [String: WindowView] = [:], columns: [String: ColumnView] = [:]
  /// The active window, and the number of the last call that named it.
  private(set) weak var current: WindowView?
  private var chose = 0
  private(set) lazy var tag_ = Tag(look: look, owner: self)
  let area = Plain()
  /// The map of all windows, while it is open.
  var map: Map?
  let bar = Plain()
  private let under = Plain()
  let numbers: Numbers
  let status: Status
  private var failure: Failure?
  /// What the programs of a machine that failed wrote.
  public var faults: String { failure?.faults ?? "" }
  /// The sign of work in the middle of the page, while the machine starts and has no windows yet.
  private var dawn: Orbit?
  /// The lines between the columns and between the windows.
  private(set) var edges: [Edge] = []
  private var shortcuts: [String: String] = [:]
  /// The words of the tags of which the person has an own version. The program runs them.
  private(set) var theirs: Set<String> = []
  public var ready: Bool { session.ready }
  /// How many machines this page has started.
  public var starts: Int { session.starts }
  /// The name of the open environment.
  public var named: String { session.opened.name }
  /// The number of the last call, and the last one that the program has processed.
  var calls: Int { session.calls }
  var seen: Int { session.seen }
  private var rooming: Timer?, swipe = (x: 0.0, y: 0.0, done: false, at: 0.0, on: false)
  /// How far the view is from its place, in points to the right, and the move there. The columns follow a scroll with resistance, and go to their places after it.
  private(set) var slide = 0.0
  private let glide = Glide()
  /// The windows of a column that a scroll changes: their heights before it, and the part of the way to the new ones.
  private var grows: (column: String, from: [String: Double], part: Double)?, climb = Glide(), ends: Timer?
  /// Whether nothing moves.
  var rests: Bool { slide == 0 && grows == nil }
  /// Gives the windows of a column that a scroll changes their new heights at once.
  func lands() { if grows != nil { climb.stop(); grows = nil; needsLayout = true; room() } }
  /// What the numbers of the columns and the letters of the windows show, by the ids of these.
  private var signs_: [String: Message.Sign] = [:]
  /// The drag of a handle or a line that goes on now.
  private var dragging: Drag?
  /// The number of the call that ended the last drag. What the app shows before is not the layout of the program yet.
  private var settles = 0
  /// Counts the layouts of the program, without those that only answer a drag. A drag goes on from a new one, because it can name other windows.
  private var layouts = 0

  public init(_ name: String, of folders: Folders, seal: Seal, pass: Seal, environment: @escaping (_ name: String) -> Environment) {
    session = Session(name, of: folders, seal: seal, able: ["Draw", "Keys", "Lock", "Screen", "Tailnet"], environment: environment); self.pass = pass
    style = Style()
    look = Look(style, dark: true); numbers = Numbers(look: look); status = Status(look: look)
    super.init(frame: .zero)
    session.stage = self
    for one in [bar, tag_, numbers, status, under, area] { addSubview(one) }
    status.follow = { [weak self] piece, _ in
      guard let self, let to = piece.press ?? piece.open else { return }
      self.hand.asks((self.id, to))
      if piece.press != nil { self.tag_.press(to) } else { self.write("page/ctl", "plumb \(to)") }
    }
    numbers.go = { [weak self] in self?.go(column: $0) }
    numbers.swaps = { [weak self] from, to in if let self, case let all = self.strip.columns, all.indices.contains(from - 1), all.indices.contains(to - 1) { self.write("\(all[from - 1].id)/ctl", "swap \(all[to - 1].id)") } }
    dress()
  }
  required init?(coder: NSCoder) { fatalError() }
  public override var isFlipped: Bool { true }

  let hand = Hand()
  /// The keys and the button of the mouse that are down now. The test puts others here.
  var buttons: (keys: () -> NSEvent.ModifierFlags, button: () -> Bool) = ({ NSEvent.modifierFlags }, { NSEvent.pressedMouseButtons & 1 == 1 })
  /// A press begins, anywhere.
  func clicked() { full.pressed(); hand.clicked() }
  /// The list below `Go` and `Do`.
  let list = Choices()
  /// The box with the full time.
  let full = Full()
  /// Records how long things take. The machine keeps the records.
  private(set) lazy var speed = Speed(self, disk: { [weak self] in self?.session.opened.places.disk }) { [weak self] records in
    guard let machine = self?.session.machine else { return false }
    machine.call("page/measure", records, n: 0); return true
  }

  // MARK: The machine

  public func start(plain: Bool = false) { session.start(plain: plain) }
  public func stop() { session.stop() }
  public func blank(_ words: String) {
    (chose, settles) = (0, 0); failure?.removeFromSuperview(); failure = nil; map?.removeFromSuperview(); map = nil; lay([]); climbs = nil; dawn?.removeFromSuperview(); dawn = nil; pictures = pictures.mapValues { ("", $0.image) }
    status.pieces = []; tag_.put(words); tag_.takes(words: [], dim: [], lit: [], rest: nil)
  }
  public func ended(_ why: String, _ faults: String, _ ways: [Piece]) {
    blank(why); needsLayout = true
    let view = Failure(look: look, faults: faults, ways); failure = view; addSubview(view)
    view.go = { [weak self] in self?.session.goes($0) }
  }
  public func heard() { needsLayout = true }
  public func passes(_ step: Session.Step) {
    switch step {
    case .starts: window?.title = named.isEmpty ? "cosmic" : "\(named) - cosmic"; speed.starting()
    case .confirmed(let seconds): speed.confirmed(seconds)
    case .runs: loads(); speed.running(); room()
    case .ready: speed.ready()
    case .ends: speed.records.flush()
    case .switched: pictures = [:]
    }
  }

  /// Writes `data` to `path`, as a program does.
  /// `lines` is the number of lines that the person has ended in a text for a program.
  func write(_ path: String, _ data: String, lines: Int = 0, at: Int? = nil) {
    speed.sends(calls + 1, path, data)
    session.write(path, data, lines: lines, at: at, on: windows[String(path.prefix { $0 != "/" })]?.on)
  }
  /// The pictures in the texts, by path, with the version of each file.
  private var pictures: [String: (stamp: String, image: Picture?)] = [:]
  /// Returns the picture in a file. If the file is new or has changed, requests it.
  func picture(_ file: String, _ stamp: String) -> Picture? {
    let known = pictures[file]; if known?.stamp == stamp { return known?.image }
    pictures[file] = (stamp, known?.image); write("page/ctl", "picture \(file)"); return known?.image
  }
  /// Takes the bytes of the picture in a file.
  private func took(_ file: String, _ data: Data?) {
    pictures[file]?.image = data.flatMap { Picture($0) { [weak self] one in self?.windows.values.forEach { $0.sheet.moved(one) } } }
    windows.values.forEach { $0.sheet.pictured(file) }
  }
  /// Whether the program has processed all that the person did.
  public var settled: Bool { seen == calls && rests }
  public func hear(_ it: Message) { speed.draws(it.kind.rawValue) { take(it) } }
  private func take(_ it: Message) {
    let one = it.id.flatMap { windows[$0] }, column = it.id.flatMap { columns[$0] }, its = it.id == "page" ? tag_ : one?.tag_ ?? column?.tag_
    switch it.kind {
    case .did:
      speed.did(seen, it.took ?? 0); dragging?.did(seen); if settles > 0, seen >= settles { settles = 0; room() }; windows.values.forEach { $0.ink.did(seen) }; map?.drops(seen)
    // `Session` has done these.
    case .strip, .ready, .restart, .switch, .lock, .snarf: break
    case .sel: session.tells(it, dot: one?.dot, on: one?.on)
    case .screen: session.answer(it) { ["data": try shot(of: it.id).base64EncodedString()] }
    case .info: session.tells(it, "app for the Mac", size: bounds.size, scale: window.map { Double($0.backingScaleFactor) })
    case .map: show_map()

    case .layout: lay(it.columns ?? [], next: it.id, tries: it.tries == true)
    case .signs: signs_ = it.signs?.all ?? [:]; needsLayout = true
    // The new words can take another number of rows.
    case .choices: its?.choose(it.choices ?? [], it.at ?? 0)
    case .tag: if let its { let was = its.line; its.put(it.text ?? ""); if its.line != was { its.fresh = false } }; needsLayout = true
    case .words:
      let ranges = { (all: [[Int]]?) in (all ?? []).compactMap { $0.count == 2 && $0[0] <= $0[1] && $0[1] <= its!.content.length ? NSRange(location: $0[0], length: $0[1] - $0[0]) : nil } }
      if let its { let dim = ranges(it.dim); its.takes(words: ranges(it.ranges).filter { !dim.contains($0) }, dim: dim, lit: ranges(it.lit), rest: ranges(it.rest.map { [$0] }).first) }
      one?.name = it.name ?? ""; one?.prints = it.prints == true
    case .status:
      if it.id == "page" { status.pieces = pieces(it.html ?? "") }
      if let column { column.status.pieces = pieces(it.html ?? ""); needsLayout = true }
      if let one {
        let was = (one.status.wide, one.says.wide)
        one.status.pieces = pieces(it.html ?? ""); one.work = it.work ?? ""; one.says.pieces = (it.says ?? "").isEmpty ? [] : [Piece(text: it.says!)]
        // The time of a work changes each second, with the same width.
        if was != (one.status.wide, one.says.wide) { one.needsLayout = true }
      }
    case .state: if let state = it.state { one?.take(state) }
    case .body: if it.anew == true, let one { one.top = -.greatestFiniteMagnitude; one.follows = true }; one?.set(it.text ?? "", n: it.n); room()
    case .more: one?.add(it.text ?? "", n: it.n); room()
    case .html: one?.draw(it); room()
    case .times: windows.values.forEach { $0.sheet.tell(it.times?.all ?? [:]); $0.groups.tell(it.times?.all ?? [:]) }
    case .picture: if let file = it.name { took(file, it.data.flatMap { Data(base64Encoded: $0) }) }
    case .marks: if one?.text.utf16.count == it.units { one?.mark(it.marked ?? []) }
    case .drawing where it.id == "page": if let one = current ?? first { one.choose(); one.tag_.does("draw", "") }
    case .drawing: one?.ink.set(it.marks ?? [], it.tool); one?.groups.set(it.comments ?? [])
    case .sections: one?.outline(it.sections ?? [], units: it.units)
    case .colors: one?.color(it.colors?.all, units: it.units)
    case .mode: its?.means(it.how, it.jump == true)
    case .finds: one?.found((it.ranges ?? []).filter { $0.count == 2 })
    case .theme: if let theme = it.theme { style = theme }
    case .shortcuts: shortcuts = it.shortcuts?.all ?? [:]; theirs = Set(it.own ?? [])

    case .focus: if let one { if let map { map.came(one.id) } else { jump(one); lead(to: one) } }
    // The program has brought it into view.
    case .came: if let map { if let id = it.id, map.goes == id { map.came(id) } } else if let one, hand.new.contains(one.id) { needsLayout = true; lead(to: one) }
    case .active: if let one, one !== current, seen >= chose {
      let at = window?.firstResponder as? NSView, held = current.map { at?.isDescendant(of: $0) == true } == true || window?.firstResponder === window
      if held { window?.makeFirstResponder(nil) }; choose(one, named: true); if held && map == nil { window?.makeFirstResponder(one.view) }
    }
    case .show: if let one, let from = it.from, let to = it.to { if it.jump == true { jump(one) { one.show(from, to) }; lead(to: one) } else { one.show(from, to) } }
    case .select: if let from = it.from, let to = it.to { one?.chosen(from, to, mine: it.mine == true) }
    case .light: if let from = it.from, let to = it.to { one?.light(from, to) }
    case .draft: one?.writer.put(it.text ?? "")
    case .latest: one?.latest()
    case .top: if let one { one.follows = false; one.top = -.greatestFiniteMagnitude; one.place() }
    case .cursor:
      if it.body == true { if let to = it.to { one?.places(to) } }
      else if let to = it.to { if let its, its.isFocused { its.setSelectedRange(NSRange(location: min(to, its.content.length), length: 0)) } }
      else if let one, one.state.console { window?.makeFirstResponder(one.view); one.write(); one.follows = true; if hand.new.contains(one.id) { lead(to: one) } }
      else if let one, one.state.input { if map == nil { window?.makeFirstResponder(one.writer.field); if hand.new.contains(one.id) { lead(to: one) } } }
      // The map keeps the keys.
      else if let column { if map == nil { lead(to: column) } }
      else { its?.focus() }
    case .place:
      guard let one, !(it.how == "lost" && seen < chose), let place = it.data.flatMap({ try? JSONDecoder().decode(Where.self, from: Data($0.utf8)) }) else { return }
      if it.how == "before" { one.before = place } else { one.restore(place) }
    // The app has no history of its own.
    case .back, .above: break
    case .answer: one?.groups.open(it.how ?? "", it.text)
    // A command that needs the page. The words of a comment that the person types now belong to it.
    case .does: if let one { _ = one.tag_.act(it.how ?? "", here: one.asking && one.tag_.isFocused, asked: true) } else if it.id == "page" { _ = tag_.act(it.how ?? "", asked: true) }
    case .browse: if let url = it.text.flatMap(URL.init(string:)) { browse(url) }
    }
  }

  /// Opens an address in the browser of the person. The address of the sign-in to their computer is for this app, which has its own key.
  public func browse(_ url: URL) { if url.absoluteString == session.opened.places.computer + "/sign-in" { signIn() } else { NSWorkspace.shared.open(url) } }
  /// Signs in to the computer with the passkey of this app. If the computer does not know it, or it is gone, this asks for the code that the computer printed. That also
  /// makes a new passkey if this one is gone.
  private func signIn() {
    // One passkey signs in all environments of this app. The person can open another one meanwhile.
    let file = session.folders.folder("").appendingPathComponent("computer.passkey")
    Task { @MainActor [weak self, pass, code] in
      do {
        let record = FileManager.default.fileExists(atPath: file.path) ? try Data(contentsOf: file) : nil
        var key: Data?
        if let record { key = try? await pass.open(record) }
        if let key, let computer = self?.session.opened.computer, try await computer.signIn(key, code: "") { self?.write("page/status", "Signed in to your computer"); return }
        guard let said = await code() else { return }
        if key == nil { let made = try await pass.make(); try made.record.write(to: file, options: .atomic); key = made.key }
        // The person can also paste the whole address that the computer printed.
        _ = try await self?.session.opened.computer?.signIn(key!, code: String(said.split(separator: "#").last ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        self?.write("page/status", "Signed in to your computer")
      } catch { self?.write("page/status", "Not signed in to your computer: \(error.localizedDescription)") }
    }
  }
  private func asksCode() async -> String? {
    guard let window else { return nil }
    let ask = NSAlert(), field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    ask.messageText = "Sign in to your computer"; ask.informativeText = "Paste the code that `cosmic machine --page` printed in your terminal. It then knows this app."
    ask.accessoryView = field; ask.addButton(withTitle: "Sign in"); ask.addButton(withTitle: "Cancel"); ask.window.initialFirstResponder = field
    return await ask.beginSheetModal(for: window) == .alertFirstButtonReturn ? field.stringValue : nil
  }

  // MARK: Columns and windows

  /// Shows exactly the columns and windows that `rows` lists. The program says which of them are in view. With `next`, the next message goes to that part.
  private func lay(_ rows: [Message.Column], next: String? = nil, tries: Bool = false) {
    // A click on `Del` closes its window.
    var closed: (id: String, column: String, n: Int)?
    if let press = hand.command, press.name == "Del", let n = strip.column(of: press.id), let k = strip.columns[n].windows.firstIndex(where: { $0.id == press.id }) { closed = (press.id, strip.columns[n].id, k) }
    let from = hand.carried.flatMap(strip.column).map { strip.columns[$0].id }
    // If only the view changed, the columns move there. After a scroll, the windows grow from the heights that show now.
    let was = strip, same = strip.columns.map(\.id) == rows.map(\.id) && map == nil && !numbers.dragging && rows.count > strip.fits
    let up = climbs.flatMap(strip.column).flatMap { n in strip.columns[n].windows.contains { $0.id == next } ? n : nil }.map { n in (strip.columns[n].id, Dictionary(uniqueKeysWithValues: strip.columns[n].windows.compactMap { one in one.seen ? (one.id, Double(windows[one.id]!.frame.height - windows[one.id]!.more)) : nil })) }
    dawn?.removeFromSuperview(); dawn = nil; map?.drops()
    strip.lay(rows)
    if same, was.at != strip.at { slides(from: slide + (was.at < strip.at ? -1 : 1) * (min(was.at, strip.at)..<max(was.at, strip.at)).reduce(0) { $0 + strip.width(of: $1) }) } else if !same { glide.stop(); slide = 0 }
    if let up, map == nil { grows = (up.0, up.1, 0); climb.run(in: self) { [weak self] part in if part < 1 { self?.grows?.part = part } else { self?.grows = nil; self?.room() }; self?.needsLayout = true } }
    // Something else has changed the layout. The drag of a line then ends, and that of a handle goes on from there.
    if !tries { layouts += 1; if edges.contains(where: { $0.held }), let id = dragging?.id { dragging = nil; if strip.column(of: id) != nil { write("\(id)/ctl", "try"); settles = calls } }; edges.forEach { $0.cancel() } }
    var left = Set(windows.keys).union(columns.keys)
    for row in rows {
      if columns[row.id] == nil { let one = ColumnView(id: row.id, page: self); columns[row.id] = one; addSubview(one) }
      left.remove(row.id)
      for its in row.windows { if windows[its.id] == nil { let one = WindowView(id: its.id, page: self); windows[its.id] = one; area.addSubview(one); hand.new.insert(its.id) }; windows[its.id]!.how = its.how; left.remove(its.id) }
    }
    for id in left { windows.removeValue(forKey: id)?.removeFromSuperview(); columns.removeValue(forKey: id)?.removeFromSuperview() }
    room(); needsLayout = true; if up != nil || next == climbs { climbs = nil }
    if !tries, let id = hand.carried, let n = strip.column(of: id), strip.columns[n].id != from { hand.carried = nil; hold(id) }
    if !tries, let id = hand.sized, id == next || next == nil { hand.sized = nil; hold(id) }
    if let closed, left.contains(closed.id), !hand.returns(from: closed.id) { self.next(closed.column, closed.n) }
  }
  /// Moves the columns from `from` to their places.
  private func slides(from: Double) {
    slide = from; glide.run(in: self) { [weak self] part in self?.slide = part < 1 ? from * (1 - part) : 0; self?.needsLayout = true; if part == 1 { self?.room() } }
  }
  /// Puts the pointer into the window that a click has opened or found. A command of a tag leaves it where it is, for another click, unless the window is new.
  private func lead(to one: WindowView) {
    let new = hand.new.contains(one.id)
    if map == nil && (new || hand.command == nil) { layoutSubtreeIfNeeded(); hand.follow(to: screen(one.spot), opens: new ? one.id : nil) }
  }
  /// Puts the cursor and the pointer at the end of the tag of a new column.
  private func lead(to one: ColumnView) {
    layoutSubtreeIfNeeded(); one.tag_.focus()
    if let end = one.tag_.boxes(NSRange(location: 0, length: one.tag_.content.length)).last { hand.follow(to: screen(one.tag_.convert(NSPoint(x: end.maxX, y: end.midY), to: nil))) }
  }
  /// Keeps the pointer on the handle of a window or a column that has moved.
  private func hold(_ id: String) {
    layoutSubtreeIfNeeded()
    if let handle = windows[id]?.handle ?? columns[id]?.handle, handle.superview?.isHidden == false { hand.follow(to: screen(handle.convert(NSPoint(x: handle.bounds.midX, y: handle.bounds.midY), to: nil))) }
  }
  /// After `Del`, puts the pointer on the `Del` of the window that came up to the place `n` of a column, for another click.
  private func next(_ column: String, _ n: Int) {
    guard map == nil, let row = strip.seen.map({ strip.columns[$0] }).first(where: { $0.id == column }), n < row.windows.count, let tag = windows[row.windows[n].id]?.tag_ else { return }
    // All of the tag shows at once there, for that click.
    guard hand.goes, let del = tag.words.first(where: { tag.content.substring(with: $0) == "Del" }) else { return }; tag.opens(true); layoutSubtreeIfNeeded()
    if let box = tag.boxes(del).first { hand.follow(to: screen(tag.convert(NSPoint(x: box.minX + 4, y: box.maxY - 4), to: nil))) }
  }
  /// The tag whose commands the mouse has opened.
  weak var openTag: Tag?
  /// Closes it when the mouse is on `another` tag or on a text, or nowhere. It may not hear itself that the mouse has left, for example after a program moved the mouse.
  func leaves(for another: Tag?) { if let openTag, openTag !== another { openTag.nears(false); if !openTag.opened { self.openTag = nil } } }
  /// Whether the mouse is on the open tag. Its further rows lie over other tags and texts, and AppKit tells those of the mouse too.
  func covers(_ event: NSEvent, but one: Tag? = nil) -> Bool { if let openTag, openTag !== one, let hit = window?.contentView?.hitTest(event.locationInWindow) { return hit.isDescendant(of: openTag) }; return false }
  @objc private func resigned(_: Notification) { leaves(for: nil) }
  /// Returns the place on the screen that `point` of the window has once the columns do not move any more.
  private func screen(_ point: NSPoint) -> NSPoint { let rest = NSPoint(x: point.x + slide, y: point.y); return window?.convertPoint(toScreen: rest) ?? rest }
  private func dress() {
    let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    look = Look(style, dark: style.scheme == "dark" || (style.scheme != "light" && dark))
    window?.appearance = style.scheme == "dark" ? NSAppearance(named: .darkAqua) : style.scheme == "light" ? NSAppearance(named: .aqua) : nil
    window?.backgroundColor = look.top
    bar.color = look.top; under.color = look.top; area.color = look.paper; tag_.look = look; numbers.look = look; status.look = look
    windows.values.forEach { $0.dress() }; columns.values.forEach { $0.dress() }; needsLayout = true
  }
  public override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); if style.scheme == "both" { dress() } }
  public override func viewDidMoveToWindow() {
    dress(); NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
    if let window { NotificationCenter.default.addObserver(self, selector: #selector(resigned), name: NSWindow.didResignKeyNotification, object: window) }
  }
  public override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); hand.forget(); strip.width = size.width; needsLayout = true; if session.machine != nil { write("page/room", json(space)) }; room() }

  /// Shows the sign of work, if the first window does not come soon.
  private func loads() {
    dawn?.removeFromSuperview(); let one = Orbit(); dawn = one; one.alphaValue = 0; one.dress(look, behind: look.paper, side: 96); addSubview(one); needsLayout = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self, weak one] in if let one, self?.dawn === one { NSAnimationContext.runAnimationGroup { $0.duration = 0.3; one.animator().alphaValue = 1 } } }
  }
  public override func layout() { speed.timed(Speed.layout) { super.layout(); place(); list.stand(); full.stand() } }
  private func place() {
    let wide = bounds.width, right = min(status.wide, wide * 0.6), middle = min(numbers.wide, wide * 0.4), high = tag_.height(in: max(wide - 8 - right - middle, 60)) + 1, rest = tag_.rested(high - 1) + 1
    bar.frame = NSRect(x: 0, y: 0, width: wide, height: high); under.frame = NSRect(x: 0, y: high - 1, width: wide, height: 1)
    tag_.setFrameOrigin(NSPoint(x: 8, y: 0)); numbers.frame = NSRect(x: wide - right - middle, y: 0, width: middle, height: high - 1); status.frame = NSRect(x: wide - right, y: 0, width: right, height: high - 1)
    area.frame = NSRect(x: 0, y: rest, width: wide, height: max(bounds.height - rest, 0)); failure?.frame = area.frame
    if failure != nil { dawn?.removeFromSuperview(); dawn = nil }
    dawn?.frame = NSRect(x: ((wide - 96) / 2).rounded(), y: ((bounds.height - 96) / 2).rounded(), width: 96, height: 96)
    if let map { edges.forEach { $0.isHidden = true }; return map.stand() }
    if area.bounds.size != area.frame.size || area.bounds.origin != .zero { area.bounds = NSRect(origin: .zero, size: area.frame.size); area.color = look.paper }
    let shown = strip.seen, widths = strip.widths; var lines: [(box: NSRect, begin: () -> ((CGFloat) -> Void), across: Bool)] = []
    // During a move, the columns beside those in view show too.
    var places: [(n: Int, x: Double, width: Double)] = [], x = 0.0, covers: WindowView?
    for (place, n) in shown.enumerated() { let width = place == shown.count - 1 ? wide - x : widths[place].rounded(); places.append((n, x - slide, width)); x += width }
    if slide != 0, let first = shown.first, let last = shown.last {
      var left = -slide, right = x - slide
      for n in (0..<first).reversed() where left > 0 { let width = strip.width(of: n).rounded(); left -= width; places.insert((n, left, width), at: 0) }
      for n in (last + 1)..<max(strip.columns.count, last + 1) where right < wide { let width = strip.width(of: n).rounded(); places.append((n, right, width)); right += width }
    }
    for (n, column) in strip.columns.enumerated() where !places.contains(where: { $0.n == n }) {
      if let view = columns[column.id] { if view.superview !== self { addSubview(view, positioned: .above, relativeTo: area) }; view.isHidden = true }; column.windows.forEach { windows[$0.id]?.isHidden = true }
    }
    for (n, x, width) in places {
      let place = n - (shown.first ?? 0), column = strip.columns[n], view = columns[column.id]!
      view.isHidden = false; view.handle.label = String(n + 1)
      let left = 1.0, grows = grows.flatMap { $0.column == column.id ? $0 : nil }
      let its = column.windows.filter { $0.seen }, all = its.map { windows[$0.id]! }
      // The windows out of view get the same width, so that their heights are right.
      for (k, row) in column.windows.enumerated() { let one = windows[row.id]!; one.handle.label = row.letter; one.handle.state = signs_[row.id]?.state; one.handle.about = signs_[row.id]?.about ?? ""; one.isHidden = !row.seen; one.widen(width - left) }
      let start = column.windows.firstIndex { $0.seen } ?? column.windows.count, end = start + its.count
      view.above.all = letters(column.windows, 0..<start); view.below.all = letters(column.windows, end..<column.windows.count)
      if view.superview !== self { addSubview(view, positioned: .above, relativeTo: area) }
      view.place = NSRect(x: x + left, y: rest, width: width - left, height: area.frame.height); view.stand()
      let above = view.restHeight, room = view.free
      let sizes = divided(room, shares: its.map(\.size), least: Strip.lowest, most: all.map { $0.most })
      var y = above + view.above.high
      // Between two sizes, the windows that come and those that go show together.
      if let grows {
        let to = Dictionary(uniqueKeysWithValues: zip(its.map(\.id), sizes))
        for row in column.windows { let one = windows[row.id]!, from = grows.from[row.id], next = to[row.id]; if from == nil && next == nil { continue }
          let high = (from ?? 0) + (Double(next ?? 0) - (from ?? 0)) * grows.part; one.isHidden = false; one.frame = NSRect(x: x + left, y: y.rounded(), width: width - left, height: (y + high).rounded() - y.rounded()); y += high }
      } else { for (k, one) in all.enumerated() {
        one.frame = NSRect(x: x + left, y: y.rounded(), width: width - left, height: (y + sizes[k]).rounded() - y.rounded()); let high = one.frame.height
        // While the person uses it, a tag with several rows lies over the next window if its own one is too small.
        if one.tag_.used, one.barHeight > one.frame.height { one.frame.size.height = min(one.barHeight, area.frame.height - one.frame.minY); if one.frame.height > sizes[k] + 0.5 { covers = one } }
        one.more = one.frame.height - high
        // A tag that needs another number of rows changes the parts of a window whose frame is the same.
        one.fit()
        if k > 0 { lines.append((NSRect(x: x, y: rest + y.rounded() - 3, width: width, height: 6), { [weak self] in
          let was = all[k - 1].frame.height - all[k - 1].more; return { by in self?.tries(one.id, "divide \((was + by).rounded())") }
        }, false)) }
        y += sizes[k]
      } }
      if place > 0 || slide != 0 { lines.append((NSRect(x: x - 4, y: rest, width: 9, height: area.frame.height), { [weak self] in
        guard place > 0, place <= widths.count else { return { _ in } }
        let was = widths[place - 1]; return { by in self?.tries(column.id, "divide \((was + by).rounded())") }
      }, true)) }
    }
    if let covers { area.lift([covers]) }
    // The lines lie above the windows, and a line that is dragged stays the same view.
    while edges.count > lines.count { edges.removeLast().removeFromSuperview() }
    while edges.count < lines.count { let one = Edge(); edges.append(one); addSubview(one, positioned: .above, relativeTo: area) }
    // The further rows of the tag of the page lie over the columns.
    if high > rest { lift([bar, tag_, numbers, status, under]) }
    for (edge, line) in zip(edges, lines) { edge.look = look; edge.isHidden = false; edge.frame = line.box; edge.begin = line.begin; edge.end = { [weak self] in self?.done() }; edge.across = line.across; edge.needsDisplay = true }
    numbers.all = strip.columns.enumerated().map { n, column in
      Numbers.One(state: signs_[column.id]?.state, seen: shown.contains(n), empty: column.windows.isEmpty, about: signs_[column.id]?.about ?? "")
    }
  }
  /// Returns the letters of some windows of a column, with their states.
  private func letters(_ all: [Message.Row], _ part: Range<Int>) -> [Others.One] {
    all[part].map { Others.One(id: $0.id, letter: $0.letter, state: signs_[$0.id]?.state, about: signs_[$0.id]?.about ?? "") }
  }
  /// Shows what `act` would do with the window or column `id`: the program answers with that layout (`try` in static/home/lib/host.tl).
  private func tries(_ id: String, _ act: String) {
    if dragging?.id != id {
      stands(); report()
      dragging = Drag(id, tries: { [weak self] act in self?.write("\(id)/ctl", "try \(act)"); return self?.calls ?? 0 }, draws: { [weak self] in self?.layoutSubtreeIfNeeded(); self?.displayIfNeeded() })
    }
    dragging?.shows(act)
  }
  /// Ends all moves: everything is at its place.
  private func stands() { lands(); glide.stop(); slide = 0; needsLayout = true; layoutSubtreeIfNeeded() }
  /// Ends a drag: the program does what it shows.
  private func done() { if let its = dragging { dragging = nil; asks(its.id, its.act); settles = calls } }
  /// Follows the mouse that was pressed on the box of the window or column `id`. The program answers a click with another size.
  func drag(_ id: String, _ down: NSEvent) {
    var layouts = layouts, moved = false, at = down.locationInWindow, side = (by: 0, since: 0.0)
    // The column that has it in the layout of the program.
    let one = windows[id]; var home = strip.column(of: id)
    let ends = { [self] in numbers.dragging = false; numbers.onto = nil; needsLayout = true }
    func move() {
      moved = true; NSCursor.closedHand.set(); numbers.dragging = one != nil; needsLayout = true
      numbers.onto = one == nil ? nil : numbers.number(at: numbers.convert(at, from: nil))
      tries(id, numbers.onto == nil ? dropping(id, at: area.convert(at, from: nil)) : "")
    }
    // While the mouse rests at a side of the page, the next column comes from there.
    let clock = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
      guard let self, moved, self.strip.more > 0 else { return }
      let x = self.convert(at, from: nil).x, by = x > self.bounds.width - 30 ? 1 : x < 30 ? -1 : 0, now = ProcessInfo.processInfo.systemUptime
      if by != side.by { side = (by, now) }
      if by != 0, now - side.since >= 0.6 { side.since = now; self.turn(by: by) }
    }
    RunLoop.main.add(clock, forMode: .common); defer { clock.invalidate() }
    while true {
      let event = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp], until: Date(timeIntervalSinceNow: 0.05), inMode: .eventTracking, dequeue: true)
      // After a layout of the program, the drag goes on from there. The program can also have closed what is dragged.
      if self.layouts != layouts {
        if strip.column(of: id) == nil { dragging = nil; room(); return ends() }
        layouts = self.layouts; home = strip.column(of: id); if moved { dragging = nil; stands(); move() }
      }
      guard let event else { continue }
      at = event.locationInWindow
      if event.type == .leftMouseUp { speed.hears(event); break }
      if moved || hypot(at.x - down.locationInWindow.x, at.y - down.locationInWindow.y) >= 4 { move() }
    }
    let onto = numbers.onto; ends()
    hand.clicked(); hand.asks()
    if let onto {
      // A move to the column that has it already gets no layout, so the app asks for the present one first.
      dragging = nil; if home != onto - 1 { hand.carried = id }; write("\(id)/ctl", "try"); settles = calls
      return write("\(id)/ctl", "move \(strip.columns.indices.contains(onto - 1) ? strip.columns[onto - 1].id : String(onto))")
    }
    hand.sized = id; if moved { done() } else { write("\(id)/ctl", "size") }
  }
  /// Returns the act that drops a window or a column at `point` of the area below the tag of the page.
  func dropping(_ id: String, at point: NSPoint) -> String {
    guard windows[id] != nil else { return "drop \(point.x.rounded())" }
    let seen = strip.seen.map { columns[strip.columns[$0].id]! }, view = seen.last { $0.place.minX <= point.x } ?? seen[0]
    return "drop \(view.id) \((point.y - view.restHeight - view.above.high).rounded())"
  }
  /// Asks the program for what a drag has shown already.
  func asks(_ id: String, _ act: String) { hand.forget(); write("\(id)/ctl", act) }
  /// The minimum width of a column.
  private var least: Double { look.style.number("column_width", 320) }
  /// The space for the columns, from which the program finds how many of them fit.
  private var space: [String: Any] { ["width": bounds.width, "least": least, "single": false, "zone": TimeZone.current.identifier] }
  /// Whether a window is in view.
  func visible(_ one: WindowView) -> Bool { strip.seen.contains { strip.columns[$0].windows.contains { $0.id == one.id && $0.seen } } }
  /// The first window in view.
  var first: WindowView? { strip.seen.lazy.flatMap { self.strip.columns[$0].windows }.first { $0.seen }.flatMap { windows[$0.id] } }
  /// Reports the space, which the program uses to place a new window: the height of each column, and of the tag and the full text of each window.
  func room() {
    guard rooming == nil, dragging == nil, seen >= settles else { return }
    rooming = .scheduledTimer(withTimeInterval: 0.06, repeats: false) { [weak self] _ in self?.rooming = nil; if let self, self.dragging == nil, self.seen >= self.settles { self.report() } }
  }
  private func report() {
    rooming?.invalidate(); rooming = nil; if session.machine == nil || !rests { return }; needsLayout = true; layoutSubtreeIfNeeded()
    // The windows out of view get the width of the place where they would be, so that their heights are right.
    let shown = strip.seen
    for (n, column) in strip.columns.enumerated() where !shown.contains(n) {
      let wide = strip.width(of: n).rounded() - 1; columns[column.id]!.place.size = NSSize(width: wide, height: area.frame.height)
      column.windows.forEach { windows[$0.id]?.widen(wide) }
    }
    let all = columns.values.map { ["id": $0.id, "height": $0.free] as [String: Any] } + windows.values.map { one in
      var its: [String: Any] = ["id": one.id, "tag": one.restHeight, "text": one.takes]
      if map == nil && visible(one) { its["high"] = one.frame.height - one.more }
      if one.most.isFinite { its["most"] = one.most }
      return its
    }
    write("page/room", json(space.merging(["parts": all]) { $1 }))
  }

  // MARK: The view

  /// Moves the view by `by` columns.
  func turn(by: Int) { if map == nil { write("page/ctl", "turn \(by) \(strip.columns.isEmpty ? "" : strip.columns[strip.at].id)") } }
  /// Goes to the column with the number `n`, from 1: to the window in it where the person was last.
  func go(column n: Int) {
    guard strip.columns.indices.contains(n - 1) else { return }
    if let map { return map.close(strip.columns[n - 1].id) }
    write("page/ctl", "column \(strip.columns[n - 1].id)")
  }
  /// Makes a window active. With `named`, the program has named it.
  func choose(_ one: WindowView, named: Bool = false) {
    if current !== one {
      current?.saw(); let was = current; current = one
      was?.tag_.needsDisplay = true; one.tag_.needsDisplay = true
      // A command in the tag of the page is for the window where the person is, also after only a click there.
      write("\(one.id)/ctl", "\(named ? "dot" : "held") \(json(one.dot))"); if !named { chose = calls }
    }
    one.saw()
  }
  /// Jumps to a window, which `go` shows. `Back` returns from there.
  func jump(_ to: WindowView, _ go: () -> Void = {}) {
    let from = current.flatMap { windows[$0.id] == nil ? nil : $0.position }
    needsLayout = true; layoutSubtreeIfNeeded(); go(); window?.makeFirstResponder(to.view); choose(to)
    guard let from else { return }
    write("page/ctl", "jumped \(json(["from": from, "to": to.position]))")
  }
  func back() { write("page/ctl", "back") }

  // MARK: Keys and files

  /// Returns the name of the keys of `event`, as in the message `shortcuts`.
  static func name(_ event: NSEvent) -> String? {
    // Without modifiers an arrow or an F key gives a control character.
    let own = event.charactersIgnoringModifiers, special = own?.unicodeScalars.first.map { (0xF700...0xF8FF).contains($0.value) } == true
    guard let key = (special ? own : event.characters(byApplyingModifiers: []))?.lowercased(), let sign = key.unicodeScalars.first else { return nil }
    let names = ["\r": "enter", "\u{3}": "enter", "\u{1b}": "escape", "\t": "tab", "\u{7f}": "backspace", "\u{f700}": "arrowup", "\u{f701}": "arrowdown", "\u{f702}": "arrowleft", "\u{f703}": "arrowright"]
    let name = names[key] ?? ((0xF704...0xF70F).contains(sign.value) ? "f\(sign.value - 0xF703)" : key), flags = event.modifierFlags
    return [(NSEvent.ModifierFlags.command, "cmd"), (.control, "ctrl"), (.option, "alt"), (.shift, "shift")].filter { flags.contains($0.0) }.map(\.1).joined(separator: "+") + (flags.intersection([.command, .control, .option, .shift]).isEmpty ? "" : "+") + name
  }
  /// Does what the person's file `shortcuts.tl` says about these keys: for the tag or window with the cursor, or else for the active window. Returns false if
  /// it says nothing about them.
  public func shortcut(_ event: NSEvent) -> Bool {
    hand.typed()
    let at = window?.firstResponder
    if event.keyCode == 53 { full.shuts() }
    guard let does = Self.name(event).flatMap({ shortcuts[$0] }) else { return false }
    if let text = at as? NSTextView, text.hasMarkedText() || text.isFieldEditor { return false }
    if let answer = at as? Answer {
      if answer.undo(does) { return true }
      // The keys of a window work from its field for messages too.
      guard let writer = current?.writer, writer.field === answer, does != "All" else { return false }
      if does == "Run" || does == "Now" { writer.sends(now: does == "Now"); return true }
    }
    let tag = at as? Tag
    return (tag ?? current?.tag_ ?? tag_).key(does, here: tag != nil)
  }
  /// Moves the view with a scroll that began with Cmd: to the side by at most one column, and up or down by one window of the column under the pointer.
  /// The text there does not scroll. Returns false if the scroll is not for the columns.
  public func swiped(_ event: NSEvent) -> Bool {
    guard map == nil else { return false }
    // A mouse does not say when a scroll begins, so a pause ends one.
    if event.phase == .began || event.phase == .mayBegin || event.phase == [] && event.momentumPhase == [] && event.timestamp - swipe.at > 0.12 { swipe = (0, 0, false, 0, event.modifierFlags.contains(.command)) }
    swipe.at = event.timestamp
    if !swipe.on { return false }
    // One step of a wheel is enough.
    let far = { (by: CGFloat) in event.hasPreciseScrollingDeltas ? Double(by) : by == 0 ? 0 : by < 0 ? -100 : 100 }
    if swipe.done { return true }
    swipe.x += far(event.scrollingDeltaX); swipe.y += far(event.scrollingDeltaY)
    if max(abs(swipe.x), abs(swipe.y)) < 80 {
      // The columns follow with resistance. A scroll that ends before it is far enough goes back.
      let to = max(strip.at > 0 ? -80 : 0, min(-swipe.x, strip.at < strip.more ? 80 : 0)) * 0.35; ends?.invalidate()
      if abs(swipe.x) > abs(swipe.y), !Glide.still(self) { glide.stop(); slide = to; needsLayout = true }
      if slide != 0 { ends = .scheduledTimer(withTimeInterval: event.phase == .ended || event.phase == .cancelled ? 0 : 0.12, repeats: false) { [weak self] _ in if let self, !self.swipe.done, !self.glide.goes { self.slides(from: self.slide) } } }
      return true
    }
    swipe.done = true; ends?.invalidate()
    // Nothing is at the left of the first column and at the right of the last one.
    if abs(swipe.x) > abs(swipe.y), swipe.x < 0 ? strip.at >= strip.more : strip.at == 0 { if slide != 0 { slides(from: slide) }; return true }
    if abs(swipe.x) > abs(swipe.y) { turn(by: swipe.x < 0 ? 1 : -1) } else { if slide != 0 { slides(from: slide) }; step(to: swipe.y < 0 ? "next" : "previous") }
    return true
  }
  /// The column in which a scroll has asked for another window, until the layout of the program shows it larger.
  private var climbs: String?
  /// Goes to the `next` window below or the `previous` one above in the column under the pointer.
  private func step(to way: String) {
    let at = area.convert(window!.convertPoint(fromScreen: hand.pointer.at), from: nil); var side = 0.0
    guard area.bounds.contains(at) else { return }
    for (n, width) in zip(strip.seen, strip.widths) {
      if at.x < side + width { climbs = strip.columns[n].id; return write("\(strip.columns[n].id)/ctl", way) }
      side += width
    }
  }
  /// Opens the files or the image of the clipboard. If it also has text, such as cells of a table, returns false.
  func pasted(_ beside: WindowView?) -> Bool {
    let board = NSPasteboard.general, files = board.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    if !files, board.string(forType: .string) != nil { kept("paste"); return false }
    if bring(board, beside: beside, pasted: true) { return true }
    // A rich text can come without a plain one.
    kept("paste"); return false
  }
  /// Tells the program what the person copied or pasted now, for the history of the clipboard.
  func kept(_ how: String) { if let its = Snarf.kept(how) { write("page/copied", its) } }
  /// Stores files from outside, and opens each in a new window beside `one`. Returns false if there are none.
  func bring(_ board: NSPasteboard, beside one: WindowView?, pasted: Bool = false) -> Bool {
    if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty { bring(files, beside: one, pasted: pasted); return true }
    guard let image = board.data(forType: .png) ?? board.data(forType: .tiff).flatMap({ NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }) else { return false }
    send("image.png", beside: one, pasted: pasted) { image }; return true
  }
  func bring(_ files: [URL], beside one: WindowView?, pasted: Bool = false) { for file in files { send(file.lastPathComponent, beside: one, pasted: pasted) { try Data(contentsOf: file) } } }
  private func send(_ name: String, beside one: WindowView?, pasted: Bool, _ read: () throws -> Data) {
    var its: [String: Any] = ["name": name]; its["window"] = one?.id ?? current?.id
    if pasted { its["type"] = UTType(filenameExtension: (name as NSString).pathExtension)?.preferredMIMEType }
    do { its["data"] = try read().base64EncodedString() } catch { its["fault"] = error.localizedDescription }
    write("page/drop", json(its))
  }
}

/// What the page shows when there is no machine: the ways to start it, and what its programs wrote.
private final class Failure: Plain {
  var go: (_ link: String?) -> Void = { _ in }
  let faults: String
  private let line: Status, text: Text, scroll = NSScrollView()
  init(look: Look, faults: String, _ ways: [Piece]) {
    self.faults = faults; line = Status(look: look); text = Text(look: look)
    super.init(frame: .zero)
    color = look.paper; scroll.documentView = text; scroll.hasVerticalScroller = true; scroll.drawsBackground = false; text.autoresizingMask = .width; text.isEditable = false; text.put(faults)
    line.pieces = ways
    line.follow = { [weak self] piece, _ in self?.go(piece.link) }
    addSubview(line); addSubview(scroll)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() { super.layout(); line.frame = NSRect(x: 16, y: 8, width: bounds.width - 32, height: 36); scroll.frame = NSRect(x: 16, y: 52, width: max(bounds.width - 32, 0), height: max(bounds.height - 60, 0)) }
}

private extension Result where Failure == Error {
  init(_ value: () async throws -> Success) async { do { self = .success(try await value()) } catch { self = .failure(error) } }
}
