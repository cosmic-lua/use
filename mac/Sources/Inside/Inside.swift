import CosmicHost
import Foundation
import Host

/// A program of cosmic in this process, by the native host of cosmic (core/native/host.h there). Its programs see only the folders that are given here.
public final class Inside: Carrier {
  public let services: [Service]
  private let host: OpaquePointer, input: Pipe, output: Pipe, errors: Pipe
  private let lock = NSLock()
  private var ended = false, saves = false
  /// What the program had not read of its input when it was saved.
  private var left = Data()
  private let over = DispatchSemaphore(value: 0)
  /// What gives the programs the Unix sockets of this computer. The host calls it as long as it is there.
  private let computer: Computer?

  /// Prepares a machine with its files in the folder `root`. `parts` is the folder that `cmd/mac/main.tl` lays out, with cosmic itself, the first program and the
  /// files that a person finds in their home folder at first. With `disk`, the disk of the machine is in that folder, and each start copies the files to it.
  public convenience init(root: URL, parts: URL, disk: URL? = nil, plain: Bool = false, locked: Bool = false, computer: Computer? = nil, variables more: [String: String] = [:]) throws {
    let services = try Service.all(in: parts.appendingPathComponent("home"))
    // A program sends the name of a token, and the machine puts the token in its place.
    let more = more.merging(services.map { ($0.variable, "key:\($0.host)") }) { $1 }
    // The disks of the machine at `/n/NAME`: those that a program of this computer offers (in `/srv`), and the volumes `n/NAME.db` of the environment.
    if let disk { try FileManager.default.createDirectory(at: disk.appendingPathComponent("n"), withIntermediateDirectories: true) }
    let disks = (computer == nil ? [] : ["--disk", "/srv"]) + (disk == nil ? [] : ["--disk", "/disk/n"])
    try self.init(["machine"] + (locked ? ["--encrypted", "/disk/locked.db"] : ["/disk/machine.db"]) + (computer == nil ? [] : ["--socket", "/run"]) + disks, root: root, parts: parts,
      variables: ["PWD=/"] + (plain ? ["PLAIN=1"] : []) + (disk == nil ? [] : ["DISK=/disk", "USE_FILES=/came"]) + more.map { "\($0)=\($1)" },
      places: [(disk == nil ? "/use" : "/came", parts.appendingPathComponent("home"))] + (disk.map { [("/disk", $0)] } ?? []), services: services, computer: computer)
  }
  /// Prepares the program that locks the disk in the folder `disk` (mac/lock.tl). `copy` is the name of the copy that it makes.
  public convenience init(locking disk: URL, copy: String, root: URL, parts: URL) throws {
    try self.init(["lock.tl", "/disk", copy], root: root, parts: parts, variables: ["PWD=/lock"], places: [("/lock", parts.appendingPathComponent("lock")), ("/disk", disk)])
  }
  /// Returns what runs the programs of an app with its disk in the folder `disk`. They reach the Unix sockets of `computer`.
  public static func carry(disk: URL, parts: URL, computer: Computer) -> Carry {
    let root = disk.appendingPathComponent("root")
    return Carry(machine: { try Inside(root: root, parts: parts, disk: disk, plain: $0, locked: $1, computer: computer, variables: $2) }, lock: { try Inside(locking: disk, copy: $0, root: root, parts: parts) })
  }
  private init(_ words: [String], root: URL, parts: URL, variables more: [String], places: [(String, URL)], services: [Service] = [], computer: Computer? = nil) throws {
    // Each program takes about ten descriptors, and an app gets 256.
    var files = rlimit(); getrlimit(RLIMIT_NOFILE, &files)
    if files.rlim_cur < 8192 { files.rlim_cur = min(8192, files.rlim_max); setrlimit(RLIMIT_NOFILE, &files) }
    for name in ["disk", "tmp", "run", "srv"] { try FileManager.default.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true) }
    let words = ["cosmic", "--database", "/bin/cosmic"] + words, variables = ["PATH=/bin", "TMPDIR=/tmp", "TZ=\(TimeZone.current.identifier)", "XDG_CACHE_HOME=/disk/cache", "COSMIC_COMPILED=/boot/compiled"] + more
    // The folder `boot` has the first program, and all programs of a start compiled (site/builds.tl).
    let places = [("/", root), ("/boot", parts.appendingPathComponent("boot")), ("/bin/cosmic", parts.appendingPathComponent("cosmic.db"))] + places
    // The host copies all of these.
    var held: [UnsafeMutablePointer<CChar>] = []; defer { held.forEach { free($0) } }
    func text(_ one: String) -> UnsafePointer<CChar>? { let copy = strdup(one)!; held.append(copy); return UnsafePointer(copy) }
    let args = words.map(text) + [nil], env = variables.map(text) + [nil], mounts = places.map { cosmic_host_mount(at: text($0.0), real: text($0.1.path)) }
    var why: UnsafePointer<CChar>?; let input = Pipe(), output = Pipe(), errors = Pipe()
    let made = args.withUnsafeBufferPointer { args in env.withUnsafeBufferPointer { env in mounts.withUnsafeBufferPointer { mounts in
      var options = cosmic_host_options(); options.args = args.baseAddress; options.env = env.baseAddress
      options.streams = (input.fileHandleForReading.fileDescriptor, output.fileHandleForWriting.fileDescriptor, errors.fileHandleForWriting.fileDescriptor)
      options.mounts = mounts.baseAddress; options.mount_count = mounts.count
      if let computer {
        options.data = Unmanaged.passUnretained(computer).toOpaque()
        options.open_url = { data, url, _, _ in
          let url = String(cString: url!)
          return url.hasPrefix("unix:") ? Unmanaged<Computer>.fromOpaque(data!).takeUnretainedValue().connect(String(url.dropFirst(5))) : -ENOENT
        }
      }
      return cosmic_host_new(&options, &why)
    } } }
    guard let made else { throw Fault(why.map { String(cString: $0) } ?? "the host did not start") }
    (host, self.input, self.output, self.errors, self.services, self.computer) = (made, input, output, errors, services, computer)
  }
  // The thread of the program holds this object, so the program has ended.
  deinit { cosmic_host_free(host) }

  public func start(output took: @escaping (Data) -> Void, errors failed: @escaping (Data) -> Void, ended gone: @escaping (Int) -> Void) throws {
    let rest = DispatchGroup()
    for (pipe, took) in [(output, took), (errors, failed)] { rest.enter(); read(pipe, took, ended: rest.leave) }
    let thread = Thread { [self] in
      let end = cosmic_host_run(host)
      let saves = lock.withLock { ended = true; return self.saves }
      if saves { drain() }
      over.signal()
      // The readers above see the end only when nobody can write any more.
      try? output.fileHandleForWriting.close(); try? errors.fileHandleForWriting.close(); try? input.fileHandleForReading.close()
      rest.wait(); gone(end.signal >= 0 ? 128 + Int(end.signal) : Int(end.code))
    }
    thread.name = "machine"; thread.stackSize = 1 << 20; thread.start()
  }
  public func write(_ bytes: Data) { try? input.fileHandleForWriting.write(contentsOf: bytes) }
  public func close() { try? input.fileHandleForWriting.close() }
  /// Reads the input that the program left, until nothing more comes.
  private func drain() {
    let file = input.fileHandleForReading; var one = pollfd(fd: file.fileDescriptor, events: Int16(POLLIN), revents: 0)
    while poll(&one, 1, 20) > 0 { let more = file.availableData; if more.isEmpty { return }; lock.withLock { left += more } }
  }
  public func save(to file: URL, key: Data) -> Data? {
    lock.withLock { saves = true }
    let done = key.withUnsafeBytes { cosmic_host_save(host, file.path, $0.bindMemory(to: UInt8.self).baseAddress) }
    if !done { return nil }
    over.wait(); return lock.withLock { left }
  }
  public func resume(from file: URL, key: Data) -> Bool {
    var why: UnsafePointer<CChar>?
    let goes_on = key.withUnsafeBytes { cosmic_host_resume(host, file.path, $0.bindMemory(to: UInt8.self).baseAddress, &why) }
    if !goes_on { NSLog("the saved machine cannot go on: %{public}@", why.map { String(cString: $0) } ?? "no reason") }
    return goes_on
  }
  public func end() { lock.withLock { if !ended { cosmic_host_signal(host, 9) } } }
}
