import AppKit
import AuthenticationServices
import CryptoKit
import Host

/// Makes the key for the `cosmic machine --page` of the person with a passkey of use.cosmic.as. That site names this app (cmd/site), and the app has the right to its passkeys only with the
/// signature for TestFlight (cmd/mac/main.tl). The record is the id of the passkey, which is on all devices of the person that share their passwords.
final class Passkey: NSObject, Seal, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
  private let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: "use.cosmic.as")
  /// The same words give the same key each time.
  private let salt = ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues(saltInput1: Data("cosmic: the key for a computer, 1".utf8))
  private var asking: CheckedContinuation<ASAuthorizationCredential, Error>?, controller: ASAuthorizationController?
  /// Nobody checks the signature of a passkey here, so nothing has to remember what it signs.
  private static func random(_ count: Int) -> Data { Data((0..<count).map { _ in UInt8.random(in: 0...255) }) }

  func make() async throws -> (key: Data, record: Data) {
    let request = provider.createCredentialRegistrationRequest(challenge: Self.random(32), name: "cosmic", userID: Self.random(16))
    request.prf = .checkForSupport
    guard let made = try await ask(request) as? ASAuthorizationPlatformPublicKeyCredentialRegistration else { throw Fault("macOS made no passkey") }
    return (try await open(made.credentialID), made.credentialID)
  }
  func open(_ record: Data) async throws -> Data {
    let request = provider.createCredentialAssertionRequest(challenge: Self.random(32))
    request.allowedCredentials = [ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: record)]
    request.userVerificationPreference = .required; request.prf = .inputValues(salt)
    guard let its = try await ask(request) as? ASAuthorizationPlatformPublicKeyCredentialAssertion, let key = its.prf?.first else { throw Fault("this passkey cannot make a key") }
    return key.withUnsafeBytes { Data($0) }
  }
  @MainActor private func ask(_ request: ASAuthorizationRequest) async throws -> ASAuthorizationCredential {
    if asking != nil { throw Fault("macOS already asks for a passkey") }
    let controller = ASAuthorizationController(authorizationRequests: [request]); controller.delegate = self; controller.presentationContextProvider = self; self.controller = controller
    defer { self.controller = nil }
    do { return try await withCheckedThrowingContinuation { asking = $0; controller.performRequests() } }
    catch let error as ASAuthorizationError where error.code == .canceled { throw Fault("no passkey was used") }
  }
  func authorizationController(controller _: ASAuthorizationController, didCompleteWithAuthorization its: ASAuthorization) { asking?.resume(returning: its.credential); asking = nil }
  func authorizationController(controller _: ASAuthorizationController, didCompleteWithError error: Error) { asking?.resume(throwing: error); asking = nil }
  func presentationAnchor(for _: ASAuthorizationController) -> ASPresentationAnchor { NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor() }
}
