import Foundation
import Security

/// Keeps the person's keys, by host, and their sign-ins (`Machine.keeps`).
public protocol Keys: AnyObject {
  func all() -> [String: String]
  /// Keeps `key`, or deletes the one for `host` with nil. Any thread can call this.
  func keep(_ key: String?, for host: String) throws
}

private func check(_ status: OSStatus) throws { if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) } }

/// Keeps the keys of an environment in the person's keychain, by the name of the environment, where the programs of the machine cannot read them.
public final class Keychain: Keys {
  private let its: [CFString: Any]
  public init(_ name: String) { its = [kSecClass: kSecClassGenericPassword, kSecAttrService: "as.cosmic.app" + (name.isEmpty ? "" : "~\(name)")] }
  public func all() -> [String: String] {
    var found: CFTypeRef?
    guard SecItemCopyMatching(its.merging([kSecMatchLimit: kSecMatchLimitAll, kSecReturnAttributes: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let items = found as? [[CFString: Any]] else { return [:] }
    var out: [String: String] = [:]
    // macOS gives the data of only one item at a time.
    for host in items.compactMap({ $0[kSecAttrAccount] as? String }) {
      var data: CFTypeRef?
      if SecItemCopyMatching(its.merging([kSecAttrAccount: host, kSecReturnData: true]) { $1 } as CFDictionary, &data) == errSecSuccess, let data = data as? Data { out[host] = String(decoding: data, as: UTF8.self) }
    }
    return out
  }
  public func keep(_ key: String?, for host: String) throws {
    let one = its.merging([kSecAttrAccount: host]) { $1 }
    guard let key else {
      let status = SecItemDelete(one as CFDictionary)
      if status != errSecItemNotFound { try check(status) }
      return
    }
    let data = [kSecValueData: Data(key.utf8)], status = SecItemUpdate(one as CFDictionary, data as CFDictionary)
    try check(status == errSecItemNotFound ? SecItemAdd(one.merging(data) { $1 } as CFDictionary, nil) : status)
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
