import Foundation

/// The places on this computer that a machine uses.
public struct Places: Sendable {
  /// The folder with the disk of the machine, its cache and its builds.
  public var disk: URL
  /// The program `cosmic`.
  public var cosmic: URL
  /// The folder of the first program, `main.tl` (static/boot.tl).
  public var boot: URL
  /// The folder with the files that a person finds in their home folder at first (static/home).
  public var files: URL
  /// The program that locks the disk (mac/lock.tl).
  public var lock: URL
  /// The program that runs the agents of this computer (cmd/bridge/main.tl).
  public var bridge: URL
  public init(disk: URL, cosmic: URL, boot: URL, files: URL, lock: URL, bridge: URL) { self.disk = disk; self.cosmic = cosmic; self.boot = boot; self.files = files; self.lock = lock; self.bridge = bridge }
  /// The variables for `cosmic`.
  var environment: [String: String] {
    ProcessInfo.processInfo.environment.merging(["DISK": disk.path, "USE_FILES": files.path, "COSMIC_BUILD_HOME": "\(disk.path)/builds", "XDG_CACHE_HOME": "\(disk.path)/cache", "COSMIC_MEASURE": "\(disk.path)/measures.db", "TERM": "dumb"]) { $1 }
  }
}

/// Collects bytes, and returns each complete line of them.
struct Lines {
  private var rest = Data()
  mutating func take(_ bytes: Data) -> [Data] {
    rest.append(bytes)
    guard let last = rest.lastIndex(of: 10) else { return [] }
    let whole = rest[..<last]; let all = whole.split(separator: 10).map { Data($0) }
    rest = Data(rest[(last + 1)...])
    return all
  }
}

/// What runs `cosmic machine` and carries its bytes: a child process, or the native host of cosmic in this process (mac/Sources/Inside).
public protocol Carrier: AnyObject {
  /// Starts the machine. Each function is called on any thread: with bytes of the output and of the errors, and once with the status when it has ended.
  func start(output: @escaping (Data) -> Void, errors: @escaping (Data) -> Void, ended: @escaping (Int) -> Void) throws
  /// Writes to the input. This waits while the input is full.
  func write(_ bytes: Data)
  /// Ends the input, so that the machine ends when its programs have ended.
  func close()
  /// Ends the machine now.
  func end()
}

#if os(macOS)
/// `cosmic machine` as a child process.
public final class Child: Carrier {
  private let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
  public init(_ places: Places, plain: Bool, locked: Bool, bridge: Bridge?) {
    let disk = places.disk.path
    // The release of cosmic for all systems is also a shell script, which only a shell can start.
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", "exec \"$0\" machine \"$@\"", places.cosmic.path] + (locked ? ["--encrypted", "\(disk)/locked.db"] : ["\(disk)/machine.db"])
    var env = places.environment
    env.merge(bridge?.environment ?? [:]) { $1 }
    env["PLAIN"] = plain ? "1" : nil
    process.environment = env
    process.currentDirectoryURL = places.disk
    (process.standardInput, process.standardOutput, process.standardError) = (input, output, errors)
  }
  public func start(output took: @escaping (Data) -> Void, errors failed: @escaping (Data) -> Void, ended: @escaping (Int) -> Void) throws {
    read(output, took); read(errors, failed)
    process.terminationHandler = { ended(Int($0.terminationStatus)) }
    try process.run()
  }
  public func write(_ bytes: Data) { try? input.fileHandleForWriting.write(contentsOf: bytes) }
  public func close() { try? input.fileHandleForWriting.close() }
  public func end() {
    guard process.isRunning else { return }
    process.terminate()
    DispatchQueue.global().asyncAfter(deadline: .now() + 1) { [process] in if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
  }
}
#endif

/// Calls `took` with the bytes that come from `pipe`, until its end.
public func read(_ pipe: Pipe, _ took: @escaping (Data) -> Void) {
  pipe.fileHandleForReading.readabilityHandler = { file in
    let bytes = file.availableData
    if bytes.isEmpty { file.readabilityHandler = nil } else { took(bytes) }
  }
}

/// `cosmic machine` with the program that holds the windows (static/home/apps/windows/main.tl). It is the native form of static/worker.js. All functions and
/// answers run on the main thread.
public final class Machine {
  /// The id of the window program in the machine.
  private static let windows = "windows"
  private struct Event: Decodable { var id: String?, output: String?, fd: Int?, exit: Int?, error: String? }

  /// Takes the messages of the window program, in their order.
  public var heard: ([Message]) -> Void = { _ in }
  /// Takes the reason why the machine ended and what its programs wrote to the standard error, unless `stop` ended it.
  public var failed: (_ why: String, _ faults: String) -> Void = { _, _ in }
  /// The end of what the programs wrote to the standard error.
  public private(set) var faults = ""

  private let carrier: Carrier, first: String, key: Data?
  private let reading = DispatchQueue(label: "machine.read"), writing = DispatchQueue(label: "machine.write")
  private var events = Lines(), lines = Lines()
  private var started = false, stopping = false
  /// Is signalled when the machine has ended.
  private let gone = DispatchSemaphore(value: 0)

  /// Prepares a machine that `carrier` runs. `first` is the path of its first program (static/boot.tl), and `key` opens a locked disk.
  public init(_ carrier: Carrier, first: String, key: Data? = nil) {
    signal(SIGPIPE, SIG_IGN)
    self.carrier = carrier; self.first = first; self.key = key
  }
#if os(macOS)
  /// Prepares a machine in a child process. With `plain` it runs the original of each program, and not the person's version.
  public convenience init(_ places: Places, plain: Bool = false, key: Data? = nil, bridge: Bridge? = nil) {
    self.init(Child(places, plain: plain, locked: key != nil, bridge: bridge), first: places.boot.appendingPathComponent("main.tl").path, key: key)
  }
#endif

  /// Starts the machine. `keys` are the person's keys by host, which its programs can use and cannot read.
  public func start(keys: [String: String]) throws {
    try carrier.start(output: { [weak self] bytes in self?.reading.async { self?.take(bytes) } },
      errors: { [weak self] bytes in DispatchQueue.main.async { self?.fault(String(decoding: bytes, as: UTF8.self)) } },
      ended: { [weak self, gone] status in
        gone.signal()
        // What the machine wrote last can still wait in its pipe.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.ended("the machine ended with status \(status)") }
      })
    started = true
    // The key of the disk comes before the first request.
    if let key { writing.async { [carrier] in carrier.write(key) } }
    for (host, key) in keys { keep(key, for: host) }
    ask(["id": Self.windows, "start": ["words": [first]]])
  }

  /// Writes `data` to `path`, as the person. `n` is the number of this call, which the program returns in `did`.
  /// `more` are the other fields of the call (`Host.Call` in static/home/lib/host.tl).
  public func call(_ path: String, _ data: String, n: Int, _ more: [String: Int] = [:]) {
    ask(["id": Self.windows, "input": Data((json((["n": n, "path": path, "data": data] as [String: Any]).merging(more) { $1 }) + "\n").utf8).base64EncodedString()])
  }

  /// Gives the machine the person's key for `host`.
  public func keep(_ key: String, for host: String) { ask(["id": "", "key": ["host": host, "value": key]]) }

  /// Ends the machine. The window program stores its state when its input ends.
  public func stop(wait seconds: Double = 5) {
    guard started, !stopping else { stopping = true; return }
    stopping = true
    ask(["id": Self.windows, "eof": true])
    if gone.wait(timeout: .now() + seconds) == .success { return }
    carrier.end(); _ = gone.wait(timeout: .now() + 2)
  }

  /// Sends a request. A pipe that is full would stop the windows, so another thread writes.
  private func ask(_ request: [String: Any]) {
    let line = Data((json(request) + "\n").utf8)
    writing.async { [carrier] in carrier.write(line) }
  }

  private func take(_ bytes: Data) {
    var all: [Message] = [], wrong: [String] = [], exit: Int?
    for line in events.take(bytes) {
      guard let event = try? JSONDecoder().decode(Event.self, from: line) else { wrong.append("the app cannot read an event of the machine"); continue }
      if let error = event.error { wrong.append(error) }
      if let code = event.exit { exit = code }
      guard let text = event.output, let bytes = Data(base64Encoded: text) else { continue }
      if event.fd != 1 { wrong.append(String(decoding: bytes, as: UTF8.self)); continue }
      for line in lines.take(bytes) {
        // The line itself is not shown, because it can have a key.
        do { all.append(try JSONDecoder().decode(Message.self, from: line)) } catch { wrong.append("the app cannot read a message of the window program: \(error)") }
      }
    }
    // Without the window program the machine has nothing to do. It ends when its input ends.
    if exit != nil { writing.async { [carrier] in carrier.close() } }
    DispatchQueue.main.async { [all, wrong, exit] in
      wrong.forEach { self.fault($0) }
      if !all.isEmpty { self.heard(all) }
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
