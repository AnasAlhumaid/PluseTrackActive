import Foundation
import Testing
@testable import PulseTrack

struct WearableCompanionTests {
    @Test func onlySecureEndpointsAreAccepted() {
        #expect(CompanionConfiguration.secureURL("https://example.com/companion") != nil)
        for text in ["", "http://example.com", "https://user:password@example.com", "https://example.com?a=secret", "https://example.com#secret"] {
            #expect(CompanionConfiguration.secureURL(text) == nil)
        }
    }

    @Test func storeLinksAllowThePlayDeviceSelectionPageOnly() {
        #expect(CompanionConfiguration.storeURL("https://play.google.com/store/apps/details?id=com.pulsetrack.companion") != nil)
        #expect(CompanionConfiguration.storeURL("https://example.com/store/apps/details?id=other") == nil)
        #expect(CompanionConfiguration.storeURL("https://play.google.com/store/apps/details") == nil)
    }

    @Test func cloudTimestampFormatsDecode() throws {
        let data = Data("""
        {"sessionId":"0123456789abcdef0123456789abcdef","paired":true,"device":"Galaxy Watch7",
        "latestHeartRate":{"id":"one","metric":"heartRate","unit":"bpm","value":72,"measuredAt":"2026-10-19T12:00:00.123Z"},
        "lastUploadAt":"2026-10-19T12:00:01Z","expiresAt":"2026-11-18T12:00:00Z","serverTime":"2026-10-19T12:00:02Z"}
        """.utf8)
        let snapshot = try CompanionAPI.decoder().decode(CompanionSnapshot.self, from: data)
        #expect(snapshot.latestHeartRate?.isValid == true)
        #expect(snapshot.latestHeartRate?.value == 72)
    }

    @Test func aLiveHeartRateIsNotAcceptedAsAnotherMetric() {
        let rhr = CompanionHeartRate(id: "one", metric: "restingHeartRate", unit: "bpm", value: 60, measuredAt: .now)
        let invalid = CompanionHeartRate(id: "one", metric: "heartRate", unit: "bpm", value: .infinity, measuredAt: .now)
        #expect(!rhr.isValid)
        #expect(!invalid.isValid)
    }
}
