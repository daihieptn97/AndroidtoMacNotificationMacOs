import Foundation
import CryptoKit

struct BridgeConfig: Equatable {
    let apiKey: String
    let symmetricKey: SymmetricKey

    var encryptionKeyData: Data {
        symmetricKey.withUnsafeBytes { Data($0) }
    }

    func qrPayloadDict(port: UInt16) -> [String: Any] {
        return [
            "api_key": apiKey,
            "encryption_key": encryptionKeyData.base64EncodedString(),
            "port": port
        ]
    }
}

final class BridgeConfigManager {
    static let shared = BridgeConfigManager()

    private let apiKeyIdentifier = "bridge_api_key"
    private let encryptionKeyIdentifier = "bridge_encryption_key"
    private let queue = DispatchQueue(label: "BridgeConfigQueue")

    private init() {}

    func currentConfig() throws -> BridgeConfig {
        try queue.sync {
            if let apiKeyData = try KeychainHelper.read(key: apiKeyIdentifier),
               let encryptionKeyData = try KeychainHelper.read(key: encryptionKeyIdentifier),
               let apiKey = String(data: apiKeyData, encoding: .utf8) {
                return BridgeConfig(apiKey: apiKey, symmetricKey: SymmetricKey(data: encryptionKeyData))
            }
            return try regenerateConfigLocked()
        }
    }

    func regenerateConfig() throws -> BridgeConfig {
        try queue.sync {
            try regenerateConfigLocked()
        }
    }

    private func regenerateConfigLocked() throws -> BridgeConfig {
        let apiKey = UUID().uuidString
        let symmetricKey = SymmetricKey(size: .bits256)
        let apiKeyData = Data(apiKey.utf8)
        let encryptionData = symmetricKey.withUnsafeBytes { Data($0) }
        try KeychainHelper.save(key: apiKeyIdentifier, data: apiKeyData)
        try KeychainHelper.save(key: encryptionKeyIdentifier, data: encryptionData)
        return BridgeConfig(apiKey: apiKey, symmetricKey: symmetricKey)
    }
}
