import Foundation

/// The places on this computer that the app uses beside the machine.
public struct Places: Sendable {
  /// The folder with the disk of the machine, its cache and its builds.
  public var disk: URL
  /// The program `cosmic`, which runs `bridge` beside the machine.
  public var cosmic: URL
  /// The program that runs the agents of this computer (cmd/bridge/main.tl).
  public var bridge: URL
  public init(disk: URL, cosmic: URL, bridge: URL) { self.disk = disk; self.cosmic = cosmic; self.bridge = bridge }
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

/// A service that the person can sign in to with a program of the machine: a line of static/home/services.json, which lib/services.tl there explains.
public struct Service: Codable, Sendable {
  public let name: String, host: String, code: String, token: String, variable: String
  /// Returns the services in the folder `home`, with the files that a person finds in their home folder at first.
  public static func all(in home: URL) throws -> [Service] { try JSONDecoder().decode([Service].self, from: Data(contentsOf: home.appendingPathComponent("services.json"))) }
  /// The name by which the app keeps what the machine knows of the sign-in to `host`, beside the keys. No host has a space in its name.
  static func kept(_ host: String) -> String { "sign-in \(host)" }
}

/// What runs a program, such as `cosmic machine`, and carries its bytes: the native host of cosmic in this process (mac/Sources/Inside).
public protocol Carrier: AnyObject {
  /// The services that the person can sign in to in this machine.
  var services: [Service] { get }
  /// Starts the program. Each function is called on any thread: with bytes of the output and of the errors, and once with the status, after the last bytes.
  func start(output: @escaping (Data) -> Void, errors: @escaping (Data) -> Void, ended: @escaping (Int) -> Void) throws
  /// Writes to the input. This waits while the input is full.
  func write(_ bytes: Data)
  /// Ends the input. A machine then ends when its programs have ended.
  func close()
  /// Ends the program now.
  func end()
}

/// Prepares a program that runs in this process.
public struct Carry {
  /// Prepares a machine. With `plain` it runs the original of each program, and not the person's version. With `locked` its disk is encrypted, and `variables`
  /// are more variables for its programs.
  public let machine: (_ plain: Bool, _ locked: Bool, _ variables: [String: String]) throws -> Carrier
  /// Prepares the program that locks the disk (mac/lock.tl). `copy` is the name of the copy that it makes.
  public let lock: (_ copy: String) throws -> Carrier
  public init(machine: @escaping (_ plain: Bool, _ locked: Bool, _ variables: [String: String]) throws -> Carrier, lock: @escaping (_ copy: String) throws -> Carrier) { self.machine = machine; self.lock = lock }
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
  private struct Event: Decodable { var id: String?, output: String?, fd: Int?, exit: Int?, error: String?, sign_in: SignIn? }
  private struct SignIn: Decodable { var host: String, state: String, key: String? }

  /// Takes the messages of the window program, in their order.
  public var heard: ([Message]) -> Void = { _ in }
  /// Stores a text by its name, as the person's key for a host, or deletes it with nil. The next machine gets it back in the `keys` of `start`. The machine
  /// calls this on another thread, before `stop` returns.
  public var keeps: @Sendable (_ text: String?, _ name: String) throws -> Void = { _, _ in }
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

  /// Starts the machine. `keys` are the person's keys by host, which its programs can use and cannot read, and what `keeps` got.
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
    for (host, key) in keys where !host.contains(" ") { keep(key, for: host) }
    for one in carrier.services {
      var its = ["name": one.name, "host": one.host, "code": one.code, "token": one.token]
      its["state"] = keys[Service.kept(one.host)]
      ask(["id": "", "service": its])
    }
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
    if gone.wait(timeout: .now() + seconds) != .success { carrier.end(); _ = gone.wait(timeout: .now() + 2) }
    // A sign-in that changed last is stored too.
    reading.sync {}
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
      if let its = event.sign_in {
        do { try keeps(its.key, its.host); try keeps(its.state, Service.kept(its.host)) } catch { wrong.append("the app cannot store the sign-in to \(its.host): \(error.localizedDescription)") }
      }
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
