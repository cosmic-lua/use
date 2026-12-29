import AppKit
import Host

/// Keeps the person's keys, by host, and their sign-ins (`Machine.keeps`).
public protocol Keys: AnyObject {
  func all() -> [String: String]
  /// Keeps `key`, or deletes the one for `host` with nil. Any thread can call this.
  func keep(_ key: String?, for host: String) throws
}

/// Draws the windows that static/home/apps/windows/main.tl holds, and reports the actions of the person to it. The page has a tag and columns, a column has
/// a tag and windows, and a window has a tag and a body. The page makes no decisions about them. This is the native form of static/app.js.
public final class Page: NSView, Owner {
  public let id = "page"
  var page: Page? { self }
  var active: Bool { true }
  private let places: Places, keys: Keys, seal: Seal, vault: Vault
  /// It goes on after a restart of the machine, and ends with the app. Without it, the programs use the bridge that the person starts.
  private let bridge: Bridge?
  private var bridged = false
  /// Gives the key of this app for the bridge of the person.
  private let pass: Seal
  /// That key, while the person looks for the code of the bridge.
  private var signs: Data?
  /// Asks the person for the code that the bridge printed. Returns nil if they cancel.
  public lazy var code: @MainActor () async -> String? = { [weak self] in await self?.asksCode() }
  private let carry: Carry
  /// The programs while the app is closed. Without it, each start of the app starts them anew.
  private let nap: Nap?
  /// When a saved machine went on, until its window program answers.
  private var waits: Date?
  /// Whether the programs of a saved machine went on.
  private var goes = false
  /// Whether the machine runs the original programs, which the next start does not.
  private var plain = false
  /// The key of a locked disk, from its first use until the person locks the machine again.
  var key: Data?
  private var machine: Machine?
  private(set) var look: Look
  /// The theme. The app keeps it, so that the next start has its colors at once.
  public var style: Style { didSet { dress(); room() } }

  /// When other columns come into view, the place from which the pointer came is another part of the page.
  var strip = Strip() { didSet { if strip.first != oldValue.first { hand.forget() } } }
  private(set) var windows: [String: WindowView] = [:], columns: [String: ColumnView] = [:]
  /// The active window.
  private(set) weak var current: WindowView?
  private(set) lazy var tag_ = Tag(look: look, owner: self)
  private(set) lazy var talk = Talk { [weak self] one, line in self?.write("\(one.id)/ctl", line) }
  let area = Plain()
  /// The map of all windows, while it is open.
  var map: Map?
  private let bar = Plain(), under = Plain()
  let numbers: Numbers
  let status: Status
  private var failure: Failure?
  /// The lines between the columns and between the windows.
  private(set) var edges: [Edge] = []
  private var shortcuts: [String: String] = [:]
  /// The words of the tags of which the person has an own version. The program runs them.
  private(set) var theirs: Set<String> = []
  /// Whether the program has sent its first state.
  public private(set) var ready = false
  /// How many machines this page has started.
  public private(set) var starts = 0

  /// The number of the last call, the last call of each path that the program has not processed, and the last one that it has.
  private(set) var calls = 0
  private var writing: [String: Int] = [:]
  private(set) var seen = 0
  /// The number of jumps before this position.
  private var step = 0
  private var told = "", rooming: Timer?, swipe = (x: 0.0, y: 0.0, done: false, at: 0.0, on: false)
  /// Counts the layouts of the program. A drag ends when a new one comes, because it can name other windows.
  private var layouts = 0

  public init(_ places: Places, keys: Keys, seal: Seal, pass: Seal, bridge: Bridge?, carry: Carry, nap: Nap? = nil) {
    self.pass = pass; self.places = places; self.keys = keys; self.seal = seal; vault = Vault(places); self.bridge = bridge; self.carry = carry; self.nap = nap
    style = Style()
    look = Look(style, dark: true); numbers = Numbers(look: look); status = Status(look: look)
    super.init(frame: .zero)
    for one in [bar, tag_, numbers, status, under, area] { addSubview(one) }
    status.follow = { [weak self] piece, _ in
      guard let self, let to = piece.link else { return }
      self.hand.asks((self.id, to))
      if to.hasPrefix("!") { self.tag_.press(to.dropFirst().removingPercentEncoding ?? String(to.dropFirst())) } else { self.write("page/ctl", "plumb \(piece.open ?? WindowView.address(to))") }
    }
    numbers.go = { [weak self] in self?.go(column: $0) }
    dress()
  }
  required init?(coder: NSCoder) { fatalError() }
  public override var isFlipped: Bool { true }

  let hand = Hand()
  /// A press begins, anywhere.
  func clicked() { full.pressed(); hand.clicked() }
  /// The list below `Go` and `Do`.
  let list = Choices()
  /// The box with the full time.
  let full = Full()
  /// Records how long things take. The machine keeps the records.
  private(set) lazy var speed = Speed(self, disk: places.disk) { [weak self] records in
    guard let machine = self?.machine else { return false }
    machine.call("page/measure", records, n: 0); return true
  }

  // MARK: The machine

  /// Starts the machine. With `plain` it runs the original of each program. A locked machine first asks the person.
  public func start(plain: Bool = false) {
    speed.starting(); failure?.removeFromSuperview(); failure = nil; starts += 1; empty(); pictures = pictures.mapValues { ("", $0.image) }
    strip.first = nil; (writing, calls, seen, step, told, ready) = ([:], 0, 0, 0, "", false); status.pieces = []; tag_.put("Loading cosmic"); tag_.words = []
    let start = starts, found = Result { try vault.record }
    if case .failure(let error) = found { return failed("The app cannot read locked.json", error.localizedDescription) }
    guard case .success(let record?) = found, key == nil else { return run(plain) }
    tag_.put("The machine is locked")
    let asked = Date()
    Task { @MainActor [weak self, seal] in
      let key = await Result { try await seal.open(record) }
      guard let self, start == self.starts else { return }
      switch key {
      case .success(let key): self.key = key; self.speed.confirmed(-asked.timeIntervalSinceNow); self.run(plain)
      case .failure(let error): self.closed("The machine is locked: \(error.localizedDescription)")
      }
    }
  }
  /// Takes away all windows and the map, and ends the speech.
  private func empty() { talk.quit(there: false); map?.removeFromSuperview(); map = nil; lay([]) }
  private func run(_ plain: Bool) {
    self.plain = plain; speed.running()
    let carrier: Carrier; var saved = nap?.take(disk: key)
    // The programs still know the bridge that ran beside them.
    if plain || !(saved.map { bridge?.takes($0.rest.bridge) ?? $0.rest.bridge.isEmpty } ?? true) { nap?.forget(); saved = nil }
    do {
      try FileManager.default.createDirectory(at: places.disk, withIntermediateDirectories: true)
      try vault.clean(); carrier = try carry.machine(plain, key != nil, bridge?.environment ?? ["BRIDGE": Bridge.person])
    } catch { return failed("the machine did not start: \(error.localizedDescription)", "") }
    let machine = Machine(carrier, first: "/boot/main.tl", key: key); self.machine = machine
    machine.heard = { [weak self, weak machine] all in guard let self else { return }
      // A message can end this machine.
      for one in all where machine === self.machine { self.speed.draws(one.kind) { self.heard(one) } }
      self.needsLayout = true
    }
    machine.keeps = { [keys] in try keys.keep($0, for: $1) }
    machine.failed = { [weak self, weak machine] why, faults in
      guard let self, machine === self.machine else { return }
      // A saved machine that ends before it answers starts anew.
      if self.waits != nil { self.waits = nil; self.start() } else { self.failed(why, faults) }
    }
    do {
      if !bridged { bridged = true; bridge?.start() }
      waits = nil; goes = false
      if try machine.start(keys: keys.all(), saved: saved) {
        waits = Date(); goes = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self, weak machine] in if let self, let machine, machine === self.machine, self.waits != nil { self.stop(); self.start() } }
      }
      room()
    } catch { failed("the machine did not start: \(error.localizedDescription)", "") }
  }
  /// Ends the machine, after its programs have stored their state.
  public func stop() { speed.records.flush(); let machine = machine; self.machine = nil; machine?.stop() }
  /// Ends the machine as the app closes. The next start goes on with its programs.
  public func close() {
    // A machine that hangs, or that did not start, is not worth saving.
    guard let nap, let machine, !plain, waits.map({ $0.timeIntervalSinceNow > -5 }) ?? ready else { return stop() }
    speed.records.flush()
    // Another version of the app starts the programs anew, with what they have stored.
    calls += 1; machine.stores(n: calls)
    self.machine = nil; nap.save(machine, disk: key, bridge: bridge?.environment ?? [:])
  }
  private func failed(_ why: String, _ faults: String) {
    // A change of the person in one of the programs can be the reason. The original programs can repair it.
    ended(why, faults, [Piece(text: "Start again", link: "!again"), Piece(text: " "), Piece(text: "Start with the original files", link: "!plain"), Piece(text: " Your files stay in ~/")])
  }
  /// Says why there is no machine, and gives the ways to start it.
  private func ended(_ why: String, _ faults: String, _ ways: [Piece]) {
    machine = nil; tag_.put(why); status.pieces = []; empty(); needsLayout = true; failure?.removeFromSuperview()
    let view = Failure(look: look, faults: faults, ways); failure = view; addSubview(view)
    view.start = { [weak self] plain in self?.start(plain: plain) }
  }
  private func closed(_ why: String) { ended(why, "", [Piece(text: "Unlock", link: "!unlock")]) }
  /// Locks the machine and ends its programs. The first time, this encrypts the disk.
  func lock() {
    if key != nil { key = nil; stop(); starts += 1; return closed("The machine is locked") }
    let start = starts
    Task { @MainActor [weak self, seal] in
      let made = await Result { try await seal.make() }
      guard let self, start == self.starts else { return }
      switch made {
      case .failure(let error): self.write("page/status", "The machine is not locked: \(error.localizedDescription)")
      case .success(let made):
        self.stop(); self.starts += 1; self.empty(); self.status.pieces = []; self.tag_.put("Locking your files"); self.tag_.words = []
        let vault = self.vault, carry = self.carry, now = self.starts, done = await Task.detached { Result { try vault.lock(key: made.key, record: made.record, by: carry) } }.value
        guard now == self.starts else { return }
        if case .failure(let error) = done, (try? vault.record) == nil { return self.failed("The machine is not locked, and its files are unchanged", error.localizedDescription) }
        self.key = made.key; self.start()
      }
    }
  }

  /// Writes `data` to `path`, as a program does.
  /// `lines` is the number of lines that the person has ended in a text for a program.
  func write(_ path: String, _ data: String, lines: Int = 0) {
    calls += 1; speed.sends(calls, path, data)
    // A line of `ctl` does not change a text here, so it needs no confirmation.
    if !path.hasSuffix("/ctl") { writing[path] = calls }
    var more = lines > 0 ? ["lines": lines] : [:]
    // The last update of the text in which the person made this change. The program keeps what others have added since.
    if path.hasSuffix("/body"), let on = windows[String(path.dropLast(5))]?.on { more["on"] = on }
    machine?.call(path, data, n: calls, more)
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
  public var settled: Bool { seen == calls }
  /// Stores a key of the person outside of the machine, and lets the programs of the machine use it.
  func keep(_ key: String, for host: String, then: () -> Void = {}) {
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
    do { try keys.keep(key, for: host); machine?.keep(key, for: host); then() } catch { write("page/status", "This computer could not store the key: \(error.localizedDescription)") }
  }

  private func heard(_ it: Message) {
    // A text that the person has changed since is outdated.
    if let file = ["layout": "layout", "tag": "tag", "body": "body", "more": "body", "cursor": it.body == true ? "body" : "tag"][it.kind], writing["\(it.id ?? "page")/\(file)"] != nil { return }
    let one = it.id.flatMap { windows[$0] }, column = it.id.flatMap { columns[$0] }, its = it.id == "page" ? tag_ : one?.tag_ ?? column?.tag_
    switch it.kind {
    case "did":
      seen = it.n ?? 0; speed.did(seen, it.took ?? 0); writing = writing.filter { $0.value > seen }; windows.values.forEach { $0.ink.did(seen) }
      if let error = it.error { NSLog("%@", error) }
      if it.n == 0, waits != nil { waits = nil; if it.error != nil { stop(); start() } }
    case "ready": ready = true; speed.ready(goes ? "resume" : "start")
    case "keep": if let host = it.host, let key = it.key { keep(key, for: host) }
    case "restart": stop(); start()
    case "lock": lock()
    case "info": write("page/info", Facts.text("app for the Mac", size: bounds.size, scale: window.map { Double($0.backingScaleFactor) }, disk: places.disk, locked: key != nil, keys: keys.all().keys.filter { !$0.contains(" ") }.sorted()))
    case "map": show_map()
    case "talk": speak(one)
    case "hush": if it.how == "now" { talk.hush() } else { talk.stop() }
    case "spoken": if let one, talk.live, talk.one === one { one.spoken(it.body == true, it.from ?? 0, it.to ?? 0) }
    case "level": one?.wave.add(it.levels ?? [])
    case "said": one?.said(it.body == true, it.to ?? 0); talk.done()

    case "layout": lay(it.columns ?? [])
    case "strip":
      strip.count = it.count ?? strip.count
      if let first = it.first, !first.isEmpty { strip.first = first }
      if let shares = it.shares, let known = try? JSONDecoder().decode([String: [Double]].self, from: Data(shares.utf8)) { for (n, all) in known { if let n = Int(n), all.count == n { strip.known[n] = all } } }
      room()
    // The new words can take another number of rows.
    case "choices": its?.choose(it.choices ?? [], it.at ?? 0)
    case "tag": its?.put(it.text ?? ""); needsLayout = true
    case "words":
      let ranges = { (all: [[Int]]?) in (all ?? []).compactMap { $0.count == 2 && $0[0] <= $0[1] && $0[1] <= its!.content.length ? NSRange(location: $0[0], length: $0[1] - $0[0]) : nil } }
      if let its { its.dim = ranges(it.dim); its.words = ranges(it.ranges).filter { !its.dim.contains($0) } }
      one?.name = it.name ?? ""
    case "status":
      if it.id == "page" { status.pieces = pieces(it.html ?? "") }
      if let column { column.status.pieces = pieces(it.html ?? ""); needsLayout = true }
      if let one { one.status.pieces = pieces(it.html ?? ""); one.work = it.work ?? ""; one.listens = it.listens == true; one.says.pieces = (it.says ?? "").isEmpty ? [] : [Piece(text: it.says!)]; one.needsLayout = true }
    case "state": if let state = it.state { one?.take(state) }
    case "body": one?.set(it.text ?? "", n: it.n); room()
    case "more": one?.add(it.text ?? "", n: it.n); room()
    case "html": one?.draw(it.html ?? ""); room()
    case "times": windows.values.forEach { $0.sheet.tell(it.times?.all ?? [:]) }
    case "picture": if let file = it.name { took(file, it.data.flatMap { Data(base64Encoded: $0) }) }
    case "marks": one?.mark(it.text ?? "")
    case "drawing" where it.id == "page": if let one = current ?? strip.seen.flatMap({ strip.columns[$0].windows }).first.flatMap({ windows[$0.id] }) { one.choose(); one.tag_.does("draw", "") }
    case "drawing": one?.ink.set(it.marks ?? [], it.tool)
    case "colors": one?.color(it.colors?.all, units: it.units)
    case "finds": one?.found((it.ranges ?? []).filter { $0.count == 2 })
    case "theme": if let theme = it.theme { style = theme }
    case "shortcuts": shortcuts = it.shortcuts?.all ?? [:]; theirs = Set(it.own ?? [])

    case "focus": if let one { jump(one); lead(to: one) }
    case "came": if map == nil, let id = it.id, let n = strip.column(of: id) { strip.show(n); tell(); if let one, hand.new.contains(id) { needsLayout = true; lead(to: one) } }
    case "show": if let one, let from = it.from, let to = it.to { if it.jump == true { jump(one) { one.show(from, to) }; lead(to: one) } else { one.show(from, to) } }
    case "select": if let from = it.from, let to = it.to { one?.chosen(from, to, mine: it.mine == true) }
    case "light": if let from = it.from, let to = it.to { one?.light(from, to) }
    case "latest": one?.latest()
    case "top": if let one { one.follows = false; one.top = -.greatestFiniteMagnitude; one.place() }
    case "cursor":
      if it.body == true { if let to = it.to { one?.places(to) } }
      else if let to = it.to { if let its, its.isFocused { its.setSelectedRange(NSRange(location: min(to, its.content.length), length: 0)) } }
      else if let one, one.state.console { window?.makeFirstResponder(one.view); one.write(); one.follows = true; if hand.new.contains(one.id) { lead(to: one) } }
      else { its?.focus() }
    case "write": if let one { jump(one) { one.write() } }
    case "place":
      guard let one, !(it.how == "lost" && current != nil), let place = it.data.flatMap({ try? JSONDecoder().decode(Where.self, from: Data($0.utf8)) }) else { return }
      if it.how == "before" { one.before = place } else { one.restore(place) }
    case "back": back()
    case "act": one?.tag_.acts(it.how ?? "")
    // A command that needs the page. The words of a note that the person types now belong to it.
    case "does": if let one { _ = one.tag_.act(it.how ?? "", here: one.asking != nil && one.tag_.isFocused, asked: true) } else if it.id == "page" { _ = tag_.act(it.how ?? "", asked: true) }
    case "entered": one?.entered(it.how ?? "", it.text ?? "")
    case "turn": turn(by: it.by ?? 0)
    case "column": go(column: it.n ?? 0)
    case "browse": if let url = it.text.flatMap(URL.init(string:)) { browse(url) }
    default: NSLog("the app does not know the message %@", it.kind)
    }
  }

  /// Opens an address in the browser of the person. The address of the sign-in to their bridge is for this app, which has its own key.
  public func browse(_ url: URL) {
    let its = (bridge?.environment["BRIDGE"] ?? Bridge.person) + "/sign-in"
    if url.absoluteString == its { signs = nil; signIn(new: false) } else if url.absoluteString == its + "#new" { signIn(new: true) } else { NSWorkspace.shared.open(url) }
  }
  /// Gives the machine the key of this app for the bridge. With `new` it also gives the code that the bridge printed, and makes a key if it holds none.
  private func signIn(new: Bool) {
    let file = places.disk.appendingPathComponent("bridge.passkey")
    Task { @MainActor [weak self, pass, code] in
      do {
        let record = FileManager.default.fileExists(atPath: file.path) ? try Data(contentsOf: file) : nil
        var its = ""
        if new || record == nil {
          guard let said = await code() else { self?.signs = nil; return }
          // The person can also paste the whole address that the bridge printed.
          its = String(said.split(separator: "#").last ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var key = self?.signs
        if key == nil, !new, let record { key = try await pass.open(record) }
        if key == nil { let made = try await pass.make(); try made.record.write(to: file, options: .atomic); key = made.key }
        self?.signs = its.isEmpty ? key : nil
        self?.write("page/bridge", key!.map { String(format: "%02x", $0) }.joined() + " " + its)
      } catch { self?.write("page/status", "Not signed in to the bridge: \(error.localizedDescription)") }
    }
  }
  private func asksCode() async -> String? {
    guard let window else { return nil }
    let ask = NSAlert(), field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    ask.messageText = "Sign in to the bridge"; ask.informativeText = "Paste the code that the bridge printed in your terminal. The bridge then knows this app."
    ask.accessoryView = field; ask.addButton(withTitle: "Sign in"); ask.addButton(withTitle: "Cancel"); ask.window.initialFirstResponder = field
    return await ask.beginSheetModal(for: window) == .alertFirstButtonReturn ? field.stringValue : nil
  }

  // MARK: Columns and windows

  /// Shows exactly the columns and windows that `rows` lists.
  private func lay(_ rows: [Message.Column]) {
    // A click on `Del` closes its window.
    var closed: (id: String, column: String, n: Int)?
    if let press = hand.command, press.name == "Del", let n = strip.column(of: press.id), let k = strip.columns[n].windows.firstIndex(where: { $0.id == press.id }) { closed = (press.id, strip.columns[n].id, k) }
    let from = hand.carried.flatMap(strip.column).map { strip.columns[$0].id }
    strip.lay(rows); layouts += 1; edges.forEach { $0.cancel() }
    var left = Set(windows.keys).union(columns.keys)
    for row in rows {
      if columns[row.id] == nil { let one = ColumnView(id: row.id, page: self); columns[row.id] = one; addSubview(one) }
      left.remove(row.id)
      for its in row.windows { if windows[its.id] == nil { let one = WindowView(id: its.id, page: self); windows[its.id] = one; area.addSubview(one); hand.new.insert(its.id) }; left.remove(its.id) }
    }
    if let one = talk.one, left.contains(one.id) { talk.quit(there: false) }
    for id in left { windows.removeValue(forKey: id)?.removeFromSuperview(); columns.removeValue(forKey: id)?.removeFromSuperview() }
    room(); needsLayout = true; meet()
    if let id = hand.carried, let n = strip.column(of: id), strip.columns[n].id != from { hand.carried = nil; hold(id) }
    if let closed, left.contains(closed.id), !hand.returns(from: closed.id) { next(closed.column, closed.n) }
  }
  /// Puts the pointer into the window that a click has opened or found. A command of a tag leaves it where it is, for another click, unless the window is new.
  private func lead(to one: WindowView) {
    let new = hand.new.contains(one.id)
    if map == nil && (new || hand.command == nil) { layoutSubtreeIfNeeded(); hand.follow(to: screen(one.spot), opens: new ? one.id : nil) }
  }
  /// Keeps the pointer on the handle of a window or a column that has moved.
  private func hold(_ id: String) {
    layoutSubtreeIfNeeded()
    if let handle = windows[id]?.handle ?? columns[id]?.handle, handle.superview?.isHidden == false { hand.follow(to: screen(handle.convert(NSPoint(x: handle.bounds.midX, y: handle.bounds.midY), to: nil))) }
  }
  /// After `Del`, puts the pointer on the `Del` of the window that came up to the place `n` of a column, for another click.
  private func next(_ column: String, _ n: Int) {
    guard map == nil, let row = strip.seen.map({ strip.columns[$0] }).first(where: { $0.id == column }), n < row.windows.count, let tag = windows[row.windows[n].id]?.tag_ else { return }
    layoutSubtreeIfNeeded()
    if let del = tag.words.first(where: { tag.content.substring(with: $0) == "Del" }), let box = tag.boxes(del).first { hand.follow(to: screen(tag.convert(NSPoint(x: box.minX + 4, y: box.maxY - 4), to: nil))) }
  }
  private func screen(_ point: NSPoint) -> NSPoint { window?.convertPoint(toScreen: point) ?? point }
  private func dress() {
    let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    look = Look(style, dark: style.scheme == "dark" || (style.scheme != "light" && dark))
    window?.appearance = style.scheme == "dark" ? NSAppearance(named: .darkAqua) : style.scheme == "light" ? NSAppearance(named: .aqua) : nil
    window?.backgroundColor = look.top
    bar.color = look.top; under.color = look.line; area.color = look.paper; tag_.look = look; numbers.look = look; status.look = look; strip.narrowest = look.style.number("column_width", 320)
    windows.values.forEach { $0.dress() }; columns.values.forEach { $0.dress() }; needsLayout = true
  }
  public override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); if style.scheme == "both" { dress() } }
  public override func viewDidMoveToWindow() { dress() }
  public override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); hand.forget(); strip.width = size.width; strip.settle(); needsLayout = true; room() }

  public override func layout() { speed.timed(Speed.layout) { super.layout(); place(); list.stand(); full.stand() } }
  private func place() {
    let wide = bounds.width, right = min(status.wide, wide * 0.6), middle = min(numbers.wide, wide * 0.4), high = tag_.height(in: max(wide - 8 - right - middle, 60)) + 1
    bar.frame = NSRect(x: 0, y: 0, width: wide, height: high); under.frame = NSRect(x: 0, y: high - 1, width: wide, height: 1)
    tag_.setFrameOrigin(NSPoint(x: 8, y: 0)); numbers.frame = NSRect(x: wide - right - middle, y: 0, width: middle, height: high - 1); status.frame = NSRect(x: wide - right, y: 0, width: right, height: high - 1)
    area.frame = NSRect(x: 0, y: high, width: wide, height: max(bounds.height - high, 0)); failure?.frame = area.frame
    strip.settle()
    if let map { columns.values.forEach { $0.isHidden = true }; edges.forEach { $0.isHidden = true }; return map.stand() }
    if area.bounds.size != area.frame.size || area.bounds.origin != .zero { area.bounds = NSRect(origin: .zero, size: area.frame.size); area.color = look.paper }
    let shown = strip.seen, widths = strip.widths; var x = 0.0, lines: [(NSRect, () -> ((CGFloat) -> Void), Bool)] = []
    for (n, column) in strip.columns.enumerated() where !shown.contains(n) {
      columns[column.id]?.isHidden = true; column.windows.forEach { windows[$0.id]?.isHidden = true }
    }
    for (place, n) in shown.enumerated() {
      let column = strip.columns[n], width = place == shown.count - 1 ? wide - x : widths[place].rounded(), view = columns[column.id]!
      view.isHidden = false; view.handle.label = String(n + 1)
      let left = place == 0 ? 0 : 1.0
      view.place = NSRect(x: x + left, y: high, width: width - left, height: area.frame.height); view.stand()
      let all = column.windows.map { windows[$0.id]! }, above = view.barHeight, room = area.frame.height - above
      all.forEach { $0.widen(width - left) }
      let sizes = divided(room, shares: column.windows.map(\.size), least: Strip.lowest, most: all.map { $0.most })
      var y = above
      for (k, one) in all.enumerated() {
        one.isHidden = false; one.frame = NSRect(x: x + left, y: y.rounded(), width: width - left, height: (y + sizes[k]).rounded() - y.rounded())
        // A tag that needs another number of rows changes the parts of a window whose frame is the same.
        one.fit()
        if k > 0 { lines.append((NSRect(x: x, y: high + y.rounded() - 3, width: width, height: 6), { [weak self] in self?.dividing(all[k - 1], one) ?? { _ in } }, false)) }
        y += sizes[k]
      }
      if place > 0 { lines.append((NSRect(x: x - 4, y: high, width: 9, height: area.frame.height), { [weak self] in
        let was = widths[place - 1]; return { by in self?.strip.divide(place: place - 1, size: was + by); self?.needsLayout = true }
      }, true)) }
      x += width
    }
    // The lines lie above the windows, and a line that is dragged stays the same view.
    while edges.count > lines.count { edges.removeLast().removeFromSuperview() }
    while edges.count < lines.count { let one = Edge(); one.end = { [weak self] in self?.keep() }; edges.append(one); addSubview(one, positioned: .above, relativeTo: area) }
    for (edge, line) in zip(edges, lines) { edge.look = look; edge.isHidden = false; edge.frame = line.0; edge.begin = line.1; edge.across = line.2; edge.needsDisplay = true }
    numbers.all = strip.columns.enumerated().map { n, column in
      let its = column.windows.compactMap { windows[$0.id] }, state = Numbers.states.first { state in its.contains { $0.work == state.0 } }
      let about = its.map { one in ([one.name.isEmpty ? "a window without a name" : one.name] + Numbers.states.filter { $0.0 == one.work }.map(\.1)).joined(separator: " ") }.joined(separator: ", ")
      return Numbers.One(state: state?.0, seen: shown.contains(n), empty: its.isEmpty, about: "\(n + 1): \(about.isEmpty ? "empty" : about)")
    }
    tell()
  }
  /// Writes the present heights of the windows in view into the layout, in points.
  func measured() { for n in strip.seen { for k in strip.columns[n].windows.indices { strip.columns[n].windows[k].size = max(windows[strip.columns[n].windows[k].id]!.frame.height, 1) } } }
  /// Starts to divide the space of two windows.
  private func dividing(_ a: WindowView, _ b: WindowView) -> (CGFloat) -> Void {
    measured(); a.sized = true; b.sized = true
    let was = a.frame.height, both = was + b.frame.height
    return { [weak self] by in
      guard let self, let n = self.strip.column(of: a.id), let k = self.strip.columns[n].windows.firstIndex(where: { $0.id == a.id }), k + 1 < self.strip.columns[n].windows.count else { return }
      let size = max(Strip.lowest, min(both - Strip.lowest, was + by))
      self.strip.columns[n].windows[k].size = size; self.strip.columns[n].windows[k + 1].size = both - size; self.needsLayout = true
    }
  }
  /// Follows the mouse that was pressed on the box of the window or column `id`. A click gives it all the space.
  func drag(_ id: String, _ down: NSEvent) {
    measured()
    // Each move starts from the layout before the drag, so the path of the mouse has no effect on the result.
    let was = strip, one = windows[id], layouts = layouts; var moved = false
    while let event = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      let at = event.locationInWindow
      if self.layouts != layouts && (moved || event.type != .leftMouseUp) { numbers.dragging = false; numbers.onto = nil; return }
      if event.type == .leftMouseUp { speed.hears(event); break }
      if !moved && hypot(at.x - down.locationInWindow.x, at.y - down.locationInWindow.y) < 4 { continue }
      moved = true; NSCursor.closedHand.set(); numbers.dragging = one != nil; drop(id, at: area.convert(at, from: nil), from: was)
      numbers.onto = one == nil ? nil : numbers.number(at: numbers.convert(at, from: nil))
      if numbers.onto != nil { strip = was }
      needsLayout = true; layoutSubtreeIfNeeded()
    }
    let onto = numbers.onto; numbers.dragging = false; numbers.onto = nil; needsLayout = true
    hand.clicked(); hand.asks()
    if let onto { if strip.column(of: id) != onto - 1 { hand.carried = id }; return write("\(id)/ctl", "move \(onto)") }
    if !moved { layoutSubtreeIfNeeded(); measured(); one?.sized = true; strip.most(id) }
    keep(); hold(id)
  }
  /// Moves a window or a column to `point` of the area below the tag of the page. `was` is the layout before.
  func drop(_ id: String, at point: NSPoint, from was: Strip) {
    strip = was
    guard windows[id] != nil else { strip.put(column: id, x: point.x); return }
    var side = 0.0, place = 0; let widths = strip.widths
    while place < widths.count - 1 && point.x >= side + widths[place] { side += widths[place]; place += 1 }
    let n = strip.seen[place], above = columns[strip.columns[n].id]!.barHeight
    strip.put(window: id, into: n, y: point.y - above, room: area.frame.height - above)
  }
  /// Reports the present layout.
  func keep() {
    hand.forget()
    room(); tell()
    let share = { (size: Double) in max(size, 0.001) }
    write("page/layout", json(strip.columns.map { ["id": $0.id, "size": share($0.size), "windows": $0.windows.map { ["id": $0.id, "size": share($0.size)] }] }))
  }
  /// Reports the columns in view, which the program uses to place a new window, and the widths, which it stores.
  private func tell() {
    guard !strip.columns.isEmpty, let first = strip.first, machine != nil, !edges.contains(where: { $0.held && $0.across }) else { return }
    let known = Dictionary(uniqueKeysWithValues: strip.known.map { (String($0), $1) }), now = json(["first": first, "fits": strip.fits, "shares": json(known)])
    if now != told { told = now; write("page/view", now) }
  }
  /// Reports the space, which the program uses to place a new window: the height of each column, and of the tag and the full text of each window.
  func room() {
    guard rooming == nil else { return }
    rooming = .scheduledTimer(withTimeInterval: 0.06, repeats: false) { [weak self] _ in
      guard let self else { return }
      self.rooming = nil; self.needsLayout = true; self.layoutSubtreeIfNeeded()
      // The windows out of view get the width of the place where they would be, so that their heights are right.
      let shown = self.strip.seen, widths = self.strip.widths
      for (n, column) in self.strip.columns.enumerated() where !shown.contains(n) {
        let place = ((n - self.strip.at) % widths.count + widths.count) % widths.count
        let left = place == 0 ? 0.0 : 1; self.columns[column.id]!.place.size.width = widths[place].rounded() - left
        column.windows.forEach { self.windows[$0.id]?.widen(widths[place].rounded() - (place == 0 ? 0 : 1)) }
      }
      let all = self.columns.values.map { ["id": $0.id, "height": max(self.area.frame.height - $0.barHeight, 0)] as [String: Any] } + self.windows.values.map { ["id": $0.id, "tag": $0.barHeight, "text": $0.textHeight] }
      self.write("page/room", json(["width": self.bounds.width, "zone": TimeZone.current.identifier, "parts": all]))
    }
  }

  // MARK: The view

  /// Moves the view by `by` columns.
  func turn(by: Int) { if map != nil { return }; strip.turn(by: by); needsLayout = true; layoutSubtreeIfNeeded(); meet() }
  /// Goes to the column with the number `n`, from 1: to the window in it where the person was last.
  func go(column n: Int) {
    guard strip.columns.indices.contains(n - 1) else { return }
    if let map { return map.close(strip.columns[n - 1].id) }
    if let one = last(strip.columns[n - 1]) { jump(one) } else { strip.show(n - 1); needsLayout = true }
  }
  private func last(_ column: Message.Column) -> WindowView? {
    if let one = columns[column.id]?.last, column.windows.contains(where: { $0.id == one.id }) { return one }
    return column.windows.first.flatMap { windows[$0.id] }
  }
  /// Brings the column of a window into view.
  func sees(_ one: WindowView) { if let n = strip.column(of: one.id) { strip.show(n); needsLayout = true; layoutSubtreeIfNeeded() } }
  /// If the active window left the view, makes a window in view active.
  private func meet() {
    guard map == nil, let current, windows[current.id] === current, let n = strip.column(of: current.id), !strip.seen.contains(n) else { return }
    if let one = strip.seen.compactMap({ last(strip.columns[$0]) }).first { window?.makeFirstResponder(one.view); choose(one); one.place() }
  }
  /// Makes a window active.
  func choose(_ one: WindowView) {
    if current !== one {
      if current?.state.quoting == true { current?.noted() }
      current?.saw(); let was = current; current = one
      was?.tag_.needsDisplay = true; one.tag_.needsDisplay = true
      if let n = strip.column(of: one.id) { columns[strip.columns[n].id]?.last = one }
    }
    one.saw()
  }
  /// Jumps to a window, which `go` shows. `Back` returns from there.
  func jump(_ to: WindowView, _ go: () -> Void = {}) {
    let from = current.flatMap { windows[$0.id] == nil ? nil : $0.position }
    sees(to); go(); window?.makeFirstResponder(to.view); choose(to)
    guard let from else { return }
    write("page/ctl", "jumped \(json(["n": step, "from": from, "to": to.position]))"); step += 1
  }
  func back() { if step > 0 { step -= 1; write("page/ctl", "go \(step)") } }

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
    // Escape stops the microphone, unless it ends something else first.
    if event.keyCode == 53, talk.live, map == nil, (at as? Tag)?.window_?.seeking == nil, (at as? NSTextView)?.hasMarkedText() != true { talk.stop(); return true }
    guard let does = Self.name(event).flatMap({ shortcuts[$0] }) else { return false }
    if let text = at as? NSTextView, text.hasMarkedText() || text.isFieldEditor { return false }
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
    swipe.x += far(event.scrollingDeltaX); swipe.y += far(event.scrollingDeltaY)
    if swipe.done || max(abs(swipe.x), abs(swipe.y)) <= 80 { return true }
    swipe.done = true
    if abs(swipe.x) > abs(swipe.y) { turn(by: swipe.x < 0 ? 1 : -1) } else { step(by: swipe.y < 0 ? 1 : -1) }
    return true
  }
  /// Goes to the next window below or above in the column under the pointer, and the program makes it larger. In a column that is not active, this is the
  /// window where the person was last. static/app.js has the same rule (`view.step`).
  private func step(by: Int) {
    let at = area.convert(window!.convertPoint(fromScreen: hand.pointer.at), from: nil); var side = 0.0
    guard area.bounds.contains(at) else { return }
    for (n, width) in zip(strip.seen, strip.widths) {
      defer { side += width }
      guard at.x >= side, at.x < side + width, let last = last(strip.columns[n]) else { continue }
      let all = strip.columns[n].windows, next = last === current ? all.firstIndex { $0.id == last.id }! + by : nil
      if let next, !all.indices.contains(next) { return }
      let one = next.map { windows[all[$0].id]! } ?? last
      window?.makeFirstResponder(one.view); choose(one); one.place(); write("\(one.id)/ctl", "raise")
      return
    }
  }
  /// Opens the files or the image of the clipboard. If it also has text, such as cells of a table, returns false.
  func pasted(_ beside: WindowView?) -> Bool {
    let board = NSPasteboard.general, files = board.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    return !files && board.string(forType: .string) != nil ? false : bring(board, beside: beside)
  }
  /// Stores files from outside, and opens each in a new window beside `one`. Returns false if there are none.
  func bring(_ board: NSPasteboard, beside one: WindowView?) -> Bool {
    if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty { bring(files, beside: one); return true }
    guard let image = board.data(forType: .png) ?? board.data(forType: .tiff).flatMap({ NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }) else { return false }
    send("image.png", beside: one) { image }; return true
  }
  func bring(_ files: [URL], beside one: WindowView?) { for file in files { send(file.lastPathComponent, beside: one) { try Data(contentsOf: file) } } }
  private func send(_ name: String, beside one: WindowView?, _ read: () throws -> Data) {
    var its: [String: Any] = ["name": name]; its["window"] = one?.id ?? current?.id
    do { its["data"] = try read().base64EncodedString() } catch { its["fault"] = error.localizedDescription }
    write("page/drop", json(its))
  }
}

/// What the page shows when there is no machine: the ways to start it, and what its programs wrote.
private final class Failure: Plain {
  var start: (_ plain: Bool) -> Void = { _ in }
  private let line: Status, text: Text, scroll = NSScrollView()
  init(look: Look, faults: String, _ ways: [Piece]) {
    line = Status(look: look); text = Text(look: look)
    super.init(frame: .zero)
    color = look.paper; scroll.documentView = text; scroll.hasVerticalScroller = true; scroll.drawsBackground = false; text.autoresizingMask = .width; text.isEditable = false; text.put(faults)
    line.pieces = ways
    line.follow = { [weak self] piece, _ in self?.start(piece.link == "!plain") }
    addSubview(line); addSubview(scroll)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() { super.layout(); line.frame = NSRect(x: 16, y: 8, width: bounds.width - 32, height: 36); scroll.frame = NSRect(x: 16, y: 52, width: max(bounds.width - 32, 0), height: max(bounds.height - 60, 0)) }
}

private extension Result where Failure == Error {
  init(_ value: () async throws -> Success) async { do { self = .success(try await value()) } catch { self = .failure(error) } }
}
