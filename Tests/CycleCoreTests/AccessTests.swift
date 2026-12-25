import Testing
@testable import CycleCore

struct AccessTests {
    @Test func partialAccessDoesNotAuthorizeOtherApps() {
        let access = WindowAccess(global: { true }, specific: { $0 == "allowed.app" })
        #expect(access.allows("allowed.app"))
        #expect(!access.allows("com.tencent.WeWorkMac"))
        #expect(!access.allows(nil))
        #expect(!access.allows(""))
    }

    @Test func expirationIsCheckedAgain() {
        var allowed = true
        let access = WindowAccess(global: { true }, specific: { _ in allowed })
        #expect(access.allows("com.tencent.WeWorkMac"))
        allowed = false
        #expect(!access.allows("com.tencent.WeWorkMac"))
        allowed = true
        #expect(access.allows("com.tencent.WeWorkMac"))
    }

    @Test func olderSystemsUseGlobalTrust() {
        #expect(WindowAccess(global: { true }, specific: nil).allows("example.app"))
        #expect(!WindowAccess(global: { false }, specific: nil).allows("example.app"))
    }
}
