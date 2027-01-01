import Foundation

/// The `cosmic machine --page` that the person starts in a terminal of this computer. It gives the programs of the machine the services that the person names
/// there over WebSockets, as /guides/page of the documentation describes: `/srv/NAME` is the service NAME, whose files are then at `/n/NAME`. This is the native form of
/// services.mjs in cosmic. Any thread can call its functions.
public final class Computer: @unchecked Sendable {
  /// Its address, such as `http://localhost:8100`.
  public let address: String
  /// The file with the cookie of the sign-in, which all environments of the app share and which is valid until `cosmic machine --page` ends, and the folder with the files of the machine.
  private let file: URL, root: URL
  /// The names of the services of the machine itself, which keep their places in `/srv` (static/home/lib/served.tl).
  private let ours: Set<String>
  private let session: URLSession
  /// Hears of a sign-in in another environment of the app.
  private var hears: NSObjectProtocol?
  /// It comes from the file each time, because another environment can have signed in since.
  private var cookie: String { (try? String(contentsOf: file, encoding: .utf8)) ?? "" }

  /// `parts` is the folder that `cmd/mac/main.tl` lays out. `cookie` is the folder of the file with the cookie. Without it, that is the folder of the disk.
  public init(_ places: Places, parts: URL, cookie its: URL? = nil) {
    ours = Set(((try? FileManager.default.contentsOfDirectory(atPath: parts.appendingPathComponent("home/services").path)) ?? []).filter { $0.hasSuffix(".tl") }.map { String($0.dropLast(3)) })
    address = places.computer; file = (its ?? places.disk).appendingPathComponent("computer.cookie"); root = places.disk.appendingPathComponent("root")
    let how = URLSessionConfiguration.ephemeral; how.httpShouldSetCookies = false; how.httpCookieAcceptPolicy = .never; how.connectionProxyDictionary = [:]; how.httpMaximumConnectionsPerHost = 256
    // A connection can be silent for hours, such as while Claude Code waits for the person.
    how.timeoutIntervalForRequest = 604800
    session = URLSession(configuration: how)
    hears = NotificationCenter.default.addObserver(forName: Notification.Name("computer.signs"), object: nil, queue: nil) { [weak self] _ in
      guard let self else { return }; Task { await self.look() }
    }
  }
  deinit { if let hears { NotificationCenter.default.removeObserver(hears) } }

  private func request(_ path: String, scheme: String = "http", waits: Double = 20) -> URLRequest {
    var its = URLRequest(url: URL(string: address.replacingOccurrences(of: "http", with: scheme, options: .anchored) + path)!)
    its.timeoutInterval = waits; its.setValue(cookie, forHTTPHeaderField: "Cookie"); return its
  }
  /// Signs in with the key of this app. The first time, the computer needs the `code` that it printed. Returns false if it does not know the key and there is no code.
  public func signIn(_ key: Data, code: String) async throws -> Bool {
    var asks = request("/sign-in"); asks.httpMethod = "POST"
    asks.httpBody = try JSONEncoder().encode(["key": key.map { String(format: "%02x", $0) }.joined(), "code": code])
    let (_, answer) = try await session.data(for: asks), its = answer as? HTTPURLResponse, status = its?.statusCode ?? 0
    if status == 403 { if code.isEmpty { return false }; throw Fault("this is not the code that it printed last") }
    guard status == 204, let came = its?.value(forHTTPHeaderField: "Set-Cookie")?.split(separator: ";").first else { throw Fault("it answered \(status)") }
    try Data(came.utf8).write(to: file, options: .atomic); chmod(file.path, 0o600)
    await look(); NotificationCenter.default.post(name: Notification.Name("computer.signs"), object: nil); return true
  }
  /// Asks for the names of the services, and puts them into `/srv`. There are none before the sign-in.
  public func look() async {
    var asks = request("/services", waits: 5); asks.cachePolicy = .reloadIgnoringLocalCacheData
    let came: (Data, URLResponse)?
    // A computer that only answers late keeps its names.
    do { came = try await session.data(for: asks) } catch URLError.timedOut { return } catch { came = nil }
    let names = came.flatMap { try? JSONDecoder().decode([String: [String]].self, from: $0.0)["services"] } ?? [], folder = root.appendingPathComponent("srv")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    // The names from here are empty files. A link there is one that the person made, and a program of the machine that listens there writes its file.
    let files = Set(names).subtracting(ours), all = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    for name in Set(all.filter { offers(folder.appendingPathComponent($0)) }).subtracting(files).subtracting(ours) { try? FileManager.default.removeItem(at: folder.appendingPathComponent(name)) }
    for name in files.subtracting(all) { FileManager.default.createFile(atPath: folder.appendingPathComponent(name).path, contents: nil) }
  }
  /// Returns whether `file` is a name that `look` put there.
  private func offers(_ file: URL) -> Bool {
    let its = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]); return its?.isRegularFile == true && its?.fileSize == 0
  }
  /// Connects a program to the service at `path`, such as `/srv/notes`. Returns a descriptor for the program, or a number of errno below 0. This waits for the connection.
  public func connect(_ path: String) -> Int32 {
    // A service of the machine itself is not one of the computer.
    let name = String(path.dropFirst(5)); if !path.hasPrefix("/srv/") || ours.contains(name) || !offers(root.appendingPathComponent(path)) { return -ENOENT }
    var ends: [Int32] = [0, 0]
    if socketpair(AF_UNIX, SOCK_STREAM, 0, &ends) != 0 { return -errno }
    let safe = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "", asks = request("/services/\(safe)", scheme: "ws", waits: 604800), task = session.webSocketTask(with: asks)
    // One message of the page can have the output of a program.
    task.maximumMessageSize = 1 << 27
    if Joint(task, ends[0]).start() { return ends[1] }
    // If the sign-in is not valid any more, the names go, and a program can see that.
    close(ends[0]); close(ends[1]); Task { await look() }; return -ECONNREFUSED
  }
}

/// One connection: carries the bytes between the program at the other end of the descriptor `file` and a WebSocket. An empty message ends the bytes of one direction.
private final class Joint: NSObject, URLSessionWebSocketDelegate, @unchecked Sendable {
  private let task: URLSessionWebSocketTask, file: Int32
  private let opened = DispatchSemaphore(value: 0), writing = DispatchQueue(label: "socket.write"), lock = NSLock()
  private var opens = false, over = false, parts = 2

  init(_ task: URLSessionWebSocketTask, _ file: Int32) { self.task = task; self.file = file }
  /// Opens the WebSocket, and returns whether that worked.
  func start() -> Bool {
    task.delegate = self; task.resume()
    guard opened.wait(timeout: .now() + 10) == .success, lock.withLock({ opens }) else { task.cancel(); return false }
    receive()
    let thread = Thread { [self] in sends(); left() }
    thread.name = "socket"; thread.stackSize = 1 << 19; thread.start(); return true
  }
  func urlSession(_: URLSession, webSocketTask _: URLSessionWebSocketTask, didOpenWithProtocol _: String?) { lock.withLock { opens = true }; opened.signal() }
  func urlSession(_: URLSession, task _: URLSessionTask, didCompleteWithError _: Error?) { opened.signal() }

  /// The descriptor closes when nobody uses it any more.
  private func left() { if lock.withLock({ parts -= 1; return parts == 0 }) { close(file) } }
  /// Ends both directions for the program. macOS does nothing for `SHUT_RDWR` if one of them has ended.
  private func end() { lock.withLock { over = true }; shutdown(file, SHUT_WR); shutdown(file, SHUT_RD) }
  private func send(_ bytes: Data) -> Bool {
    let done = DispatchSemaphore(value: 0)
    task.send(.data(bytes)) { [self] fault in if fault != nil { lock.withLock { opens = false } }; done.signal() }
    done.wait(); return lock.withLock { opens }
  }
  /// Sends what the program writes until it closes its end.
  private func sends() {
    var room = [UInt8](repeating: 0, count: 1 << 16), right = true
    while right {
      let got = read(file, &room, room.count)
      if got < 0, errno == EINTR { continue }
      if got <= 0 { break }
      right = send(Data(room[..<got]))
    }
    if right { right = send(Data()) }
    // A program that only ended its bytes still reads. One that closed its end has no peer any more, and what runs for it at the other end must end too.
    var name = sockaddr_un(), size = socklen_t(MemoryLayout<sockaddr_un>.size)
    while right, !lock.withLock({ over }), withUnsafeMutablePointer(to: &name, { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getpeername(file, $0, &size) } }) == 0 { usleep(100_000); size = socklen_t(MemoryLayout<sockaddr_un>.size) }
    task.cancel(with: .normalClosure, reason: nil)
  }
  private func receive() {
    task.receive { [self] came in writing.async { [self] in
      guard case .success(let message) = came else { end(); task.cancel(with: .normalClosure, reason: nil); return left() }
      if case .data(let bytes) = message { if bytes.isEmpty { shutdown(file, SHUT_WR) } else { write(bytes) } }
      receive()
    } }
  }
  /// Does nothing if the program is gone: `sends` sees that, after it has sent what the program wrote last.
  private func write(_ bytes: Data) {
    bytes.withUnsafeBytes { all in
      var at = 0
      while at < all.count {
        let done = Darwin.write(file, all.baseAddress! + at, all.count - at)
        if done < 0, errno != EINTR { return }
        at += max(done, 0)
      }
    }
  }
}
