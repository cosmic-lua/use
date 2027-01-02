import Foundation

/// The way of a machine's programs to a tailnet: the native form of static/tailnet.js. The node (static/tailnet.tl) is a program of its own beside the machine, so
/// no program of the machine can read its keys, and all of them use one connection. It starts when the machine is on a tailnet, or when a program asks for it. It
/// ends with the machine, and the next one starts it again with the state that `Factotum` keeps. Any thread can call these functions.
public final class Tailnet: @unchecked Sendable {
  /// The name of the node's state beside the keys.
  private static let name = "tailnet"
  /// Where the programs of the machine find the files of the node, which are at /net/tailnet and /net.alt/tcp (static/boot.tl), and the port of the node for each.
  public static let files = ["/dev/machine/tailnet": 3, "/dev/machine/net": 4]
  /// The port of the node for connections, and those for each socket: that of tailscaled, and `files`.
  private static let ways = 1, sockets = files.merging(["/var/run/tailscale/tailscaled.sock": 2]) { $1 }
  /// What reads and keeps the states of all machines, one after the other. So a machine that starts has what the last one kept.
  private static let keeping = DispatchQueue(label: "tailnet.keep")
  private final class Run { let carrier: Carrier; var listens = false; init(_ carrier: Carrier) { self.carrier = carrier } }

  private let factotum: Factotum
  /// Guards all below, and wakes who waits for a change of it.
  private let turn = NSCondition()
  private var asked = false, kept: Result<String?, Error>?, on_ = false, run: Run?, over = false
  public init(_ factotum: Factotum) { self.factotum = factotum }

  /// Whether the machine is on a tailnet, also while the node starts. It is nil until that is known.
  public var on: Bool? { turn.withLock { kept == nil ? nil : on_ } }
  /// Starts the node if the machine is on a tailnet.
  public func wakes() { DispatchQueue.global().async { [self] in if known() { _ = node() } } }
  /// Ends the node, and starts a new one if the machine is on a tailnet.
  public func again() { let was = turn.withLock { let was = run; run = nil; turn.broadcast(); return was }; was?.carrier.end(); wakes() }
  /// Ends the node. Programs cannot connect by it from now on.
  public func stop() { let was = turn.withLock { let was = run; (over, run) = (true, nil); turn.broadcast(); return was }; was?.carrier.end() }

  /// Connects a program to `url`, which is that of `open_url` in host.h of cosmic, and waits for that. `any` tells that a rule for all hosts let the program connect, and not one
  /// that names the host. Returns a descriptor, a number of errno below 0, or -ENOENT if the tailnet does not lead there.
  public func connect(_ url: String, any: Bool) -> Int32 {
    if url.hasPrefix("unix:"), let port = Self.sockets[String(url.dropFirst(5))] { return opens(port) }
    // The host itself has the programs of this machine and of this computer.
    guard let (_, host, port) = url.wholeMatch(of: /tcp:(\S+):(\d+)/)?.output, host.wholeMatch(of: /127\.[\d.]+|\[::1\]|localhost/) == nil else { return -ENOENT }
    // After `stop` nothing goes around a tailnet.
    guard known() else { return turn.withLock { over && (on_ || kept == nil) } ? -ECONNREFUSED : -ENOENT }
    let file = opens(Self.ways); if file < 0 { return file }
    // Only the page needs the number of a connection, for `whole`.
    let line = Data("0 tcp \(host) \(port)\(any ? " any" : "")\n".utf8)
    let said = line.withUnsafeBytes({ write(file, $0.baseAddress, $0.count) }) == line.count ? answer(file) : nil
    if said == "open" { return file }
    close(file); if said == "browser" { return -ENOENT }
    log(said ?? "the node of the tailnet ended"); return -ECONNREFUSED
  }
  /// Returns the line with which the node answers, or nil if it ended. What follows is for the program, so this reads no more.
  private func answer(_ file: Int32) -> String? {
    var line: [UInt8] = [], one: UInt8 = 0, ready = pollfd(fd: file, events: Int16(POLLIN), revents: 0)
    while line.last != 10 {
      let got = read(file, &one, 1)
      if got == 1 { line.append(one) } else if got == 0 || (errno != EAGAIN && errno != EINTR) || turn.withLock({ over }) { return nil } else { poll(&ready, 1, 1000) }
    }
    return String(decoding: line.dropLast(), as: UTF8.self)
  }
  /// Connects to `port` of the node, which it starts.
  private func opens(_ port: Int) -> Int32 { node()?.connect(port) ?? -ECONNREFUSED }

  /// Reads the state of the last machine the first time, and returns whether this one is on a tailnet. If it cannot be read, this machine goes on without
  /// a tailnet, and the next one reads it again.
  private func known() -> Bool {
    turn.withLock {
      if !asked {
        asked = true
        Self.keeping.async { [self] in
          let found = Result { try factotum.ask(["state": Self.name])["value"] as? String }
          if case .failure(let error) = found { log(error.localizedDescription) }
          let its = (try? found.get()).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
          turn.withLock { (kept, on_) = (found, its?["page.on"] as? String == "yes"); turn.broadcast() }
        }
      }
      while kept == nil, !over { turn.wait() }
      return on_ && !over
    }
  }
  /// Returns the node when it listens. Starts it if it does not run. Returns nil if it ended.
  private func node() -> Carrier? {
    // It asks for that state.
    _ = known()
    return turn.withLock {
      if over { return nil }
      if run == nil { do { let new = Run(try factotum.carry.node()); try starts(new); run = new } catch { log(error.localizedDescription) } }
      guard let one = run else { return nil }
      while run === one, !one.listens { turn.wait() }
      return run === one ? one.carrier : nil
    }
  }
  private func starts(_ one: Run) throws {
    var lines = Lines()
    try one.carrier.start(output: { [self] bytes in for line in lines.take(bytes) { hears(line, one) } }, errors: { FileHandle.standardError.write($0) },
      ended: { [self] status in
        let fault = turn.withLock { let fault = run === one; if fault { run = nil }; turn.broadcast(); return fault }
        if fault { log("the node of the tailnet ended with status \(status)") }
      })
  }
  /// Takes a line of the node. `whole` is only for the page: here the end of a connection that was cut looks as that of another one.
  private func hears(_ line: Data, _ one: Run) {
    // A node that had not started yet when `stop` ended it goes on.
    guard turn.withLock({ run === one }) else { return one.carrier.end() }
    guard let its = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return }
    if its["ready"] != nil { return turn.withLock { one.listens = true; turn.broadcast() } }
    guard let id = its["id"] as? Int else { return }
    Self.keeping.async { [self] in
      var said: [String: Any] = ["id": id]
      do { said["value"] = try does(its) } catch { log(error.localizedDescription); said["error"] = error.localizedDescription }
      one.carrier.write(Data((json(said) + "\n").utf8))
    }
  }
  /// Does what the node asks: gives its last state or the person's auth key for a control server, or keeps its state.
  private func does(_ its: [String: Any]) throws -> String? {
    if let server = its["auth_key"] as? String { return try factotum.ask(["auth_key": server])["value"] as? String }
    guard let keep = its["keep"] as? [String: Any] else { return try turn.withLock { try kept?.get() } }
    let text = keep.isEmpty ? nil : json(keep)
    turn.withLock { (kept, on_) = (.success(text), its["on"] as? Bool == true) }
    _ = try factotum.ask(["keep": ["name": Self.name, "value": text].compactMapValues { $0 }]); return nil
  }
  private func log(_ why: String) { FileHandle.standardError.write(Data("tailnet: \(why)\n".utf8)) }
}
