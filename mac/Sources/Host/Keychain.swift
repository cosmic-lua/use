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

/// Keeps the key of the machine of an environment that the app saved when it closed.
public final class Closed: Safe {
  private let its: [CFString: Any]
  /// `build` names this version of the app.
  public init(_ name: String, build: String) {
    let all: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "as.cosmic.app saved machine" + (name.isEmpty ? "" : "~\(name)")]
    #if os(macOS)
    // macOS can refuse to replace what another version has stored, so each one has an item of its own.
    its = all.merging([kSecAttrAccount: build]) { $1 }
    #else
    its = all
    #endif
  }
  public func put(_ key: Data) throws {
    SecItemDelete(its as CFDictionary)
    var new = its.merging([kSecValueData: key]) { $1 }
    #if os(iOS)
    // The app also saves the machine after the person has locked the device.
    new[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    #endif
    try check(SecItemAdd(new as CFDictionary, nil))
  }
  public func take() -> Data? {
    var found: CFTypeRef?; defer { SecItemDelete(its as CFDictionary) }
    return SecItemCopyMatching(its.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
  }
}
