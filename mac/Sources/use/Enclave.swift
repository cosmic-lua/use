import CryptoKit
import Foundation
import Host
import LocalAuthentication
import Security

/// Makes the key of a locked disk with the Secure Enclave of this Mac, a chip that keeps a secret and uses it only after Touch ID or the password of the Mac. The
/// key comes from that secret and from a public one in the record, so the record alone opens nothing, and no other Mac can open the disk.
final class Enclave: Seal {
  private struct Record: Codable { var enclave: Data, other: Data }

  func make() async throws -> (key: Data, record: Data) {
    guard SecureEnclave.isAvailable, let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence], nil) else { throw Fault("this Mac has no Secure Enclave, which keeps the key") }
    let mine = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access), other = P256.KeyAgreement.PrivateKey()
    let record = try JSONEncoder().encode(Record(enclave: mine.dataRepresentation, other: other.publicKey.rawRepresentation))
    return (try await open(record), record)
  }
  func open(_ record: Data) async throws -> Data {
    // The question to the person holds up its thread, so it has one of its own.
    try await Task.detached {
      let its = try JSONDecoder().decode(Record.self, from: record), context = LAContext(); context.localizedReason = "open your files"
      let mine = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: its.enclave, authenticationContext: context)
      let secret = try mine.sharedSecretFromKeyAgreement(with: P256.KeyAgreement.PublicKey(rawRepresentation: its.other))
      // The text is a part of the key. With another one, nobody can open a disk that is locked.
      return secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: Data("as.cosmic.use disk".utf8), outputByteCount: 32).withUnsafeBytes { Data($0) }
    }.value
  }
}
