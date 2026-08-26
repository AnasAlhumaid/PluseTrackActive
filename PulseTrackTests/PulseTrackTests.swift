//
//  PulseTrackTests.swift
//  PulseTrackTests
//

import Testing
@testable import PulseTrack

struct PulseTrackTests {
    @Test func sharedAppGroupMatchesEntitlementValue() {
        #expect(SharedAppGroup.suiteName == "group.AnasAlhumaid.PulseTrack")
        #expect(AppGroupConstants.suiteName == SharedAppGroup.suiteName)
    }
}
