import Foundation
import SoftDeckModels
import SoftDeckSecurity
import Testing

@Test func secureStorageKeysIsolateAccountsAndServices() {
    let key = SecureStorageKey(service: "test.service", account: "local")

    #expect(key == SecureStorageKey(service: "test.service", account: "local"))
    #expect(key != SecureStorageKey(service: "test.other", account: "local"))
    #expect(key != SecureStorageKey(service: "test.service", account: "other"))
}

@Test func defaultSecurityAdaptersRejectClaimedIdentityAndCredentialStorage() async {
    await #expect(throws: AuthenticationFailure.rejected) {
        try await DenySessionAuthentication().authenticate(claimedDeviceID: DeviceID(), proof: Data())
    }
    await #expect(throws: SecureStorageFailure.unavailable) {
        try await UnavailableSecureStorage().read(SecureStorageKey(service: "test", account: "local"))
    }
}
