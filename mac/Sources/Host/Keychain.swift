import Foundation
import Security

private func check(_ status: OSStatus) throws {
  if status != errSecSuccess { throw Fault("the keychain does not open: \(SecCopyErrorMessageString(status, nil).map { $0 as String } ?? "status \(status)")") }
}

/// Keeps the key of the person's keys of an environment (`Factotum`) in the keychain, by the name of the environment.
public final class Keychain: Secret {
  private let its: [CFString: Any]
  public init(_ name: String) { its = [kSecClass: kSecClassGenericPassword, kSecAttrService: "as.cosmic.app keys" + (name.isEmpty ? "" : "~\(name)")] }
  public func get() throws -> Data? {
    var found: CFTypeRef?; let status = SecItemCopyMatching(its.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found)
    if status == errSecItemNotFound { return nil }
    try check(status); return found as? Data
  }
  public func put(_ key: Data) throws {
    var new = its.merging([kSecValueData: key]) { $1 }
    #if os(iOS)
    // The machine can start again after the person has locked the device.
    new[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
    #endif
    try check(SecItemAdd(new as CFDictionary, nil))
  }
}
