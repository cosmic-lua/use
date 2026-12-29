#if os(macOS)
import Foundation

/// The bridge (cmd/bridge), a child process beside the machine. It runs the Claude Code and the Antigravity of this computer as the agents of windows. It listens
/// at a free port of this computer, and answers only who has the secret, which the programs of the machine get in their variables.
public final class Bridge {
  private var port: Int, secret: String
  private let process = Process(), input = Pipe(), asks: Bool, places: Places
  /// The variables that tell the machine about this bridge.
  public var environment: [String: String] { ["BRIDGE": "http://localhost:\(port)", "BRIDGE_SESSION": secret] }

  /// The address of the bridge that a person starts in a terminal.
  public static let person = "http://localhost:8100"

  /// Returns nil if the app has no bridge in it, as the one from TestFlight: it must not start Claude Code. `variables` are for the agents, in place of the
  /// question to the shell where their programs are.
  public init?(_ places: Places, variables: [String: String]? = nil) {
    guard FileManager.default.fileExists(atPath: places.bridge.path), let port = Self.free() else { return nil }
    asks = variables == nil; self.port = port; self.places = places; secret = (0..<32).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    var its = ProcessInfo.processInfo.environment.merging(variables ?? [:]) { $1 }; its["COSMIC_BUILD_HOME"] = "\(places.disk.path)/builds"
    // The bridge and its agents end when this input ends, so also when the app ends without a word.
    (process.environment, process.currentDirectoryURL, process.standardInput, process.standardOutput) = (its, places.disk, input, FileHandle.nullDevice)
  }

  /// Takes the port and the secret that `environment` gave to the programs of a saved machine. Returns whether it has them. It cannot take them once it runs, or
  /// while another program uses the port.
  public func takes(_ environment: [String: String]) -> Bool {
    if environment == self.environment { return true }
    guard !started, let secret = environment["BRIDGE_SESSION"], let port = environment["BRIDGE"].flatMap({ URL(string: $0)?.port }) else { return false }
    // The last bridge ends about a second after its app.
    let end = Date(timeIntervalSinceNow: 3)
    while Self.free(port) == nil { if end.timeIntervalSinceNow < 0 { return false }; usleep(50_000) }
    (self.port, self.secret) = (port, secret); return true
  }
  private var started = false

  /// Starts the bridge. The shell of the person says where their programs are, because an app that Finder starts does not know it. That can take a second, so
  /// it happens on another thread. Until then a program of the machine tries again.
  public func start() {
    started = true; process.environment!["BRIDGE_SESSION"] = secret
    process.arguments = ["-c", "exec \"$0\" \"$@\"", places.cosmic.path, places.bridge.path, String(port)]
    DispatchQueue.global().async { [self] in
      if asks, let path = Self.path() { process.environment!["PATH"] = path }
      do { try process.run() } catch { NSLog("the bridge did not start: %@", error.localizedDescription) }
    }
  }

  /// Returns `port` if nothing uses it, or with 0 a port that nothing uses.
  private static func free(_ port: Int = 0) -> Int? {
    let one = socket(AF_INET, SOCK_STREAM, 0); if one < 0 { return nil }
    defer { close(one) }
    // Connections of the last bridge that have ended do not count.
    var on: Int32 = 1; setsockopt(one, SOL_SOCKET, SO_REUSEADDR, &on, socklen_t(MemoryLayout<Int32>.size))
    var at = sockaddr_in(), size = socklen_t(MemoryLayout<sockaddr_in>.size)
    at.sin_len = UInt8(size); at.sin_family = sa_family_t(AF_INET); at.sin_port = in_port_t(port).bigEndian; at.sin_addr.s_addr = inet_addr("127.0.0.1")
    return withUnsafeMutablePointer(to: &at) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(one, $0, size) == 0 && getsockname(one, $0, &size) == 0 } } ? Int(UInt16(bigEndian: at.sin_port)) : nil
  }
  /// Returns the PATH that the person has in a terminal with `shell`, or nil if the shell does not say it in `seconds`.
  public static func path(_ shell: String = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh", within seconds: Double = 10) -> String? {
    // The files of the shell can print something before and after.
    let program = shell, shell = Process(), output = Pipe(), mark = "@path-of-this-person@"
    shell.executableURL = URL(fileURLWithPath: program); shell.arguments = ["-ilc", "printf '%s%s%s' \(mark) \"$PATH\" \(mark)"]
    (shell.standardInput, shell.standardOutput, shell.standardError) = (FileHandle.nullDevice, output, FileHandle.nullDevice)
    guard (try? shell.run()) != nil else { return nil }
    // A file of the person's shell can wait for something that never comes, or start a program that holds the other end of `output`. So this reads up to
    // the second mark, for some seconds at most. A shell for a person ignores SIGTERM.
    defer { if shell.isRunning { kill(shell.processIdentifier, SIGKILL) } }
    let file = output.fileHandleForReading, end = Date(timeIntervalSinceNow: seconds)
    var all = Data()
    while end.timeIntervalSinceNow > 0 {
      var one = pollfd(fd: file.fileDescriptor, events: Int16(POLLIN), revents: 0)
      if poll(&one, 1, Int32(end.timeIntervalSinceNow * 1000)) <= 0 { return nil }
      let more = file.availableData; if more.isEmpty { return nil }
      all += more
      let parts = String(decoding: all, as: UTF8.self).components(separatedBy: mark)
      if parts.count > 2 { return parts[1].contains("/") ? parts[1] : nil }
    }
    return nil
  }
}
#endif
