import Foundation
import SoftDeckActions
import Testing

@Test func actionDefinitionRoundTripsWithItsIdentityAndType() throws {
    let definition = try JSONDecoder().decode(
        ActionDefinition.self,
        from: Data(#"{"id":"00000000-0000-0000-0000-000000000001","type":"httpRequest","name":"Example"}"#.utf8)
    )
    let encoded = try JSONEncoder().encode(definition)

    #expect(definition.type == .httpRequest)
    #expect(try JSONDecoder().decode(ActionDefinition.self, from: encoded) == definition)
}
