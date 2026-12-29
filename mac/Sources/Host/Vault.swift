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
  /// How the name of a copy begins that is not finished.
  private static let copy = "locking-"
  private func file(_ name: String) -> URL { places.disk.appendingPathComponent(name) }
  /// The record of the key, if the disk is locked.
  public var record: Data? { get throws { FileManager.default.fileExists(atPath: file("locked.json").path) ? try Data(contentsOf: file("locked.json")) : nil } }
  /// Deletes copies that are not finished, and the open disk after a locked one has replaced it. If that was interrupted, the next start repeats it.
  public func clean() throws {
    for name in (try? FileManager.default.contentsOfDirectory(atPath: places.disk.path)) ?? [] where name.hasPrefix(Self.copy) { try FileManager.default.removeItem(at: file(name)) }
    if try record == nil { return }
    for name in ["machine.db", "machine.db-wal", "machine.db-shm", "machine.db-journal"] where FileManager.default.fileExists(atPath: file(name).path) { try FileManager.default.removeItem(at: file(name)) }
  }
#if os(macOS)
  /// Copies the open disk to a locked one (mac/lock.tl), and compares both. The machine must have ended. If this fails, the open disk is as it was.
  public func lock(key: Data, record: Data) throws {
    let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/sh"); process.arguments = ["-c", "exec \"$0\" \"$@\"", places.cosmic.path, places.lock.path, places.disk.path, Self.copy + UUID().uuidString]
    process.environment = places.environment; (process.standardInput, process.standardOutput, process.standardError) = (input, output, errors)
    try process.run()
    try input.fileHandleForWriting.write(contentsOf: key)
    // The program says that the copy is ready. If this app ends before, its record does not come, and the copy is not used.
    if !output.fileHandleForReading.availableData.isEmpty { try input.fileHandleForWriting.write(contentsOf: record) }
    try input.fileHandleForWriting.close()
    let why = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self); process.waitUntilExit()
    if process.terminationStatus != 0 { throw Fault(why.trimmingCharacters(in: .whitespacesAndNewlines)) }
    try clean()
  }
#endif
}

/// A failure, in words.
public struct Fault: LocalizedError {
  let words: String
  public init(_ words: String) { self.words = words }
  public var errorDescription: String? { words }
}
