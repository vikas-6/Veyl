import CommonCrypto
import Foundation
import Security

/// The Keychain holds a verifier. Changing the record format requires a migration for people who already use password-only mode.
enum AppPassword {
  static func valid(_ value: String) -> Bool {
    value.count >= 8 || (value.count >= 4 && value.utf8.allSatisfy { (48...57).contains($0) })
  }

  private static let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "in.vikaskumar.veyl.unlock",
    kSecAttrAccount as String: "local",
  ]

  // Existing records contain a 16-byte salt followed by the 32-byte derived key.
  static func record(_ password: String, salt: Data) -> Data? {
    guard salt.count == 16 else { return nil }
    var key = [UInt8](repeating: 0, count: 32)
    let status = password.withCString { bytes in
      salt.withUnsafeBytes { raw in
        CCKeyDerivationPBKDF(
          CCPBKDFAlgorithm(kCCPBKDF2), bytes, password.utf8.count,
          raw.bindMemory(to: UInt8.self).baseAddress, salt.count,
          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &key, 32)
      }
    }
    return status == kCCSuccess ? salt + Data(key) : nil
  }

  static func save(_ password: String?) -> OSStatus {
    guard let password else {
      let status = SecItemDelete(query as CFDictionary)
      return status == errSecItemNotFound ? errSecSuccess : status
    }
    var salt = [UInt8](repeating: 0, count: 16)
    guard SecRandomCopyBytes(kSecRandomDefault, 16, &salt) == errSecSuccess,
      let value = record(password, salt: Data(salt))
    else { return errSecInternalComponent }
    let fields = [kSecValueData as String: value]
    let status = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
    guard status == errSecItemNotFound else { return status }
    var item = query
    item[kSecValueData as String] = value
    item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    return SecItemAdd(item as CFDictionary, nil)
  }

  static func matches(_ password: String, stored: Data) -> Bool {
    guard stored.count == 48, let candidate = record(password, salt: stored.prefix(16)) else {
      return false
    }
    return zip(candidate, stored).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
  }

  static func verify(_ password: String) -> Bool? {
    var read = query
    read[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(read as CFDictionary, &value) == errSecSuccess,
      let stored = value as? Data
    else { return nil }
    return matches(password, stored: stored)
  }
}
