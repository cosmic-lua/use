import Foundation
import Security

/// Keeps the person's keys in the keychain of this device, by host. The programs of the machine cannot read them there.
final class Keychain {
  private let its: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "as.cosmic.app"]
  func all() -> [String: String] {
    var found: CFTypeRef?
    guard SecItemCopyMatching(its.merging([kSecMatchLimit: kSecMatchLimitAll, kSecReturnAttributes: true, kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let items = found as? [[CFString: Any]] else { return [:] }
    var out: [String: String] = [:]
    for one in items { if let host = one[kSecAttrAccount] as? String, let data = one[kSecValueData] as? Data { out[host] = String(decoding: data, as: UTF8.self) } }
    return out
  }
  func keep(_ key: String, for host: String) throws {
    let one = its.merging([kSecAttrAccount: host]) { $1 }, data = [kSecValueData: Data(key.utf8)]
    var status = SecItemUpdate(one as CFDictionary, data as CFDictionary)
    if status == errSecItemNotFound { status = SecItemAdd(one.merging(data) { $1 } as CFDictionary, nil) }
    if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
  }
}
