import CryptoKit
import Foundation

/// Keeps one key outside of the machine and its files, for as long as its environment is there.
public protocol Secret: AnyObject {
  /// Returns the key, or nil if there is none yet.
  func get() throws -> Data?
  func put(_ key: Data) throws
}

/// The person's keys and sign-ins of an environment, in `keys.db` beside the disk of its machine. The file is always encrypted, because programs can read it, and
/// its key is in `secret`. The programs of the machine have the service of these keys at /mnt/factotum, which never gives a key back. What only the person may
/// do goes through a program of its own beside the machine (`cosmic docs cosmic.factotum.page`).
public struct Factotum {
  let places: Places, secret: Secret, carry: Carry
  public init(_ places: Places, secret: Secret, carry: Carry) { self.places = places; self.secret = secret; self.carry = carry }

  /// Returns the key of the file, and makes one if there is none.
  public func key() throws -> Data {
    if let key = try secret.get() { return key }
    // No key opens a file that is there already, such as on a new device.
    for name in ["keys.db", "keys.db-wal", "keys.db-shm", "keys.db-journal"] {
      let file = places.disk.appendingPathComponent(name)
      if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }
    let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    try secret.put(key); return key
  }
  /// Keeps `key` for `host`. There must be none for it yet.
  public func add(_ key: String, for host: String) throws { _ = try ask(["add": ["host": host, "key": key]]) }
  /// Deletes the key or the sign-in for `host`.
  public func delete(_ host: String) throws { _ = try ask(["delete": host]) }

  /// Has the program do `what`, and returns its answer. This waits for that.
  func ask(_ what: [String: Any]) throws -> [String: Any] {
    let program = try carry.keys(), key = try key(), end = DispatchSemaphore(value: 0), one = NSLock()
    var lines = Lines(), answer: [String: Any]?, errors = Data()
    try program.start(output: { bytes in
      for line in lines.take(bytes) {
        guard let its = try? JSONSerialization.jsonObject(with: line) as? [String: Any], its["id"] as? String == "1" else { continue }
        one.withLock { answer = its }; program.close()
      }
    }, errors: { more in one.withLock { errors += more } }, ended: { _ in end.signal() })
    program.write(key + Data((json(what.merging(["id": "1"]) { $1 }) + "\n").utf8)); end.wait()
    return try one.withLock {
      guard let answer else { throw Fault(String(decoding: errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) }
      if let error = answer["error"] as? String { throw Fault(error) }
      return answer
    }
  }
}
