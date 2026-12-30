import Foundation
import Security

/// Keeps the person's keys for an environment in the keychain of this device, by host, and their sign-ins (`Machine.keeps`). The programs of the machine cannot read them there.
final class Keychain {
  private let its: [CFString: Any]
  init(_ name: String) { its = [kSecClass: kSecClassGenericPassword, kSecAttrService: "as.cosmic.app" + (name.isEmpty ? "" : "~\(name)")] }
  func all() -> [String: String] {
    var found: CFTypeRef?
    guard SecItemCopyMatching(its.merging([kSecMatchLimit: kSecMatchLimitAll, kSecReturnAttributes: true, kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let items = found as? [[CFString: Any]] else { return [:] }
    var out: [String: String] = [:]
    for one in items { if let host = one[kSecAttrAccount] as? String, let data = one[kSecValueData] as? Data { out[host] = String(decoding: data, as: UTF8.self) } }
    return out
  }
  /// Keeps `key`, or deletes the one for `host` with nil. Any thread can call this.
  func keep(_ key: String?, for host: String) throws {
    let one = its.merging([kSecAttrAccount: host]) { $1 }
    guard let key else {
      let status = SecItemDelete(one as CFDictionary)
      if status != errSecSuccess, status != errSecItemNotFound { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
      return
    }
    let data = [kSecValueData: Data(key.utf8)]
    var status = SecItemUpdate(one as CFDictionary, data as CFDictionary)
    if status == errSecItemNotFound { status = SecItemAdd(one.merging(data) { $1 } as CFDictionary, nil) }
    if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
  }
}
