import Foundation
import Testing

@testable import RouteKitCore

struct AppVersionDisplayTests {
    @Test func prefersBundleShortVersionWhenPresent() {
        #expect(AppVersion.displayedMarketing(bundleShortVersion: "1.4.0") == "1.4.0")
        #expect(AppVersion.displayedMarketing(bundleShortVersion: "  0.2.3-dev  ") == "0.2.3-dev")
    }

    @Test func fallsBackToSyncedMarketingWhenBundleVersionMissing() {
        #expect(AppVersion.displayedMarketing(bundleShortVersion: nil) == AppVersion.marketing)
        #expect(AppVersion.displayedMarketing(bundleShortVersion: "") == AppVersion.marketing)
        #expect(AppVersion.displayedMarketing(bundleShortVersion: "   ") == AppVersion.marketing)
        #expect(AppVersion.displayedMarketing(bundleShortVersion: "0.0.0") == AppVersion.marketing)
    }

    @Test func marketingVersionIsNonEmptySemver() {
        #expect(AppVersion.marketing.range(of: #"^[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil)
        #expect(!AppVersion.displayedMarketing.isEmpty)
    }
}
