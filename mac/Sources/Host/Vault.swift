import Foundation

/// Makes and opens the key of a locked disk, which the app stores nowhere.
public protocol Seal: AnyObject {
  /// Makes a key, and a record with which `open` gets the key again. The record is not secret. The person has to confirm, so that a record that does not work is
  /// found before anything depends on it.
  func make() async throws -> (key: Data, record: Data)
  /// Asks the person, and returns the key for a record.
  func open(_ record: Data) async throws -> Data
}

/// The lock of the disk. An open disk is in `machine.db`, and a locked one in `locked.db`, which is encrypted. `locked.json` has the record of its key, and makes it
/// valid. This is the native form of static/lock.js.
public struct Vault {
  let places: Places
  public init(_ places: Places) { self.places = places }
  private func file(_ name: String) -> URL { places.disk.appendingPathComponent(name) }
  /// The record of the key, if the disk is locked.
  public var record: Data? { try? Data(contentsOf: file("locked.json")) }
  /// Deletes the open disk after a locked one has replaced it. If that was interrupted, the next start repeats it.
  public func clean() throws {
    if record == nil { return }
    for name in ["machine.db", "machine.db-wal", "machine.db-shm", "machine.db-journal"] where FileManager.default.fileExists(atPath: file(name).path) { try FileManager.default.removeItem(at: file(name)) }
  }
  /// Copies the open disk to a locked one (mac/lock.tl), and compares both. The machine must have ended. If this fails, the open disk is as it was.
  public func lock(key: Data, record: Data) throws {
    let process = Process(), input = Pipe(), errors = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/sh"); process.arguments = ["-c", "exec \"$0\" \"$@\"", places.cosmic.path, places.lock.path, places.disk.path]
    process.environment = places.environment; (process.standardInput, process.standardError) = (input, errors)
    try process.run()
    try input.fileHandleForWriting.write(contentsOf: key + record); try input.fileHandleForWriting.close()
    let why = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self); process.waitUntilExit()
    if process.terminationStatus != 0 { throw Fault(why.trimmingCharacters(in: .whitespacesAndNewlines)) }
    try clean()
  }
}

/// A failure, in words.
public struct Fault: LocalizedError {
  let words: String
  public init(_ words: String) { self.words = words }
  public var errorDescription: String? { words }
}
