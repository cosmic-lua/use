import CosmicHost
import Foundation
import Host

/// Where the connections of a machine's programs lead, if the host does not make them itself.
private final class Ways {
  private let computer: Computer?, tailnet: Tailnet
  init(computer: Computer?, tailnet: Tailnet) { self.computer = computer; self.tailnet = tailnet }
  func connect(_ url: String, any: Bool) -> Int32 {
    let to = tailnet.connect(url, any: any)
    return to == -ENOENT && url.hasPrefix("unix:") ? computer?.connect(String(url.dropFirst(5))) ?? to : to
  }
}

/// A program of cosmic in this process, by the native host of cosmic (core/native/host.h there). Its programs see only the folders that are given here.
public final class Inside: Carrier {
  private let host: OpaquePointer, input: Pipe, output: Pipe, errors: Pipe
  private let lock = NSLock()
  private var ended = false, saves = false
  /// What the program had not read of its input when it was saved.
  private var left = Data()
  private let over = DispatchSemaphore(value: 0)
  /// What the host asks for the connections of the programs, as long as it is there.
  private let ways: Ways?

  /// Returns what runs the programs of an app at `places`. `parts` is the folder that `cmd/mac/main.tl` or `cmd/ios/main.tl` lays out, with cosmic itself, the first
  /// program, the node of a tailnet and the files of /use. The programs reach the services of `computer`.
  public static func carry(_ places: Places, parts: URL, computer: Computer? = nil) -> Carry {
    Carry(machine: { first, plain, locked, more, tailnet in
      // A program sends the name of a token, and the machine puts the token in its place.
      let services = try JSONDecoder().decode([Service].self, from: Data(contentsOf: parts.appendingPathComponent("home/services.json")))
      let more = more.merging(services.map { ($0.variable, "key:\($0.host)") }) { $1 }
      // A name of a socket is an empty file, as in `Computer`. What is there already stays: a program can have made a link there.
      for path in Tailnet.files.keys {
        let file = places.root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true); try? Data().write(to: file, options: .withoutOverwriting)
      }
      return try Inside(["machine", "--screen", "--keys", "/disk/keys.db"] + (locked ? ["--encrypted", "/disk/locked.db"] : ["/disk/machine.db"]) + first, at: places, parts: parts,
        variables: ["PWD=/", "DISK=/disk"] + (plain ? ["PLAIN=1"] : []) + more.map { "\($0)=\($1)" }, more: [("/use", parts.appendingPathComponent("home"))], ways: Ways(computer: computer, tailnet: tailnet))
    }, keys: {
      try Inside(["machine", "--encrypted", "--keys", "/disk/keys.db"], at: places, parts: parts, variables: ["PWD=/disk"], more: [])
    }, node: {
      // The programs of the machine can write to its folders, and the node holds private keys. So it has a folder of its own.
      let own = FileManager.default.temporaryDirectory.appendingPathComponent("tailnet")
      return try Inside(["/node/tailnet.tl", "computer"], at: Places(disk: own.appendingPathComponent("disk"), root: own), parts: parts, variables: ["PWD=/"], more: [("/node", parts.appendingPathComponent("node"))])
    }, lock: { try lock(places, parts: parts, copy: $0) })
  }
  /// A line of services.json: a service that a person can sign in to, whose token programs send by its name.
  private struct Service: Decodable { let host: String, variable: String }
  /// Prepares the program that locks the disk (static/lock.tl). `copy` is the name of the copy that it makes.
  public static func lock(_ places: Places, parts: URL, copy: String) throws -> Inside {
    try Inside(["lock.tl", "/disk/machine.db", "/disk/\(copy)", "/disk"], at: places, parts: parts, variables: ["PWD=/lock"], more: [("/lock", parts.appendingPathComponent("lock"))])
  }
  private init(_ words: [String], at its: Places, parts: URL, variables more: [String], more mounts: [(String, URL)], ways: Ways? = nil) throws {
    // Each program takes about ten descriptors, and an app gets 256.
    var files = rlimit(); getrlimit(RLIMIT_NOFILE, &files)
    if files.rlim_cur < 8192 { files.rlim_cur = min(8192, files.rlim_max); setrlimit(RLIMIT_NOFILE, &files) }
    for name in ["disk", "tmp"] { try FileManager.default.createDirectory(at: its.root.appendingPathComponent(name), withIntermediateDirectories: true) }
    let words = ["cosmic", "--database", "/bin/cosmic"] + words, variables = ["PATH=/bin", "TMPDIR=/tmp", "TZ=\(TimeZone.current.identifier)", "COSMIC_COMPILED=/boot/compiled"] + more
    // The folder `boot` has the first program, and all programs of a start compiled (site/builds.tl).
    let places = [("/", its.root), ("/disk", its.disk), ("/boot", parts.appendingPathComponent("boot")), ("/bin/cosmic", parts.appendingPathComponent("cosmic.db"))] + mounts
    // The host copies all of these.
    var held: [UnsafeMutablePointer<CChar>] = []; defer { held.forEach { free($0) } }
    func text(_ one: String) -> UnsafePointer<CChar>? { let copy = strdup(one)!; held.append(copy); return UnsafePointer(copy) }
    let args = words.map(text) + [nil], env = variables.map(text) + [nil], mounts = places.map { cosmic_host_mount(at: text($0.0), real: text($0.1.path)) }
    var why: UnsafePointer<CChar>?; let input = Pipe(), output = Pipe(), errors = Pipe()
    let made = args.withUnsafeBufferPointer { args in env.withUnsafeBufferPointer { env in mounts.withUnsafeBufferPointer { mounts in
      var options = cosmic_host_options(); options.args = args.baseAddress; options.env = env.baseAddress
      options.streams = (input.fileHandleForReading.fileDescriptor, output.fileHandleForWriting.fileDescriptor, errors.fileHandleForWriting.fileDescriptor)
      options.mounts = mounts.baseAddress; options.mount_count = mounts.count
      if let ways {
        options.data = Unmanaged.passUnretained(ways).toOpaque()
        options.open_url = { data, url, held, named in Unmanaged<Ways>.fromOpaque(data!).takeUnretainedValue().connect(String(cString: url!), any: held && !named) }
      }
      return cosmic_host_new(&options, &why)
    } } }
    guard let made else { throw Fault(why.map { String(cString: $0) } ?? "the host did not start") }
    (host, self.input, self.output, self.errors, self.ways) = (made, input, output, errors, ways)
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
  public func connect(_ port: Int) -> Int32 { cosmic_host_connect(host, Int32(port)) }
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
