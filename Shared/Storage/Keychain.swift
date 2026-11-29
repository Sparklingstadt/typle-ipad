import Foundation
import Security

/// The Keychain items of the logins the app had. Both are gone: the self-hosted API's before v0.56.0, and the web app's
/// account login, which typle-r v2.55.0 removed (the app's tokens stopped working then).
enum Keychain {
  private static let services = ["typle.api-token", "typle.account-token"]

  /// Forgets the tokens, which no server takes any more.
  static func removeTokens() {
    for service in services {
      let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                  kSecAttrAccount as String: "github"]
      SecItemDelete(query as CFDictionary)
    }
  }
}
