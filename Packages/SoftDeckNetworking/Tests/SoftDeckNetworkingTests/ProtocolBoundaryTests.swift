import Foundation
@testable import SoftDeckNetworking
import SoftDeckSecurity
import Testing

@Test func boundedMalformedFramesFailClosed() {
    var seed: UInt64 = 17
    for size in 1 ... 256 {
        var frame = Data([1])
        for _ in 1 ..< size {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            frame.append(UInt8(truncatingIfNeeded: seed >> 32))
        }
        #expect(throws: ControlFailure.invalidMessage) { try ControlEnvelope.decode(frame) }
        #expect(throws: PairingError.invalidMessage) { try PairingMessage.decode(frame) }
    }
}
