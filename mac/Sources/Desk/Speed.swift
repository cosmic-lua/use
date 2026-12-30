import AppKit
import Host

/// Measures how fast the app answers the person, with the names of static/measure.js, so that `Measure` works alike in the page and here.
///
/// The main thread draws a picture just before it waits for the next event. So a picture takes the time from the end of one wait to the start of the next.
@MainActor final class Speed {
  /// A picture that takes this long, in ms, is recorded, and an answer to the person that takes `late`. They are the limits of the page.
  private static let slow = 50.0, late = 16.0

  let records: Measures
  private weak var page: Page?
  private let disk: () -> URL?
  /// The calls of the program that it has not done: what each one is, and when it began.
  private var sent: [Int: (name: String, at: TimeInterval)] = [:]
  /// The keys and presses since the last picture: when each one happened, and when the app got it.
  private var inputs: [(name: String, at: TimeInterval, heard: TimeInterval)] = []
  /// When the last wait ended, and what has taken time since then, in ms.
  private var woke: TimeInterval?, parts: [String: Double] = [:]
  /// How the machine and the page start: since when, for how long the person had to confirm that they are there, and whether the windows are not drawn yet.
  private var origin = Speed.born, name = "start", began = Date(), waited = 0.0, shows = false
  private var starts = 0, sizing: Timer?

  /// The clock of the events.
  static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

  init(_ page: Page, disk: @escaping () -> URL?, send: @escaping (String) -> Bool) {
    self.page = page; self.disk = disk; records = Measures(quiet: ["draw", "size"], send: send)
    let when: CFRunLoopActivity = [.afterWaiting, .beforeWaiting]
    // The last place is after the drawing.
    let observer = CFRunLoopObserverCreateWithHandler(nil, when.rawValue, true, CFIndex.max) { [weak self] _, what in
      MainActor.assumeIsolated { if what == .afterWaiting { self?.woke = Self.now } else { self?.drawn() } }
    }
    CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
  }

  // MARK: The start

  /// The page starts, also again in the same app.
  func starting() {
    starts += 1; sent = [:]; waited = 0; shows = false
    if starts > 1 { origin = Date(); name = "restart" }
  }
  /// The person took this time to confirm that they are there, in seconds.
  func confirmed(_ seconds: Double) { waited = seconds * 1000 }
  /// The machine starts now.
  func running() { began = Date() }
  /// The program of the windows has sent its first state.
  func ready(_ how: String) { records.add("machine", how, -began.timeIntervalSinceNow * 1000, at: began); shows = true }

  // MARK: The work

  /// Remembers a call, until the program has done it.
  func sends(_ n: Int, _ path: String, _ data: String) { sent[n] = (Measures.named(path, data), Self.now) }
  /// The program has done the call `n`, in `took` ms.
  func did(_ n: Int, _ took: Double) {
    guard let one = sent.removeValue(forKey: n) else { return }
    records.add("round", one.name, (Self.now - one.at) * 1000); records.add("act", one.name, took)
  }
  /// Shows a message of the program.
  func draws(_ kind: String, _ does: () -> Void) {
    let ms = timed(kind, does)
    // Most messages take less, and say nothing about speed.
    if ms >= 1 { records.add("draw", kind, ms) }
  }
  /// Does a part of the work for a picture, and returns its time in ms.
  @discardableResult func timed(_ part: String, _ does: () -> Void) -> Double {
    let start = Self.now; does(); let ms = (Self.now - start) * 1000
    parts[part, default: 0] += ms; return ms
  }
  /// The person pressed a key or a button, or let a button go. A loop that waits for the button itself calls this too.
  func hears(_ event: NSEvent) {
    guard let name = [NSEvent.EventType.keyDown: "keydown", .leftMouseDown: "pointerdown", .leftMouseUp: "pointerup"][event.type] else { return }
    inputs.append((name, event.timestamp, Self.now))
  }

  // MARK: The picture

  /// The app has drawn, and waits now.
  private func drawn() {
    let now = Self.now, ms = woke.map { (now - $0) * 1000 } ?? 0
    for one in inputs {
      let lag = (now - one.at) * 1000; if lag < Self.late { continue }
      records.add("input", one.name, lag, at: Date(timeIntervalSinceNow: one.at - now), lag < Self.slow ? [:] : ["waited": (one.heard - one.at) * 1000, "worked": (now - one.heard) * 1000])
    }
    if ms >= Self.slow {
      let first = parts.max { $0.value < $1.value }
      // Work that this class does not know belongs to the key or the press.
      let name = first.flatMap { $0.value * 2 >= ms ? $0.key : nil } ?? inputs.last?.name ?? first?.key ?? "other"
      records.add("frame", name, ms, at: Date(timeIntervalSinceNow: -ms / 1000), ["script": first?.value ?? 0, "layout": parts[Self.layout] ?? 0])
    }
    woke = nil; inputs = []; parts = [:]
    if shows { shows = false; shown() }
  }
  /// The part of the work that places the windows.
  static let layout = "place windows"

  /// Records the start, now that the windows are drawn, and the sizes then and every 5 minutes.
  private func shown() {
    guard let page else { return }
    let system = ProcessInfo.processInfo.operatingSystemVersion
    records.add("page", name, -origin.timeIntervalSinceNow * 1000 - waited, at: origin, ["app": began.timeIntervalSince(origin) * 1000 - waited, "passkey": waited, "system": "macOS \(system.majorVersion).\(system.minorVersion)",
      "cores": ProcessInfo.processInfo.activeProcessorCount, "width": Int(page.bounds.width), "height": Int(page.bounds.height)])
    sizes()
    if sizing == nil { sizing = .scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in MainActor.assumeIsolated { if self?.page?.window?.isVisible == true { self?.sizes() } } } }
  }
  private func sizes() {
    guard let disk = disk() else { return }
    // The disk can have many files, so this does not keep the person waiting.
    Task { @MainActor [weak self] in
      let stored = await Task.detached(priority: .utility) { Self.size(of: disk) }.value
      guard let self else { return }
      self.records.add("size", "page", nil, ["memory": Self.memory, "stored": stored, "windows": self.page?.windows.count ?? 0])
    }
  }
  /// The size of all files in a folder, in bytes.
  private nonisolated static func size(of folder: URL) -> Int {
    guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
    var all = 0
    while let file = files.nextObject() as? URL { all += (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0 }
    return all
  }
  /// The memory of the app, with the programs of its machine, in bytes, as Activity Monitor shows it.
  private static var memory: Int {
    var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let got = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
    return got == KERN_SUCCESS ? Int(info.phys_footprint) : 0
  }
  /// When the system started this app.
  private static let born: Date = {
    var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride, name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    guard sysctl(&name, 4, &info, &size, nil, 0) == 0 else { return Date() }
    let at = info.kp_proc.p_un.__p_starttime
    return Date(timeIntervalSince1970: Double(at.tv_sec) + Double(at.tv_usec) / 1_000_000)
  }()
}

public extension Page {
  /// For the tests: a key that the person pressed `seconds` ago, whose work takes as long again. Then sends all records.
  func lags(_ seconds: Double) {
    let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime - seconds, windowNumber: window!.windowNumber, context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)!
    speed.hears(event); Thread.sleep(forTimeInterval: seconds)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)); speed.records.flush()
  }
}
