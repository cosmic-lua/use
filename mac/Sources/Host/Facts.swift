import Foundation

/// What the app tells about itself and the system, for the program `Info` (`Host.Facts` in static/home/lib/host.tl).
public enum Facts {
  /// Returns the facts in JSON. `size` is that of the page in points, `disk` the folder with the disk of the machine, `tailnet` whether it is on one, and `name` the
  /// environment among those of `folders`.
  public static func text(_ app: String, size: CGSize, scale: Double?, disk: URL, locked: Bool, tailnet: Bool?, name: String, folders: Folders) -> String {
    let info = Bundle.main.infoDictionary ?? [:], process = ProcessInfo.processInfo
    var its: [String: Any] = ["app": app, "locked": locked, "name": name, "names": folders.names, "cores": process.activeProcessorCount, "memory": Double(process.physicalMemory), "width": Double(size.width), "height": Double(size.height)]
    its["scale"] = scale
    its["tailnet"] = tailnet
    its["commit"] = info["Commit"] as? String
    if let version = info["CFBundleShortVersionString"] as? String { its["version"] = "\(version) (\(info["CFBundleVersion"] as? String ?? "?"))" }
    let files = (try? FileManager.default.contentsOfDirectory(at: disk, includingPropertiesForKeys: [.fileSizeKey])) ?? []
    // An SQLite database has more files while it is open.
    its["used"] = Double(files.filter { $0.lastPathComponent.contains(".db") }.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) })
    #if os(macOS)
    its["system"] = "macOS \(process.operatingSystemVersionString)"; its["device"] = Self.name("hw.model")
    // An app for the iPhone must tell Apple why it asks for this.
    its["free"] = (try? disk.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage.map { Double($0) }
    #else
    its["system"] = "iOS \(process.operatingSystemVersionString)"; its["device"] = Self.name("hw.machine")
    #endif
    return json(its)
  }
  /// Returns a name that the kernel has, such as the model of the device.
  private static func name(_ key: String) -> String? {
    var size = 0
    guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var bytes = [UInt8](repeating: 0, count: size)
    guard sysctlbyname(key, &bytes, &size, nil, 0) == 0 else { return nil }
    return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
  }
}
