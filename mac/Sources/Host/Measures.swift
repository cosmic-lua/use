import Foundation

/// Collects records of how long things take in an app, as static/measure.js does in the page. The program of the windows stores them (`page/measure` in
/// static/home/lib/host.tl), and the app Measure shows them. All functions run on the main thread.
public final class Measures {
  /// The records are sent at most this often, in seconds. While nothing happens, there is nothing to send.
  private static let every = 5.0
  /// The maximum number of records that wait. More of them are only counted.
  private static let most = 1000

  private let quiet: Set<String>, send: (String) -> Bool
  private var waiting: [[String: Any]] = [], lost = 0, timer: Timer?

  /// `send` takes the records as JSON, and returns false if nothing can take them now. They then wait. Records of the kinds `quiet` wait for others,
  /// because an app that does nothing makes some of them.
  public init(quiet: Set<String>, send: @escaping (String) -> Bool) { self.quiet = quiet; self.send = send }

  /// Records that `name` took `ms`, or that it happened if `ms` is nil. `more` has numbers and words to keep with it.
  public func add(_ kind: String, _ name: String, _ ms: Double? = nil, at: Date = Date(), _ more: [String: Any] = [:]) {
    // Quiet records leave room for the others.
    if waiting.count >= Self.most && quiet.contains(kind) { flush() }
    guard waiting.count < Self.most else { lost += 1; return }
    var one: [String: Any] = ["kind": kind, "name": name, "at": Int(at.timeIntervalSince1970 * 1000)]
    one["ms"] = ms.map(Self.short)
    if !more.isEmpty { one["more"] = more.mapValues { ($0 as? Double).map(Self.short) ?? $0 } }
    waiting.append(one)
    guard timer == nil, !quiet.contains(kind) else { return }
    let timer = Timer(timeInterval: Self.every, repeats: false) { [weak self] _ in self?.flush() }
    // Also while the person holds the button of the mouse.
    RunLoop.main.add(timer, forMode: .common); self.timer = timer
  }
  /// Sends what waits.
  public func flush() {
    timer?.invalidate(); timer = nil
    if waiting.isEmpty { return }
    let missed: [[String: Any]] = lost == 0 ? [] : [["kind": "lost", "name": "records", "at": Int(Date().timeIntervalSince1970 * 1000), "more": ["count": lost]]]
    if send(json(waiting + missed)) { waiting = []; lost = 0 }
  }
  /// JSON has no infinity.
  private static func short(_ value: Double) -> Double { value.isFinite ? (value * 100).rounded() / 100 : 0 }

  /// Returns the name of a write to `path`: the file of the window, or for `ctl` the command, such as `press Get`.
  public static func named(_ path: String, _ data: String) -> String {
    let parts = path.split(separator: "/"), file = parts.count > 1 ? String(parts[1]) : path
    if file != "ctl" { return file }
    let words = data[(data.lastIndex(of: "\n").map(data.index(after:)) ?? data.startIndex)...].split(separator: " ", maxSplits: 2, omittingEmptySubsequences: false)
    guard let how = words.first else { return file }
    return how == "press" || how == "key" ? "\(how) \(words.count > 1 ? words[1] : "")" : String(how)
  }
}
