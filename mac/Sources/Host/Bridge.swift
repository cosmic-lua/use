import Foundation
import Security

/// The other way to the sockets of this computer: the app listens at the Unix socket `path`, and a program of the person connects to it, such as
/// `cosmic machine --to PATH` (doc/guides/host.md of cosmic). So the app needs no port, no sign-in and no cookie, and its sandbox is enough: only a
/// program of the same user can connect. Any thread can call its functions.
///
/// Each line is a JSON object. A connection that begins with `{"offers": ["proxy"]}` is a control. Its later lines can offer other names, and its
/// names go when it ends. The first control that offers a name has it. For a connection of a program of the machine to `/run/NAME.sock`, the app
/// sends `{"open": "ID", "name": "NAME"}` on that control, with a random ID. The program then makes a new connection that begins with
/// `{"opened": "ID"}`, and after that line the bytes are those of NAME. Or it says `{"refused": "ID", "error": "why"}` on the control.
public final class Bridge: @unchecked Sendable {
  public let path: String
  private let lock = NSLock()
  private var controls: [Control] = [], waiting: [String: Waiter] = [:], watchers: [() -> Void] = []

  /// One program that offers names. Only `send` and `end` touch its descriptor, under its own lock, so a descriptor that a new connection reuses
  /// gets no line that was meant for this one.
  private final class Control {
    private let lock = NSLock()
    private var file: Int32
    var names: [String] = []
    init(_ file: Int32) { self.file = file }

    func send(_ what: [String: Any]) -> Bool { lock.withLock { file >= 0 && Bridge.send(file, what) } }
    func end() { lock.withLock { if file >= 0 { close(file); file = -1 } } }
  }

  private final class Waiter {
    let came = DispatchSemaphore(value: 0)
    let by: Control
    var file: Int32 = -ECONNREFUSED
    init(_ by: Control) { self.by = by }
  }

  /// Listens at `path`, in a thread of its own. Without a place to listen, the app has only the other way (`Computer`).
  public init(_ path: String) {
    self.path = path
    unlink(path)
    let listener = socket(AF_UNIX, SOCK_STREAM, 0)
    guard listener >= 0, Self.bind(listener, path), chmod(path, 0o600) == 0, listen(listener, 64) == 0 else {
      NSLog("the bridge does not listen at %@: %s", path, strerror(errno)); if listener >= 0 { close(listener) }; return
    }
    let thread = Thread { [self] in accepts(listener) }
    thread.name = "bridge"; thread.stackSize = 1 << 19; thread.start()
  }

  /// The names that the programs offer now.
  public var offers: [String] {
    lock.withLock { var seen = Set<String>(); return controls.flatMap(\.names).filter { seen.insert($0).inserted } }
  }
  /// Calls `then` each time the names change.
  public func watch(_ then: @escaping () -> Void) { lock.withLock { watchers.append(then) } }

  /// Connects to the socket `name` of the program that offers it. Returns a descriptor for a program of the machine, or a number of errno below 0.
  public func connect(_ name: String) -> Int32 {
    guard let id = Self.random() else { return -EIO }
    let waiter: Waiter? = lock.withLock {
      guard let by = controls.first(where: { $0.names.contains(name) }) else { return nil }
      let waiter = Waiter(by); waiting[id] = waiter; return waiter
    }
    guard let waiter else { return -ECONNREFUSED }
    if waiter.by.send(["open": id, "name": name]) { _ = waiter.came.wait(timeout: .now() + 20) }
    // Under the lock, so that a connection that comes late is closed by `came`, not left with no one to read it.
    return lock.withLock { waiting[id] = nil; return waiter.file }
  }

  private func accepts(_ listener: Int32) {
    while true {
      let one = accept(listener, nil, nil)
      if one < 0 { if errno == EINTR || errno == ECONNABORTED { continue }; NSLog("the bridge stopped: %s", strerror(errno)); return }
      var user = uid_t(0), group = gid_t(0)
      guard getpeereid(one, &user, &group) == 0, user == getuid() else { close(one); continue }
      // A write after the program has gone fails, and does not end the app.
      var yes: Int32 = 1; setsockopt(one, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
      let thread = Thread { [self] in greets(one) }
      thread.name = "bridge.one"; thread.stackSize = 1 << 19; thread.start()
    }
  }

  /// Gives `file` to the one who waits for `id` from `by`, or ends the wait with none. Closes a connection that no one waits for.
  private func came(_ id: String, _ file: Int32 = -ECONNREFUSED, by: Control? = nil) {
    let given = lock.withLock { () -> Bool in
      guard let waiter = waiting[id], by == nil || waiter.by === by else { return false }
      waiting[id] = nil; waiter.file = file; waiter.came.signal(); return true
    }
    if !given, file >= 0 { close(file) }
  }

  /// Reads the first line of a new connection, and makes it a control or gives it to the one who waits for it. A connection that says nothing
  /// holds no thread for long.
  private func greets(_ one: Int32) {
    var wait = timeval(tv_sec: 20, tv_usec: 0)
    setsockopt(one, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
    let first = Self.line(one)
    wait = timeval(tv_sec: 0, tv_usec: 0)
    setsockopt(one, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
    if let id = Self.id(first?["opened"]) { came(id, one); return }
    guard let names = Self.names(first?["offers"]) else { close(one); return }
    let control = Control(one)
    control.names = names
    lock.withLock { controls.append(control); return watchers }.forEach { $0() }
    while let line = Self.line(one) {
      if let names = Self.names(line["offers"]) {
        let then = lock.withLock { control.names = names; return watchers }
        then.forEach { $0() }
      }
      if let id = Self.id(line["refused"]) {
        NSLog("the bridge has no socket: %@", (line["error"] as? String) ?? ""); came(id, by: control)
      }
    }
    let (gone, watching) = lock.withLock { () -> ([String], [() -> Void]) in
      controls.removeAll { $0 === control }
      return (waiting.filter { $0.value.by === control }.map(\.key), watchers)
    }
    control.end()
    gone.forEach { came($0) }
    watching.forEach { $0() }
  }

  /// The names in the array `value` that can be those of a socket, as host.md says, or nil if it is not an array.
  private static func names(_ value: Any?) -> [String]? {
    guard let all = value as? [Any] else { return nil }
    return all.compactMap { $0 as? String }.filter { $0.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$"#, options: .regularExpression) != nil }
  }

  /// The ID `value`, or nil if it is not a string of 1 to 64 characters.
  private static func id(_ value: Any?) -> String? {
    guard let id = value as? String, (1...64).contains(id.count) else { return nil }
    return id
  }

  /// A random ID of 128 bits, so that no other program can take a connection.
  private static func random() -> String? {
    var bytes = [UInt8](repeating: 0, count: 16)
    guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
    return bytes.map { String(format: "%02x", $0) }.joined()
  }

  /// Reads one line of JSON, a byte at a time, so that the bytes after it stay for the program.
  private static func line(_ one: Int32) -> [String: Any]? {
    var bytes = Data(), byte: UInt8 = 0
    while bytes.count < 1 << 16 {
      let got = read(one, &byte, 1)
      if got < 0, errno == EINTR { continue }
      if got <= 0 { return nil }
      if byte == 10 { return (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any] }
      bytes.append(byte)
    }
    return nil
  }

  fileprivate static func send(_ one: Int32, _ what: [String: Any]) -> Bool {
    let bytes = (try! JSONSerialization.data(withJSONObject: what)) + Data("\n".utf8)
    return bytes.withUnsafeBytes { all in
      var at = 0
      while at < all.count {
        let done = write(one, all.baseAddress! + at, all.count - at)
        if done < 0 { if errno == EINTR { continue }; return false }
        at += done
      }
      return true
    }
  }

  private static func bind(_ listener: Int32, _ path: String) -> Bool {
    var address = sockaddr_un(); address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8)
    // A path must fit in sun_path with its NUL: 104 bytes on macOS.
    guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { errno = ENAMETOOLONG; return false }
    withUnsafeMutableBytes(of: &address.sun_path) { room in room.copyBytes(from: bytes) }
    return withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } } == 0
  }
}
