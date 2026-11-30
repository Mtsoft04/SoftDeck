import Foundation
import SoftDeckCloud
import Testing

@Test func windowsBackupFixtureMatchesAppleEncryptionEnvelope() throws {
    let fixtures = try #require(Bundle.module.resourceURL?.appending(path: "Fixtures"))
    let url = fixtures.appending(path: "windows-backup.json")
    let bytes = try Data(contentsOf: url)
    let workspace = try #require(UUID(uuidString: "CA110000-0000-0000-0000-000000000001"))
    let key = try CloudKey(recoveryCode: Data(0 ..< 32).base64EncodedString())
    let envelope = try EncryptedWorkspace.decode(bytes)
    let plaintext = try envelope.open(key: key, workspace: workspace, purpose: .backup)
    #expect(plaintext == Data("SoftDeck cross-platform backup fixture v1".utf8))
}
