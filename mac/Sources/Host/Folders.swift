import Foundation

/// The folders of the environments (message `switch` in static/home/lib/host.tl). Each one has a folder of its own, with its disk. That of the environment `work`
/// has the name of the first one and `~work`, as the stores of the page do (static/lock.js). The first one has the name "".
public struct Folders: Sendable {
  private static let saved = "environment"
  private let first: URL
  public init(first: URL) { self.first = first }
  /// Returns the folder of the environment `name`.
  public func folder(_ name: String) -> URL { name.isEmpty ? first : first.deletingLastPathComponent().appendingPathComponent(Self.before(first) + name) }
  private static func before(_ first: URL) -> String { first.lastPathComponent + "~" }
  /// The names of all environments that exist, without the first one, in order.
  public var names: [String] {
    let before = Self.before(first)
    return ((try? FileManager.default.contentsOfDirectory(atPath: first.deletingLastPathComponent().path)) ?? []).filter { $0.hasPrefix(before) }.map { String($0.dropFirst(before.count)) }.sorted()
  }
  /// The environment that ran last, with which the next start of the app begins.
  public var last: String { let name = UserDefaults.standard.string(forKey: Self.saved) ?? ""; return names.contains(name) ? name : "" }
  /// Remembers the environment `name`, once it runs. So one that does not start does not keep the person from the others.
  public func ran(_ name: String) { UserDefaults.standard.set(name, forKey: Self.saved) }
  /// Returns a link to each environment but `now`, for a page without a machine.
  public func others(than now: String) -> [Piece] {
    ([""] + names).filter { $0 != now }.flatMap { [Piece(text: " "), Piece(text: "Open \($0.isEmpty ? "/" : $0)", link: Self.link + $0)] }
  }
  private static let link = "!switch "
  /// Returns the name of the environment to which such a link leads.
  public static func name(in link: String?) -> String? { link.flatMap { $0.hasPrefix(Self.link) ? String($0.dropFirst(Self.link.count)) : nil } }
}
