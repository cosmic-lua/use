import Foundation

/// The places on this computer that the app uses beside the machine.
public struct Places: Sendable {
  /// The folder with the disk of the machine, its cache and its builds.
  public var disk: URL
  /// The folder that the programs see as `/`.
  public var root: URL
  /// The address of the `cosmic machine --page` that the person starts in a terminal (`Computer`).
  public var computer: String
  /// Without `root`, that is a folder in `disk`.
  public init(disk: URL, root: URL? = nil, computer: String = "http://localhost:8100") { self.disk = disk; self.root = root ?? disk.appendingPathComponent("root"); self.computer = computer }
}

/// Collects bytes, and returns each complete line of them.
struct Lines {
  var rest = Data()
  mutating func take(_ bytes: Data) -> [Data] {
    rest.append(bytes)
    guard let last = rest.lastIndex(of: 10) else { return [] }
    let whole = rest[..<last]; let all = whole.split(separator: 10).map { Data($0) }
    rest = Data(rest[(last + 1)...])
    return all
  }
}

/// What runs a program, such as `cosmic machine`, and carries its bytes: the native host of cosmic in this process (mac/Sources/Inside).
public protocol Carrier: AnyObject {
  /// Starts the program. Each function is called on any thread: with bytes of the output and of the errors, and once with the status, after the last bytes.
  func start(output: @escaping (Data) -> Void, errors: @escaping (Data) -> Void, ended: @escaping (Int) -> Void) throws
  /// Writes to the input. This waits while the input is full.
  func write(_ bytes: Data)
  /// Ends the input. A machine then ends when its programs have ended.
  func close()
  /// Connects to the program that listens at `port` in there. Returns a descriptor, which the caller closes, or a number of errno below 0.
  func connect(_ port: Int) -> Int32
  /// Ends the program now.
  func end()
  /// Writes the program, with all that it started, to `file` by `key`, and ends it. Returns what it had not read of its input, or nil if there is nothing to go
  /// on with. The program has ended in both cases.
  func save(to file: URL, key: Data) -> Data?
  /// Prepares the program that `save` wrote to `file` in place of a new one, before `start`. Returns false if that cannot go on.
  func resume(from file: URL, key: Data) -> Bool
}

/// Prepares a program that runs in this process.
public struct Carry {
  /// Prepares a machine. With `plain` it runs the original of each program, and not the person's version. With `locked` its disk is encrypted, and `variables`
  /// are more variables for its programs, which reach a tailnet by `tailnet`.
  public let machine: (_ plain: Bool, _ locked: Bool, _ variables: [String: String], _ tailnet: Tailnet) throws -> Carrier
  /// Prepares the program that changes the person's keys (`Factotum`).
  public let keys: () throws -> Carrier
  /// Prepares the node of a machine on a tailnet (static/tailnet.tl).
  public let node: () throws -> Carrier
  /// Prepares the program that locks the disk (mac/lock.tl). `copy` is the name of the copy that it makes.
  public let lock: (_ copy: String) throws -> Carrier
  public init(machine: @escaping (_ plain: Bool, _ locked: Bool, _ variables: [String: String], _ tailnet: Tailnet) throws -> Carrier, keys: @escaping () throws -> Carrier, node: @escaping () throws -> Carrier, lock: @escaping (_ copy: String) throws -> Carrier) {
    self.machine = machine; self.keys = keys; self.node = node; self.lock = lock
  }
}

/// Calls `took` with the bytes that come from `pipe`, and `ended` after the last ones.
public func read(_ pipe: Pipe, _ took: @escaping (Data) -> Void, ended: @escaping () -> Void = {}) {
  pipe.fileHandleForReading.readabilityHandler = { file in
    let bytes = file.availableData
    if bytes.isEmpty { file.readabilityHandler = nil; ended() } else { took(bytes) }
  }
}

/// `cosmic machine` with the program that holds the windows (static/home/apps/windows/main.tl). It is the native form of static/worker.js. All functions and
/// answers run on the main thread.
public final class Machine {
  /// The id of the window program in the machine.
  private static let windows = "windows"
  private struct Event: Decodable { var id: String?, draw: Message?, eof: Bool?, output: String?, fd: Int?, exit: Int?, error: String? }

  /// Takes the messages of the window program, in their order.
  public var heard: ([Message]) -> Void = { _ in }
  /// Takes the reason why the machine ended and what its programs wrote to the standard error, unless `stop` ended it.
  public var failed: (_ why: String, _ faults: String) -> Void = { _, _ in }
  /// The end of what the programs wrote to the standard error.
  public private(set) var faults = ""

  private let carrier: Carrier, first: String, able: [String], keys: Data
  private let reading = DispatchQueue(label: "machine.read"), writing = DispatchQueue(label: "machine.write")
  private var events = Lines()
  /// The id at /dev/draw of the program that the app shows: the first one that draws, until it is gone. Only `reading` uses this and the next one.
  private var screen: String?
  /// The requests for that program before it draws.
  private var early: [[String: Any]] = []
  private var started = false, stopping = false
  /// The number of the call that `stores` waits for, and its signal.
  private var awaited: (n: Int, done: DispatchSemaphore)?
  /// Is signalled when the machine has ended.
  private let gone = DispatchSemaphore(value: 0)

  /// Prepares a machine that `carrier` runs. `first` is the path of its first program (static/boot.tl), `able` names what the app can do
  /// (static/home/lib/able.tl). `disk` opens a locked disk, and `keys` the file of the person's keys.
  public init(_ carrier: Carrier, first: String, able: [String], disk: Data? = nil, keys: Data) {
    signal(SIGPIPE, SIG_IGN)
    self.carrier = carrier; self.first = first; self.able = able; self.keys = (disk ?? Data()) + keys
  }

  /// Starts the machine. With `saved` it goes on with the machine that `Nap` saved, if that is possible, and returns true.
  @discardableResult public func start(saved: (file: URL, key: Data, rest: Nap.Rest)? = nil) throws -> Bool {
    let goes_on = saved.map { carrier.resume(from: $0.file, key: $0.key) } ?? false
    if goes_on, let rest = saved?.rest { reading.sync { (events.rest, screen) = (rest.events, rest.screen) }; writing.async { [carrier] in carrier.write(rest.input) } }
    try carrier.start(output: { [weak self] bytes in self?.reading.async { self?.take(bytes) } },
      errors: { [weak self] bytes in DispatchQueue.main.async { self?.fault(String(decoding: bytes, as: UTF8.self)) } },
      ended: { [weak self, gone] status in
        gone.signal()
        // What the machine wrote last can still wait in its pipe.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.ended("the machine ended with status \(status)") }
      })
    started = true
    // The keys of the files come before the first request.
    if !goes_on { writing.async { [carrier, keys] in carrier.write(keys) } }
    // The window program sends all that it shows.
    if goes_on { call("page/again", "", n: 0) } else { ask(["id": Self.windows, "start": ["words": [first] + able]]) }
    return goes_on
  }

  /// Saves the machine to `file` by `key` and ends it. Returns what the machine and this app had sent to each other in part.
  func save(to file: URL, key: Data) -> Nap.Rest? {
    guard started, !stopping else { return nil }
    stopping = true
    let input = carrier.save(to: file, key: key)
    if gone.wait(timeout: .now() + 2) == .timedOut { carrier.end(); _ = gone.wait(timeout: .now() + 2); return nil }
    return input.map { input in reading.sync { Nap.Rest(events: events.rest, screen: screen, input: input) } }
  }

  /// Writes `data` to `path`, as the person. `n` is the number of this call, which the program returns in `did`.
  /// `more` are the other fields of the call (`Host.Call` in static/home/lib/host.tl).
  public func call(_ path: String, _ data: String, n: Int, _ more: [String: Int] = [:]) {
    let act = (["n": n, "path": path, "data": data] as [String: Any]).merging(more) { $1 }
    reading.async { self.shown(["act": act]) }
  }
  /// Sends `request` to the program that the app shows.
  private func shown(_ request: [String: Any]) {
    if let screen { ask(request.merging(["id": screen]) { $1 }) } else { early.append(request) }
  }

  /// Lets the window program store its changes, as the call `n`, and waits for that, at most a second.
  public func stores(n: Int) {
    let done = DispatchSemaphore(value: 0); reading.sync { awaited = (n, done) }
    call("page/ctl", "store", n: n); _ = done.wait(timeout: .now() + 1)
  }

  /// Ends the machine. The window program stores its state when its screen is gone.
  public func stop(wait seconds: Double = 5) {
    guard started, !stopping else { stopping = true; return }
    stopping = true
    reading.sync { shown(["eof": true]) }
    if gone.wait(timeout: .now() + seconds) != .success { carrier.end(); _ = gone.wait(timeout: .now() + 2) }
  }

  /// Sends a request. A pipe that is full would stop the windows, so another thread writes.
  private func ask(_ request: [String: Any]) {
    let line = Data((json(request) + "\n").utf8)
    writing.async { [carrier] in carrier.write(line) }
  }

  private func take(_ bytes: Data) {
    var all: [Message] = [], wrong: [String] = [], exit: Int?, old = false
    for line in events.take(bytes) {
      let event: Event
      // The line itself is not shown, because it can have what the person wrote.
      do { event = try JSONDecoder().decode(Event.self, from: line) } catch { wrong.append("the app cannot read an event of the machine: \(error)"); continue }
      if let error = event.error { wrong.append(error) }
      if let code = event.exit { exit = code }
      if let text = event.output, let bytes = Data(base64Encoded: text) {
        let words = String(decoding: bytes, as: UTF8.self); wrong.append(words)
        // A window program of an older version, which the person has changed, draws on its standard output.
        if event.fd == 1, screen == nil, words.hasPrefix("{\"kind\":") { old = true }
      }
      guard let id = event.id else { continue }
      if let message = event.draw {
        if screen == nil { screen = id; early.forEach(shown); early = [] }
        if id == screen { all.append(message) }
      } else if event.eof == true, id == screen { screen = nil }
    }
    if let awaited, all.contains(where: { $0.kind == .did && ($0.n ?? 0) >= awaited.n }) { awaited.done.signal(); self.awaited = nil }
    // Without the window program the machine has nothing to do. It ends when its input ends.
    if exit != nil { writing.async { [carrier] in carrier.close() } }
    DispatchQueue.main.async { [all, wrong, exit, old] in
      wrong.forEach { self.fault($0) }
      if !all.isEmpty { self.heard(all) }
      if old { self.ended("~/apps/windows/main.tl is of an older version, whose messages this app does not know") }
      if let exit { self.ended("the window program ended with status \(exit)") }
    }
  }
  private func fault(_ text: String) {
    faults = String((faults + text + (text.hasSuffix("\n") ? "" : "\n")).suffix(8000))
    FileHandle.standardError.write(Data(text.utf8))
  }
  private func ended(_ why: String) {
    guard !stopping else { return }
    stopping = true
    carrier.end()
    failed(why, faults)
  }
}
