import Foundation
import SoftDeckModels
import Testing

@Test func deviceRoundTripsWithSingleValueIdentifier() throws {
    let id = DeviceID()
    let device = DeviceInfo(id: id, name: "Controller", platform: .iOS)
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()

    #expect(try decoder.decode(DeviceInfo.self, from: encoder.encode(device)) == device)
    #expect(try encoder.encode(id) == encoder.encode(id.rawValue))
}
