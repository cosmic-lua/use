import Foundation
import os

/// What happens to the machine, for the log of the system. It holds nothing of the person.
private let journal = Logger(subsystem: "as.cosmic.app", category: "machine")

/// What belongs to one environment: its name, its folders, the key of the person's keys (`Factotum`), what runs its machine, and its programs while it is closed. Without `nap`, each start
/// starts them anew. Without `computer`, the programs reach no services of this computer.
public struct Environment {
  public let name: String, places: Places, computer: Computer?, keys: Secret, carry: Carry, nap: Nap?
  public init(name: String, places: Places, computer: Computer? = nil, keys: Secret, carry: Carry, nap: Nap? = nil) { self.name = name; self.places = places; self.computer = computer; self.keys = keys; self.carry = carry; self.nap = nap }
}

/// What an app draws: its page. All calls come on the main thread.
public protocol Stage: AnyObject {
  /// Takes away all that the last machine has shown, and shows `words` in the tag of the page.
  func blank(_ words: String)
  /// Says why there is no machine, with what its programs wrote, and shows the links `ways`, which go to `Session.goes`.
  func ended(_ why: String, _ faults: String, _ ways: [Piece])
  /// Draws a message of the window program.
  func hear(_ message: Message)
  /// All messages that came together are drawn.
  func heard()
  func passes(_ step: Session.Step)
}

/// The machine of the open environment, from its start to its end: saved while the app is closed, locked, and started again. This is the same for each
/// app, and an app only draws what its `Stage` gets. All functions run on the main thread.
public final class Session {
  public enum Step {
    /// A start begins, which can first ask the person. It ends in `ended` or `ready`.
    case starts
    /// The person took this time to confirm that they are there, in seconds.
    case confirmed(Double)
    case runs
    /// The window program has sent its first state. With `resumed`, a saved machine went on.
    case ready(resumed: Bool)
    /// The machine ends now.
    case ends
    /// Another environment is open.
    case switched
  }
  #if os(macOS)
  static let device = "Mac"
  #else
  static let device = "device"
  #endif

  public weak var stage: Stage?
  public private(set) var opened: Environment
  public let folders: Folders
  private let environment: (_ name: String) -> Environment, seal: Seal, able: [String]
  public private(set) var machine: Machine?
  /// The way of its programs to a tailnet.
  private var tailnet: Tailnet?
  /// The key of a locked disk, from its first use until the person locks the machine again.
  private var key: Data?
  /// When a saved machine went on, until its window program answers.
  private var waits: Date?
  /// Whether a saved machine went on, and whether the machine runs the original programs, which the next start does not.
  private var resumed = false, plain = false
  /// Whether the machine is saved while the app is in the background.
  private var asleep = false
  /// Whether the program has sent its first state.
  public private(set) var ready = false
  /// How many starts there were.
  public private(set) var starts = 0
  /// The number of the last call, the last call of each path that the program has not processed, and the last one that it has.
  public private(set) var calls = 0, seen = 0
  private var writing: [String: Int] = [:]
  /// The seconds that a saved machine has to answer. In a new process on GitHub's slow simulator it needs two.
  private static let patience = 5.0
  private var vault: Vault { Vault(opened.places) }
  private var factotum: Factotum { Factotum(opened.places, secret: opened.keys, carry: opened.carry) }
  public var locked: Bool { key != nil }

  /// Opens the environment `name`, without a start. `environment` returns one by its name, `seal` makes the key of a locked disk, and `able` names what the app can do
  /// (static/home/lib/able.tl).
  public init(_ name: String, of folders: Folders, seal: Seal, able: [String], environment: @escaping (_ name: String) -> Environment) {
    self.folders = folders; self.environment = environment; self.seal = seal; self.able = able; opened = environment(name)
  }

  // MARK: Start and end

  /// Starts the machine, or goes on with a saved one. With `plain` it runs the original of each program. A locked machine first asks the person.
  public func start(plain: Bool = false) {
    starts += 1; (writing, calls, seen, ready, asleep) = ([:], 0, 0, false, false); stage?.passes(.starts); stage?.blank("Loading cosmic")
    let start = starts, found = Result { try vault.record }
    if case .failure(let error) = found { return failed("The app cannot read locked.json", error.localizedDescription) }
    guard case .success(let record?) = found, key == nil else { return run(plain) }
    stage?.blank("The machine is locked")
    let asked = Date()
    Task { @MainActor [weak self, seal] in
      let key = await Result { try await seal.open(record) }
      guard let self, start == self.starts else { return }
      switch key {
      case .success(let key): self.key = key; self.stage?.passes(.confirmed(-asked.timeIntervalSinceNow)); self.stage?.blank("Loading cosmic"); self.run(plain)
      case .failure(let error): self.closed("The machine is locked: \(error.localizedDescription)")
      }
    }
  }
  /// With `over`, what the last machine has shown is still there.
  private func run(_ plain: Bool, over: Bool = false) {
    if let computer = opened.computer { Task { await computer.look() } }
    (self.plain, ready, waits, resumed) = (plain, false, nil, false); stage?.passes(.runs)
    let kept = opened.nap?.take(disk: key), saved = plain ? nil : kept
    if plain { opened.nap?.forget() }
    leaves(); let tailnet = Tailnet(factotum); self.tailnet = tailnet
    do {
      try FileManager.default.createDirectory(at: opened.places.disk, withIntermediateDirectories: true); try vault.clean()
      let machine = Machine(try opened.carry.machine(["/boot/main.tl"] + able, plain, key != nil, opened.computer == nil ? [:] : ["COMPUTER": opened.places.computer], tailnet), disk: key, keys: try factotum.key()); self.machine = machine
      machine.heard = { [weak self, weak machine] all in guard let self else { return }
        // A message can end this machine.
        for one in all where machine === self.machine { self.heard(one) }
        self.stage?.heard()
      }
      machine.failed = { [weak self, weak machine] why, faults in
        guard let self, machine === self.machine else { return }
        // A saved machine that ends before it answers starts anew.
        if self.waits != nil { journal.error("the saved machine ended: \(why, privacy: .public)"); self.waits = nil; self.start() } else { self.failed(why, faults) }
      }
      if try machine.start(saved: saved) {
        waits = Date(); resumed = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.patience) { [weak self, weak machine] in
          if let self, let machine, machine === self.machine, self.waits != nil { journal.error("the saved machine did not answer"); self.stop(); self.start() }
        }
      } else if over { stage?.blank("Loading cosmic") }
    } catch { failed("The machine did not start: \(error.localizedDescription)", "") }
  }
  /// Ends the machine, after its programs have stored their state.
  public func stop() { stage?.passes(.ends); let machine = machine; self.machine = nil; machine?.stop(); leaves() }
  /// Ends the node of the tailnet, which is for one machine.
  private func leaves() { tailnet?.stop(); tailnet = nil }
  /// Ends the machine as the app closes. The next start goes on with its programs.
  public func close() {
    // A machine that hangs, or that did not start, is not worth saving.
    guard let nap = opened.nap, let machine, !plain, waits.map({ $0.timeIntervalSinceNow > -Self.patience }) ?? ready else { return stop() }
    stage?.passes(.ends)
    // Another version of the app starts the programs anew, with what they have stored.
    calls += 1; machine.stores(n: calls)
    self.machine = nil
    // A program that waits for the node could not be saved.
    leaves()
    if nap.save(machine, disk: key) { journal.notice("the machine was saved") } else { journal.error("the machine was not saved") }
  }
  /// Saves the machine until `wakes`. What it has shown stays.
  public func sleeps() { if machine != nil { close(); asleep = true } }
  /// Goes on after `sleeps`. The program then sends all that it shows again.
  public func wakes() { if asleep { asleep = false; (writing, seen) = ([:], calls); run(plain, over: true) } }
  /// Closes this environment as the app does, and opens the environment `name`. If the name cannot be that of a folder, this one stays.
  private func opens(_ name: String) {
    if name == opened.name { return say("This environment is open already") }
    let next = environment(name)
    do { try FileManager.default.createDirectory(at: next.places.disk, withIntermediateDirectories: true) } catch { return say("This environment cannot open: \(error.localizedDescription)") }
    close(); (opened, key) = (next, nil); stage?.passes(.switched); start()
  }
  private func failed(_ why: String, _ faults: String) {
    // A change of the person in one of the programs can be the reason. The original programs can repair it.
    ended(why, faults, [Piece(text: "Start again", link: "!again"), Piece(text: " "), Piece(text: "Use the original files", link: "!plain")], [Piece(text: " Your files stay in ~/")])
  }
  private func ended(_ why: String, _ faults: String, _ ways: [Piece], _ note: [Piece] = []) { machine = nil; leaves(); stage?.ended(why, faults, ways + folders.others(than: opened.name) + note) }
  /// Follows one of the `ways` of `Stage.ended`.
  public func goes(_ link: String?) { if let name = Folders.name(in: link) { opens(name) } else { start(plain: link == "!plain") } }

  // MARK: The lock

  private func closed(_ why: String) { ended(why, "", [Piece(text: "Unlock", link: "!unlock")]) }
  /// Forgets the key of the disk, as an app that starts.
  public func forgets() { key = nil }
  /// Locks the machine and ends its programs. The first time, this encrypts the disk.
  private func lock() {
    if key != nil { key = nil; stop(); starts += 1; return closed("The machine is locked") }
    let start = starts
    Task { @MainActor [weak self, seal] in
      let made = await Result { try await seal.make() }
      guard let self, start == self.starts else { return }
      switch made {
      case .failure(let error): self.say("The machine is not locked: \(error.localizedDescription)")
      case .success(let made):
        self.stop(); self.starts += 1; self.stage?.blank("Locking your files")
        let vault = self.vault, carry = self.opened.carry, now = self.starts, done = await Task.detached { Result { try vault.lock(key: made.key, record: made.record, by: carry) } }.value
        guard now == self.starts else { return }
        if case .failure(let error) = done, (try? vault.record) == nil { return self.failed("The machine is not locked, and its files are unchanged", error.localizedDescription) }
        self.key = made.key; self.start()
      }
    }
  }

  // MARK: Messages

  /// Writes `data` to `path`, as a program does. `lines` is the number of lines that the person has ended in a text for a program, `at` the cursor in a text with
  /// closed sections, and `on` the last update of the text of the window in `path`.
  public func write(_ path: String, _ data: String, lines: Int = 0, at: Int? = nil, on: Int? = nil) {
    calls += 1
    // A line of `ctl` does not change a text here, so it needs no confirmation.
    if !path.hasSuffix("/ctl") { writing[path] = calls }
    var more = lines > 0 ? ["lines": lines] : [:]; if let at { more["at"] = at }
    // The text in which the person made this change or this selection. The program keeps what others have added since.
    if path.hasSuffix("/body") || path.hasSuffix("/ctl"), let on { more["on"] = on }
    machine?.call(path, data, n: calls, more)
  }
  /// Says something to the person in the tag of the page.
  public func say(_ text: String) { write("page/status", text) }
  /// Does what the person answered to `asks` in the window `id`. They typed a key, or pressed the button that deletes one if `typed` is nil. No program
  /// receives the key, and none can delete one. Returns the words that the field shows if this is no key.
  public func answers(_ asks: Message.Ask, in id: String, _ typed: String? = nil) -> String? {
    let host = asks.host
    guard let typed else { changes("delete", { [weak self] in self?.write("\(id)/ctl", "forgot key:\(host)") }) { try $0.delete(host) }; return nil }
    let key = typed.trimmingCharacters(in: .whitespacesAndNewlines); if key.isEmpty { return asks.prompt }
    guard key.range(of: "^(?:\(asks.begins))\\S{8,}$", options: .regularExpression) != nil else { return asks.wrong }
    changes("store", { [weak self] in self?.write("\(id)/ctl", "typed key:\(host)") }) { try $0.add(key, for: host) }; return nil
  }
  private func changes(_ what: String, _ then: @escaping () -> Void, _ change: @escaping (Factotum) throws -> Void) {
    Task { @MainActor [weak self, factotum] in
      switch await Task.detached(operation: { Result { try change(factotum) } }).value {
      case .success: then()
      case .failure(let error): self?.say("This \(Self.device) could not \(what) the key: \(error.localizedDescription)")
      }
    }
  }
  /// Answers the question `it` of the program (static/home/lib/asks.tl) with what `does` returns, or with the error that it throws.
  public func answer(_ it: Message, _ does: () throws -> [String: Any]) {
    var its: [String: Any]
    do { its = try does() } catch { its = ["error": error.localizedDescription] }
    its["n"] = it.n ?? 0; write("page/answer", json(its))
  }
  /// What a question about a window gets that the page does not have.
  public static let away = Fault("this window is not on the page: a window opens with its first output")
  /// Answers the question `sel`. `dot` is the selection in the window, or nil if the page does not have it, and `on` the number of the last update of its text.
  public func tells(_ it: Message, dot: [String: Any]?, on: Int?) {
    answer(it) { guard let dot else { throw Self.away }; var its: [String: Any] = ["dot": dot]; its["on"] = on; return its }
  }
  /// Answers the question `info`. `app` is the name of the app, and `size` that of its page in points.
  public func tells(_ it: Message, _ app: String, size: CGSize, scale: Double?) {
    answer(it) { ["facts": Facts.all(app, size: size, scale: scale, disk: opened.places.disk, locked: locked, tailnet: tailnet?.on, name: opened.name, folders: folders)] }
  }
  /// Does what belongs to the machine, and gives the rest to the app.
  private func heard(_ it: Message) {
    // A text that the person has changed since is outdated.
    if let file = ([.tag: "tag", .body: "body", .more: "body", .draft: "draft", .cursor: it.body == true ? "body" : "tag"] as [Message.Kind: String])[it.kind], writing["\(it.id ?? "page")/\(file)"] != nil { return }
    switch it.kind {
    case .did:
      seen = it.n ?? 0; writing = writing.filter { $0.value > seen }
      if let error = it.error { NSLog("%@", error) }
      if it.n == 0, let since = waits {
        waits = nil; journal.notice("the saved machine answered after \(-since.timeIntervalSinceNow) s\(it.error.map { ": " + $0 } ?? "", privacy: .public)")
        if it.error != nil { stop(); return start() }
        tailnet?.wakes()
      }
    case .ready: ready = true; tailnet?.wakes(); folders.ran(opened.name); stage?.passes(.ready(resumed: resumed))
    case .restart: stop(); return start()
    case .switch: return opens(it.name ?? "")
    // The key of this app is in the Secure Enclave, so there is no passkey to make.
    case .lock: if it.name == "new" { say("This app locks with this \(Self.device) and uses no passkey. Type Lock") } else { lock() }; return
    case .snarf: return answer(it) { try Snarf.answer(it) }
    default: break
    }
    stage?.hear(it)
  }
}
