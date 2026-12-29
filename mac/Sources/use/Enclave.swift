import CryptoKit
import Foundation
import Host
import LocalAuthentication
import Security

/// Makes a key, of a locked disk or for the bridge, with the Secure Enclave of this Mac, a chip that keeps a secret and uses it only after Touch ID or the password of the Mac. The
/// key comes from that secret and from a public one in the record, so the record alone opens nothing, and no other Mac gets the key.
final class Enclave: Seal {
  private struct Record: Codable { var enclave: Data, other: Data }
  private let use: String, reason: String
  /// `use` makes the keys of one use differ from those of another. macOS shows the person `reason`, after "cosmic is trying to".
  init(for use: String, _ reason: String) { self.use = use; self.reason = reason }

  func make() async throws -> (key: Data, record: Data) {
    guard SecureEnclave.isAvailable, let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence], nil) else { throw Fault("this Mac has no Secure Enclave, which keeps the key") }
    let mine = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access), other = P256.KeyAgreement.PrivateKey()
    let record = try JSONEncoder().encode(Record(enclave: mine.dataRepresentation, other: other.publicKey.rawRepresentation))
    return (try await open(record), record)
  }
  func open(_ record: Data) async throws -> Data {
    // The question to the person holds up its thread, so it has one of its own.
    try await Task.detached { [use, reason] in
      let its = try JSONDecoder().decode(Record.self, from: record), context = LAContext(); context.localizedReason = reason
      let mine = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: its.enclave, authenticationContext: context)
      let secret = try mine.sharedSecretFromKeyAgreement(with: P256.KeyAgreement.PublicKey(rawRepresentation: its.other))
      return secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: Data("as.cosmic.use \(use)".utf8), outputByteCount: 32).withUnsafeBytes { Data($0) }
    }.value
  }
}
