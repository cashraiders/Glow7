import Foundation
import CryptoKit

struct VesperLockedPayload {
    static var encryptedEndpoint: String {
        LotGlyphJoin.utf8([
            LotRelayShard0.bytes,
            LotRelayShard1.bytes,
            LotRelayShard2.bytes,
            LotRelayShard3.bytes,
            LotRelayShard4.bytes,
            LotRelayShard5.bytes
        ])
    }
}

struct VesperDerivedKeyRing {
    static var derivedKey: SymmetricKey {
        VesperCipherBox.vesperDeriveSymmetricKey(passphrase: VesperTrustPins.token)
    }
}
