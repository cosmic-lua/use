import CryptoKit
import Foundation

/// Keeps one key outside of the machine and its files, for the time while the app is closed.
public protocol Safe: AnyObject {
  func put(_ key: Data) throws
  /// Returns the key and deletes it.
  func take() -> Data?
}

/// The machine with its programs in a file, while the app is closed. `saved.machine` has the memory of the programs, so it is encrypted. `saved.json` makes it
/// valid. Each file is used once. For a locked disk the key comes from the key of the disk, so the person confirms once for both. Else it is a new one in `safe`.
public struct Nap {
  /// What the machine and the app had sent to each other in part, and the variables of the bridge, which the programs keep.
  public struct Rest: Codable { public var events = Data(), lines = Data(), input = Data(), bridge: [String: String] = [:] }
  private struct Note: Codable { var build: String, rest: Data }
  private let safe: Safe, build: String, file: URL, note: URL

  /// `build` names this version of the app. Another version does not go on with the programs of this one.
  public init(_ places: Places, build: String, safe: Safe) {
    self.build = build; self.safe = safe; file = places.disk.appendingPathComponent("saved.machine"); note = places.disk.appendingPathComponent("saved.json")
  }
  private static func key(from disk: Data) -> Data {
    HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: disk), info: Data("as.cosmic.use saved machine".utf8), outputByteCount: 32).withUnsafeBytes { Data($0) }
  }
  /// Deletes a saved machine.
  public func forget() { for one in [note, file] { try? FileManager.default.removeItem(at: one) } }

  /// Saves `machine` and ends it. `disk` is the key of a locked disk. Returns whether the next start can go on with it.
  @discardableResult public func save(_ machine: Machine, disk: Data?, bridge: [String: String]) -> Bool {
    forget()
    do {
      let key = disk.map(Self.key) ?? SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
      if disk == nil { try safe.put(key) }
      guard var rest = machine.save(to: file, key: key) else { forget(); return false }
      rest.bridge = bridge
      let sealed = try ChaChaPoly.seal(JSONEncoder().encode(rest), using: SymmetricKey(data: key)).combined
      try JSONEncoder().encode(Note(build: build, rest: sealed)).write(to: note, options: .atomic); return true
    } catch { NSLog("the machine was not saved: %@", error.localizedDescription); machine.stop(); forget(); return false }
  }
  /// Returns what `Machine.start` needs to go on with a saved machine, if there is one of this version. It works once.
  public func take(disk: Data?) -> (file: URL, key: Data, rest: Rest)? {
    let its = (try? Data(contentsOf: note)).flatMap { try? JSONDecoder().decode(Note.self, from: $0) }
    try? FileManager.default.removeItem(at: note)
    // The keychain would ask the person about a key that another version of the app has stored.
    guard let its, its.build == build, let key = disk.map(Self.key) ?? safe.take(), let box = try? ChaChaPoly.SealedBox(combined: its.rest),
      let text = try? ChaChaPoly.open(box, using: SymmetricKey(data: key)), let rest = try? JSONDecoder().decode(Rest.self, from: text) else { forget(); return nil }
    return (file, key, rest)
  }
}
