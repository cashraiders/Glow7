import CryptoKit
import Foundation

struct MarqueeCipherBox {
    static func marqueeDeriveSymmetricKey(passphrase: String) -> SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data(passphrase.utf8)))
    }

    static func marqueeOpenPlaintextStringFromBase64(_ text: String, key: SymmetricKey) throws -> String {
        guard let combined = Data(base64Encoded: text) else {
            throw MarqueeCipherFault.invalidBase64Payload
        }
        let sealedBox = try AES.GCM.SealedBox(combined: combined)
        let plaintext = try AES.GCM.open(sealedBox, using: key)
        guard let plainString = String(data: plaintext, encoding: .utf8) else {
            throw MarqueeCipherFault.invalidUTF8Plaintext
        }
        return plainString
    }
}

enum MarqueeCipherFault: Error {
    case invalidBase64Payload
    case invalidUTF8Plaintext
}

struct MarqueeDerivedKeyRing {
    static var derivedKey: SymmetricKey {
        MarqueeCipherBox.marqueeDeriveSymmetricKey(passphrase: MarqueeTrustPins.token)
    }
}
