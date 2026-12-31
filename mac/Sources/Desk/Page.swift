import AppKit
import Host
import UniformTypeIdentifiers

/// Keeps the person's keys, by host, and their sign-ins (`Machine.keeps`).
public protocol Keys: AnyObject {
  func all() -> [String: String]
  /// Keeps `key`, or deletes the one for `host` with nil. Any thread can call this.
  func keep(_ key: String?, for host: String) throws
}

/// What belongs to one environment: its name, its folder, its keys, what runs its machine, and its programs while it is closed. Without `nap`, each start
/// starts them anew.
public struct Environment {
  let name: String, places: Places, computer: Computer, keys: Keys, carry: Carry, nap: Nap?
  public init(name: String, places: Places, computer: Computer, keys: Keys, carry: Carry, nap: Nap? = nil) { self.name = name; self.places = places; self.computer = computer; self.keys = keys; self.carry = carry; self.nap = nap }
}

/// Draws the windows that static/home/apps/windows/main.tl holds, and reports the actions of the person to it. The page has a tag and columns, a column has
/// a tag and windows, and a window has a tag and a body. The page makes no decisions about them. This is the native form of static/app.js.
public final class Page: NSView, Owner {
  public let id = "page"
  var page: Page? { self }
  var active: Bool { false }
  /// The open environment, and what returns another one by its name.
  private var opened: Environment
  private let folders: Folders, environment: (_ name: String) -> Environment
  private var places: Places { opened.places }
  private var keys: Keys { opened.keys }
  private var vault: Vault { Vault(places) }
  private let seal: Seal
  /// Gives the key of this app for the computer of the person.
  private let pass: Seal
  /// Asks the person for the code that `cosmic machine --page` printed. Returns nil if they cancel.
  public lazy var code: @MainActor () async -> String? = { [weak self] in await self?.asksCode() }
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
  /// The active window, and the number of the last call that named it.
  private(set) weak var current: WindowView?
  private var chose = 0
  private(set) lazy var tag_ = Tag(look: look, owner: self)
  private(set) lazy var talk = Talk { [weak self] one, line in self?.write("\(one.id)/ctl", line) }
  let area = Plain()
  /// The map of all windows, while it is open.
  var map: Map?
  private let bar = Plain(), under = Plain()
  let numbers: Numbers
  let status: Status
  private var failure: Failure?
  /// The sign of work in the middle of the page, while the machine starts and has no windows yet.
  private var dawn: Orbit?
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
  private var rooming: Timer?, swipe = (x: 0.0, y: 0.0, done: false, at: 0.0, on: false)
  /// How far the view is from its place, in points to the right, and the move there. The columns follow a scroll with resistance, and go to their places after it.
  private(set) var slide = 0.0
  private let glide = Glide()
  /// The windows of a column that a scroll changes: their heights before it, and the part of the way to the new ones.
  private var grows: (column: String, from: [String: Double], part: Double)?, climb = Glide(), ends: Timer?
  /// Whether nothing moves.
  var rests: Bool { slide == 0 && grows == nil }
  /// How many windows a column shows.
  private(set) var rows = 3
  /// What the numbers of the columns and the letters of the windows show, by the ids of these.
  private var signs_: [String: Message.Sign] = [:]
  /// Counts the layouts of the program. A drag goes on from a new one, because it can name other windows.
  private var layouts = 0

  public init(_ name: String, of folders: Folders, seal: Seal, pass: Seal, environment: @escaping (_ name: String) -> Environment) {
    self.folders = folders; self.environment = environment; opened = environment(name); self.pass = pass; self.seal = seal
    style = Style()
    look = Look(style, dark: true); numbers = Numbers(look: look); status = Status(look: look)
    super.init(frame: .zero)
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
  /// A press begins, anywhere.
  func clicked() { full.pressed(); hand.clicked() }
  /// The list below `Go` and `Do`.
  let list = Choices()
  /// The box with the full time.
  let full = Full()
  /// Records how long things take. The machine keeps the records.
  private(set) lazy var speed = Speed(self, disk: { [weak self] in self?.places.disk }) { [weak self] records in
    guard let machine = self?.machine else { return false }
    machine.call("page/measure", records, n: 0); return true
  }

  // MARK: The machine

  /// Starts the machine. With `plain` it runs the original of each program. A locked machine first asks the person.
  public func start(plain: Bool = false) {
    window?.title = opened.name.isEmpty ? "cosmic" : "\(opened.name) - cosmic"
    speed.starting(); failure?.removeFromSuperview(); failure = nil; starts += 1; empty(); dawn?.removeFromSuperview(); dawn = nil; pictures = pictures.mapValues { ("", $0.image) }
    (writing, calls, seen, chose, climbs, ready) = ([:], 0, 0, 0, nil, false); status.pieces = []; tag_.put("Loading cosmic"); tag_.words = []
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
    loads(); Task { [computer = opened.computer] in await computer.look() }
    self.plain = plain; speed.running()
    let carrier: Carrier; let kept = opened.nap?.take(disk: key), saved = plain ? nil : kept
    if plain { opened.nap?.forget() }
    do {
      try FileManager.default.createDirectory(at: places.disk, withIntermediateDirectories: true)
      try vault.clean(); carrier = try opened.carry.machine(plain, key != nil, ["COMPUTER": places.computer])
    } catch { return failed("the machine did not start: \(error.localizedDescription)", "") }
    let machine = Machine(carrier, first: "/boot/main.tl", able: ["Draw", "Lock", "Talk"], key: key); self.machine = machine
    machine.heard = { [weak self, weak machine] all in guard let self else { return }
      // A message can end this machine.
      for one in all where machine === self.machine { self.speed.draws(one.kind.rawValue) { self.heard(one) } }
      self.needsLayout = true
    }
    machine.keeps = { [keys] in try keys.keep($0, for: $1) }
    machine.failed = { [weak self, weak machine] why, faults in
      guard let self, machine === self.machine else { return }
      // A saved machine that ends before it answers starts anew.
      if self.waits != nil { self.waits = nil; self.start() } else { self.failed(why, faults) }
    }
    do {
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
    guard let nap = opened.nap, let machine, !plain, waits.map({ $0.timeIntervalSinceNow > -5 }) ?? ready else { return stop() }
    speed.records.flush()
    // Another version of the app starts the programs anew, with what they have stored.
    calls += 1; machine.stores(n: calls)
    self.machine = nil; nap.save(machine, disk: key)
  }
  /// Closes this environment as the app does, and opens the environment `name`. If the name cannot be that of a folder, this one stays.
  private func opens(_ name: String) {
    if name == opened.name { return write("page/status", "This environment is open already") }
    let next = environment(name)
    do { try FileManager.default.createDirectory(at: next.places.disk, withIntermediateDirectories: true) } catch { return write("page/status", "This environment cannot open: \(error.localizedDescription)") }
    close(); (opened, key, pictures) = (next, nil, [:]); start()
  }
  /// The name of the open environment.
  public var named: String { opened.name }
  private func failed(_ why: String, _ faults: String) {
    // A change of the person in one of the programs can be the reason. The original programs can repair it.
    ended(why, faults, [Piece(text: "Start again", link: "!again"), Piece(text: " "), Piece(text: "Start with the original files", link: "!plain"), Piece(text: " Your files stay in ~/")])
  }
  /// Says why there is no machine, and gives the ways to start it.
  private func ended(_ why: String, _ faults: String, _ ways: [Piece]) {
    machine = nil; tag_.put(why); status.pieces = []; empty(); needsLayout = true; failure?.removeFromSuperview()
    let view = Failure(look: look, faults: faults, ways + folders.others(than: opened.name)); failure = view; addSubview(view)
    view.go = { [weak self] link in if let name = Folders.name(in: link) { self?.opens(name) } else { self?.start(plain: link == "!plain") } }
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
        let vault = self.vault, carry = self.opened.carry, now = self.starts, done = await Task.detached { Result { try vault.lock(key: made.key, record: made.record, by: carry) } }.value
        guard now == self.starts else { return }
        if case .failure(let error) = done, (try? vault.record) == nil { return self.failed("The machine is not locked, and its files are unchanged", error.localizedDescription) }
        self.key = made.key; self.start()
      }
    }
  }

  /// Writes `data` to `path`, as a program does.
  /// `lines` is the number of lines that the person has ended in a text for a program.
  func write(_ path: String, _ data: String, lines: Int = 0, at: Int? = nil) {
    calls += 1; speed.sends(calls, path, data)
    // A line of `ctl` does not change a text here, so it needs no confirmation.
    if !path.hasSuffix("/ctl") { writing[path] = calls }
    var more = lines > 0 ? ["lines": lines] : [:]; if let at { more["at"] = at }
    // The last update of the text in which the person made this change or this selection. The program keeps what others have added since.
    if path.hasSuffix("/body") || path.hasSuffix("/ctl") || path.hasSuffix("/sel"), let on = windows[String(path.prefix { $0 != "/" })]?.on { more["on"] = on }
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
  public var settled: Bool { seen == calls && rests }
  /// Stores a key of the person outside of the machine, and lets the programs of the machine use it.
  func keep(_ key: String, for host: String, then: () -> Void = {}) {
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
    do { try keys.keep(key, for: host); machine?.keep(key, for: host); then() } catch { write("page/status", "This computer could not store the key: \(error.localizedDescription)") }
  }

  private func heard(_ it: Message) {
    // A text that the person has changed since is outdated.
    if let file = ([.tag: "tag", .body: "body", .more: "body", .draft: "draft", .cursor: it.body == true ? "body" : "tag"] as [Message.Kind: String])[it.kind], writing["\(it.id ?? "page")/\(file)"] != nil { return }
    let one = it.id.flatMap { windows[$0] }, column = it.id.flatMap { columns[$0] }, its = it.id == "page" ? tag_ : one?.tag_ ?? column?.tag_
    switch it.kind {
    case .did:
      seen = it.n ?? 0; speed.did(seen, it.took ?? 0); writing = writing.filter { $0.value > seen }; windows.values.forEach { $0.ink.did(seen) }; map?.drops(seen)
      if let error = it.error { NSLog("%@", error) }
      if it.n == 0, waits != nil { waits = nil; if it.error != nil { stop(); start() } }
    case .ready: ready = true; folders.ran(opened.name); speed.ready(goes ? "resume" : "start")
    case .keep: if let host = it.host, let key = it.key { keep(key, for: host) }
    case .restart: stop(); start()
    case .switch: opens(it.name ?? "")
    // The key of this app is in the Secure Enclave, so there is no passkey to make.
    case .lock: if it.name == "new" { write("page/status", "This app locks with this Mac and uses no passkey. Type Lock") } else { lock() }
    case .sel: if let one { write("\(one.id)/sel", json(one.dot)) }
    case .snarf: write("page/snarf", Snarf.answer(it))
    case .info: write("page/info", Facts.text("app for the Mac", size: bounds.size, scale: window.map { Double($0.backingScaleFactor) }, disk: places.disk, locked: key != nil, keys: keys.all().keys.filter { !$0.contains(" ") }.sorted(), name: opened.name, folders: folders))
    case .map: show_map()
    case .talk: speak(one)
    case .hush: if it.how == "now" { talk.hush() } else { talk.stop() }
    case .spoken: if let one, talk.live, talk.one === one { one.spoken(it.body == true, it.from ?? 0, it.to ?? 0) }
    case .level: one?.wave.add(it.levels ?? [])
    case .said: one?.said(it.body == true, it.to ?? 0); talk.done()

    case .layout: lay(it.columns ?? [], next: it.id)
    case .strip: rows = it.rows ?? rows
    case .signs: signs_ = it.signs?.all ?? [:]; needsLayout = true
    // The new words can take another number of rows.
    case .choices: its?.choose(it.choices ?? [], it.at ?? 0)
    case .tag: if let its { let was = its.line; its.put(it.text ?? ""); if its.line != was { its.fresh = false } }; needsLayout = true
    case .words:
      let ranges = { (all: [[Int]]?) in (all ?? []).compactMap { $0.count == 2 && $0[0] <= $0[1] && $0[1] <= its!.content.length ? NSRange(location: $0[0], length: $0[1] - $0[0]) : nil } }
      if let its { its.dim = ranges(it.dim); its.words = ranges(it.ranges).filter { !its.dim.contains($0) } }
      one?.name = it.name ?? ""; one?.prints = it.prints == true
    case .status:
      if it.id == "page" { status.pieces = pieces(it.html ?? "") }
      if let column { column.status.pieces = pieces(it.html ?? ""); needsLayout = true }
      if let one {
        let was = (one.status.wide, one.says.wide, one.listens)
        one.status.pieces = pieces(it.html ?? ""); one.work = it.work ?? ""; one.listens = it.listens == true; one.says.pieces = (it.says ?? "").isEmpty ? [] : [Piece(text: it.says!)]
        // The time of a work changes each second, with the same width.
        if was != (one.status.wide, one.says.wide, one.listens) { one.needsLayout = true }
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
    case .back: break
    case .answer: one?.groups.open(it.how ?? "", it.text)
    // A command that needs the page. The words of a comment that the person types now belong to it.
    case .does: if let one { _ = one.tag_.act(it.how ?? "", here: one.asking && one.tag_.isFocused, asked: true) } else if it.id == "page" { _ = tag_.act(it.how ?? "", asked: true) }
    case .browse: if let url = it.text.flatMap(URL.init(string:)) { browse(url) }
    }
  }

  /// Opens an address in the browser of the person. The address of the sign-in to their computer is for this app, which has its own key.
  public func browse(_ url: URL) { if url.absoluteString == places.computer + "/sign-in" { signIn() } else { NSWorkspace.shared.open(url) } }
  /// Signs in to the computer with the passkey of this app. If the computer does not know it, or it is gone, this asks for the code that the computer printed. That also
  /// makes a new passkey if this one is gone.
  private func signIn() {
    // One passkey signs in all environments of this app. The person can open another one meanwhile.
    let file = folders.folder("").appendingPathComponent("computer.passkey")
    Task { @MainActor [weak self, pass, code] in
      do {
        let record = FileManager.default.fileExists(atPath: file.path) ? try Data(contentsOf: file) : nil
        var key: Data?
        if let record { key = try? await pass.open(record) }
        if let key, let computer = self?.opened.computer, try await computer.signIn(key, code: "") { self?.write("page/status", "Signed in to your computer"); return }
        guard let said = await code() else { return }
        if key == nil { let made = try await pass.make(); try made.record.write(to: file, options: .atomic); key = made.key }
        // The person can also paste the whole address that the computer printed.
        _ = try await self?.opened.computer.signIn(key!, code: String(said.split(separator: "#").last ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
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
  private func lay(_ rows: [Message.Column], next: String? = nil) {
    // A click on `Del` closes its window.
    var closed: (id: String, column: String, n: Int)?
    if let press = hand.command, press.name == "Del", let n = strip.column(of: press.id), let k = strip.columns[n].windows.firstIndex(where: { $0.id == press.id }) { closed = (press.id, strip.columns[n].id, k) }
    let from = hand.carried.flatMap(strip.column).map { strip.columns[$0].id }
    // If only the view changed, the columns move there. After a scroll, the windows grow from the heights that show now.
    let was = strip, same = strip.columns.map(\.id) == rows.map(\.id) && map == nil && !numbers.dragging && rows.count > strip.fits
    let up = climbs.flatMap(strip.column).flatMap { n in strip.columns[n].windows.contains { $0.id == next } ? n : nil }.map { n in (strip.columns[n].id, Dictionary(uniqueKeysWithValues: strip.columns[n].windows.compactMap { one in one.seen ? (one.id, Double(windows[one.id]!.frame.height)) : nil })) }
    dawn?.removeFromSuperview(); dawn = nil; map?.drops()
    strip.lay(rows)
    if same, was.at != strip.at { slides(from: slide + (was.at < strip.at ? -1 : 1) * (min(was.at, strip.at)..<max(was.at, strip.at)).reduce(0) { $0 + strip.width(of: $1) }) } else if !same { glide.stop(); slide = 0 }
    if let up, map == nil { grows = (up.0, up.1, 0); climb.run(in: self) { [weak self] part in if part < 1 { self?.grows?.part = part } else { self?.grows = nil; self?.room() }; self?.needsLayout = true } }
    layouts += 1; edges.forEach { $0.cancel() }
    var left = Set(windows.keys).union(columns.keys)
    for row in rows {
      if columns[row.id] == nil { let one = ColumnView(id: row.id, page: self); columns[row.id] = one; addSubview(one) }
      left.remove(row.id)
      for its in row.windows { if windows[its.id] == nil { let one = WindowView(id: its.id, page: self); windows[its.id] = one; area.addSubview(one); hand.new.insert(its.id) }; windows[its.id]!.how = its.how; left.remove(its.id) }
    }
    if let one = talk.one, left.contains(one.id) { talk.quit(there: false) }
    for id in left { windows.removeValue(forKey: id)?.removeFromSuperview(); columns.removeValue(forKey: id)?.removeFromSuperview() }
    room(); needsLayout = true; if up != nil || next == climbs { climbs = nil }
    if let id = hand.carried, let n = strip.column(of: id), strip.columns[n].id != from { hand.carried = nil; hold(id) }
    if let id = hand.sized, id == next || next == nil { hand.sized = nil; hold(id) }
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
    layoutSubtreeIfNeeded()
    if let del = tag.words.first(where: { tag.content.substring(with: $0) == "Del" }), let box = tag.boxes(del).first { hand.follow(to: screen(tag.convert(NSPoint(x: box.minX + 4, y: box.maxY - 4), to: nil))) }
  }
  /// Returns the place on the screen that `point` of the window has once the columns do not move any more.
  private func screen(_ point: NSPoint) -> NSPoint { let rest = NSPoint(x: point.x + slide, y: point.y); return window?.convertPoint(toScreen: rest) ?? rest }
  private func dress() {
    let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    look = Look(style, dark: style.scheme == "dark" || (style.scheme != "light" && dark))
    window?.appearance = style.scheme == "dark" ? NSAppearance(named: .darkAqua) : style.scheme == "light" ? NSAppearance(named: .aqua) : nil
    window?.backgroundColor = look.top
    bar.color = look.top; under.color = look.line; area.color = look.paper; tag_.look = look; numbers.look = look; status.look = look
    windows.values.forEach { $0.dress() }; columns.values.forEach { $0.dress() }; needsLayout = true
  }
  public override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); if style.scheme == "both" { dress() } }
  public override func viewDidMoveToWindow() { dress() }
  public override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); hand.forget(); strip.width = size.width; needsLayout = true; if machine != nil { write("page/room", json(space)) }; room() }

  /// Shows the sign of work, if the first window does not come soon.
  private func loads() {
    dawn?.removeFromSuperview(); let one = Orbit(); dawn = one; one.alphaValue = 0; one.dress(look, behind: look.paper, side: 96); addSubview(one); needsLayout = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self, weak one] in if let one, self?.dawn === one { NSAnimationContext.runAnimationGroup { $0.duration = 0.3; one.animator().alphaValue = 1 } } }
  }
  public override func layout() { speed.timed(Speed.layout) { super.layout(); place(); list.stand(); full.stand() } }
  private func place() {
    let wide = bounds.width, right = min(status.wide, wide * 0.6), middle = min(numbers.wide, wide * 0.4), high = tag_.height(in: max(wide - 8 - right - middle, 60)) + 1
    bar.frame = NSRect(x: 0, y: 0, width: wide, height: high); under.frame = NSRect(x: 0, y: high - 1, width: wide, height: 1)
    tag_.setFrameOrigin(NSPoint(x: 8, y: 0)); numbers.frame = NSRect(x: wide - right - middle, y: 0, width: middle, height: high - 1); status.frame = NSRect(x: wide - right, y: 0, width: right, height: high - 1)
    area.frame = NSRect(x: 0, y: high, width: wide, height: max(bounds.height - high, 0)); failure?.frame = area.frame
    if failure != nil { dawn?.removeFromSuperview(); dawn = nil }
    dawn?.frame = NSRect(x: ((wide - 96) / 2).rounded(), y: ((bounds.height - 96) / 2).rounded(), width: 96, height: 96)
    if let map { edges.forEach { $0.isHidden = true }; return map.stand() }
    if area.bounds.size != area.frame.size || area.bounds.origin != .zero { area.bounds = NSRect(origin: .zero, size: area.frame.size); area.color = look.paper }
    let shown = strip.seen, widths = strip.widths; var lines: [(box: NSRect, begin: () -> ((CGFloat) -> Void), end: () -> Void, across: Bool)] = []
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
      view.place = NSRect(x: x + left, y: high, width: width - left, height: area.frame.height); view.stand()
      let above = view.barHeight, room = view.free
      let sizes = divided(room, shares: its.map(\.size), least: Strip.lowest, most: all.map { $0.most })
      var y = above + view.above.high
      // Between two sizes, the windows that come and those that go show together.
      if let grows {
        let to = Dictionary(uniqueKeysWithValues: zip(its.map(\.id), sizes))
        for row in column.windows { let one = windows[row.id]!, from = grows.from[row.id], next = to[row.id]; if from == nil && next == nil { continue }
          let high = (from ?? 0) + (Double(next ?? 0) - (from ?? 0)) * grows.part; one.isHidden = false; one.frame = NSRect(x: x + left, y: y.rounded(), width: width - left, height: (y + high).rounded() - y.rounded()); y += high }
      } else { for (k, one) in all.enumerated() {
        one.frame = NSRect(x: x + left, y: y.rounded(), width: width - left, height: (y + sizes[k]).rounded() - y.rounded())
        // While the person writes in it, a tag with several rows lies over the next window if its own one is too small.
        if one.tag_.isFocused, one.barHeight > one.frame.height { one.frame.size.height = min(one.barHeight, area.frame.height - one.frame.minY); if one.frame.height > sizes[k] + 0.5 { covers = one } }
        // A tag that needs another number of rows changes the parts of a window whose frame is the same.
        one.fit()
        if k > 0 { lines.append((NSRect(x: x, y: high + y.rounded() - 3, width: width, height: 6), { [weak self] in self?.dividing(all[k - 1], one) ?? { _ in } }, { [weak self] in
          if let self, let size = self.strip.columns.lazy.flatMap(\.windows).first(where: { $0.id == all[k - 1].id })?.size { self.asks(one.id, "divide \(size)") }
        }, false)) }
        y += sizes[k]
      } }
      if place > 0 || slide != 0 { lines.append((NSRect(x: x - 4, y: high, width: 9, height: area.frame.height), { [weak self] in
        guard place > 0, place <= widths.count else { return { _ in } }
        let was = widths[place - 1], least = self?.least ?? 1; return { by in self?.strip.divide(place: place - 1, size: was + by, least: least); self?.needsLayout = true }
      }, { [weak self] in if let self, place > 0, place <= self.strip.widths.count { self.asks(column.id, "divide \(self.strip.widths[place - 1])") } }, true)) }
    }
    if let covers, area.subviews.last !== covers { area.sortSubviews({ a, b, top in
      let top = Unmanaged<NSView>.fromOpaque(top!).takeUnretainedValue(); return a === top ? .orderedDescending : b === top ? .orderedAscending : .orderedSame
    }, context: Unmanaged.passUnretained(covers).toOpaque()) }
    // The lines lie above the windows, and a line that is dragged stays the same view.
    while edges.count > lines.count { edges.removeLast().removeFromSuperview() }
    while edges.count < lines.count { let one = Edge(); edges.append(one); addSubview(one, positioned: .above, relativeTo: area) }
    for (edge, line) in zip(edges, lines) { edge.look = look; edge.isHidden = false; edge.frame = line.box; edge.begin = line.begin; edge.end = line.end; edge.across = line.across; edge.needsDisplay = true }
    numbers.all = strip.columns.enumerated().map { n, column in
      Numbers.One(state: signs_[column.id]?.state, seen: shown.contains(n), empty: column.windows.isEmpty, about: signs_[column.id]?.about ?? "")
    }
  }
  /// Returns the letters of some windows of a column, with their states.
  private func letters(_ all: [Message.Row], _ part: Range<Int>) -> [Others.One] {
    all[part].map { Others.One(id: $0.id, letter: $0.letter, state: signs_[$0.id]?.state, about: signs_[$0.id]?.about ?? "") }
  }
  /// Writes the present heights of the windows in view into the layout, in points. The sizes of the others keep their relation to these.
  func measured() {
    for n in strip.seen {
      let all = strip.columns[n].windows, sum = { (all: [Message.Row]) in all.filter { $0.seen }.reduce(0) { $0 + $1.size } }
      let now = all.map { one in var one = one; if one.seen { one.size = max(windows[one.id]!.frame.height, 1) }; return one }, was = sum(all)
      strip.columns[n].windows = now.map { one in var one = one; if !one.seen, was > 0 { one.size *= sum(now) / was }; return one }
    }
  }
  /// Starts to divide the space of two windows.
  private func dividing(_ a: WindowView, _ b: WindowView) -> (CGFloat) -> Void {
    measured(); a.sized = true; b.sized = true
    if let n = strip.column(of: a.id) { loose(n) }
    let was = a.frame.height, both = was + b.frame.height
    return { [weak self] by in
      guard let self, let n = self.strip.column(of: a.id), let k = self.strip.columns[n].windows.firstIndex(where: { $0.id == a.id }), k + 1 < self.strip.columns[n].windows.count else { return }
      let size = max(Strip.lowest, min(both - Strip.lowest, was + by))
      self.strip.columns[n].windows[k].size = size; self.strip.columns[n].windows[k + 1].size = both - size; self.needsLayout = true
    }
  }
  /// The windows of the column `n` lose the sizes that a click on a box gave them, because the person sets other ones.
  private func loose(_ n: Int) { for k in strip.columns[n].windows.indices where strip.columns[n].windows[k].how != nil { strip.columns[n].windows[k].how = nil; windows[strip.columns[n].windows[k].id]?.how = nil } }
  /// Follows the mouse that was pressed on the box of the window or column `id`. The program answers a click with another size.
  func drag(_ id: String, _ down: NSEvent) {
    measured()
    // Each move starts from the layout before the drag, so the path of the mouse has no effect on the result.
    var was = strip, layouts = layouts, moved = false, act = "", at = down.locationInWindow, side = (by: 0, since: 0.0)
    let one = windows[id]
    let ends = { [self] in numbers.dragging = false; numbers.onto = nil; needsLayout = true }
    func move() {
      moved = true; NSCursor.closedHand.set(); numbers.dragging = one != nil; act = drop(id, at: area.convert(at, from: nil), from: was)
      numbers.onto = one == nil ? nil : numbers.number(at: numbers.convert(at, from: nil))
      if numbers.onto != nil { back(to: was) }
      needsLayout = true; layoutSubtreeIfNeeded()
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
        if strip.column(of: id) == nil { return ends() }
        layouts = self.layouts; needsLayout = true; layoutSubtreeIfNeeded(); measured(); was = strip; if moved { move() }
      }
      guard let event else { continue }
      at = event.locationInWindow
      if event.type == .leftMouseUp { speed.hears(event); break }
      if moved || hypot(at.x - down.locationInWindow.x, at.y - down.locationInWindow.y) >= 4 { move() }
    }
    let onto = numbers.onto; ends()
    hand.clicked(); hand.asks()
    if let onto { if strip.column(of: id) != onto - 1 { hand.carried = id }; return write("\(id)/ctl", "move \(strip.columns.indices.contains(onto - 1) ? strip.columns[onto - 1].id : String(onto))") }
    if !moved { hand.sized = id; return write("\(id)/ctl", "size") }
    asks(id, act); hold(id)
  }
  /// Puts the columns and windows as they were in the layout `was`.
  private func back(to was: Strip) { strip = was; for column in was.columns { for one in column.windows { windows[one.id]?.how = one.how } } }
  /// Moves a window or a column to `point` of the area below the tag of the page. `was` is the layout before. Returns the act for this, with which the program
  /// does the same.
  func drop(_ id: String, at point: NSPoint, from was: Strip) -> String {
    back(to: was)
    guard windows[id] != nil else { strip.put(column: id, x: point.x); return "move \((strip.column(of: id) ?? 0) + 1)" }
    var side = 0.0, place = 0; let widths = strip.widths
    while place < widths.count - 1 && point.x >= side + widths[place] { side += widths[place]; place += 1 }
    let n = strip.seen[place], to = strip.columns[n].id, view = columns[to]!, y = point.y - view.barHeight - view.above.high
    if let from = strip.column(of: id) { loose(from) }; loose(n)
    strip.put(window: id, into: n, y: y, room: view.free, rows: rows)
    return "drop \(to) \(y)"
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
    guard rooming == nil else { return }
    rooming = .scheduledTimer(withTimeInterval: 0.06, repeats: false) { [weak self] _ in
      guard let self else { return }
      self.rooming = nil; if self.machine == nil || !self.rests { return }; self.needsLayout = true; self.layoutSubtreeIfNeeded()
      // The windows out of view get the width of the place where they would be, so that their heights are right.
      let shown = self.strip.seen
      for (n, column) in self.strip.columns.enumerated() where !shown.contains(n) {
        let wide = self.strip.width(of: n).rounded() - 1; self.columns[column.id]!.place.size = NSSize(width: wide, height: self.area.frame.height)
        column.windows.forEach { self.windows[$0.id]?.widen(wide) }
      }
      let all = self.columns.values.map { ["id": $0.id, "height": $0.free] as [String: Any] } + self.windows.values.map { one in
        var its: [String: Any] = ["id": one.id, "tag": one.barHeight, "text": one.textHeight]
        if self.map == nil && self.visible(one) { its["high"] = one.frame.height }
        if one.most.isFinite { its["most"] = one.most }
        return its
      }
      self.write("page/room", json(self.space.merging(["parts": all]) { $1 }))
    }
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
    // Escape stops the microphone, unless it ends something else first.
    if event.keyCode == 53, talk.live, map == nil, (at as? Tag)?.mode != "look", (at as? NSTextView)?.hasMarkedText() != true { talk.stop(); return true }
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
  private let line: Status, text: Text, scroll = NSScrollView()
  init(look: Look, faults: String, _ ways: [Piece]) {
    line = Status(look: look); text = Text(look: look)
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
