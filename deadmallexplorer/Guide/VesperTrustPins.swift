import Foundation

public struct VesperTrustPins {
    static var token: String {
        LotGlyphJoin.utf8([
            LotSignalAlpha.bytes,
            LotSignalBeta.bytes
        ])
    }

    public static var userTrust: String {
        LotGlyphJoin.utf8([
            LotTrustSliceA.bytes,
            LotTrustSliceB.bytes,
            LotTrustSliceC.bytes,
            LotTrustSliceD.bytes
        ])
    }
}
