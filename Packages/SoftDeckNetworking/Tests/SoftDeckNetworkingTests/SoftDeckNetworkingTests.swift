import SoftDeckNetworking
import Testing

@Test func offlineProviderReportsDisconnectedThroughContract() async {
    let provider: any ConnectionStateProviding = OfflineConnection()
    #expect(await provider.connectionStatus == .disconnected)
}
