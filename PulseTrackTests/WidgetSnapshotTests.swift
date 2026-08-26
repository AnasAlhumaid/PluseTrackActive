//
//  WidgetSnapshotTests.swift
//  PulseTrackTests
//

import Foundation
import Testing
@testable import PulseTrack

struct WidgetSnapshotTests {
    @Test func encodeDecodeRoundTrip() {
        let original = PersistedWidgetSnapshot(
            schemaVersion: 1,
            readiness: 81,
            headline: "Solid training mode",
            moveProgress: 0.4,
            exerciseProgress: 0.6,
            standProgress: 0.8,
            todaySteps: 7_500,
            dailyStepGoal: 10_000,
            usesIPhoneMode: true,
            sleepHours: 7.2,
            sleepNote: "Adequate rest",
            restingHR: nil,
            hrvMs: nil,
            workoutsLast7: 3,
            distanceKm: 4.2,
            exerciseMinutesToday: 22,
            updatedAt: 1_700_000_000
        )

        let data = try? JSONEncoder().encode(original)
        let decoded = data.flatMap { try? JSONDecoder().decode(PersistedWidgetSnapshot.self, from: $0) }
        #expect(decoded == original)
        #expect(decoded?.updatedDate != nil)
        #expect(decoded?.isStalePlaceholder == false)
    }

    @Test func missingSnapshotIsSafePlaceholder() {
        let suite = "PulseTrackTests.missing.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)
        defaults?.removePersistentDomain(forName: suite)
        let snapshot = WidgetSnapshotStore.load(defaults: defaults)
        #expect(snapshot.isStalePlaceholder)
        #expect(snapshot.readiness == 0)
        #expect(snapshot.updatedDate == nil)
        defaults?.removePersistentDomain(forName: suite)
    }

    @Test func corruptSnapshotDoesNotCrash() {
        let suite = "PulseTrackTests.corrupt.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(Data([0xFF, 0x00, 0x13]), forKey: PersistedWidgetSnapshot.userDefaultsKey)
        let snapshot = WidgetSnapshotStore.load(defaults: defaults)
        #expect(snapshot.isStalePlaceholder)
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func saveThenLoadUsesSingleAtomicKey() {
        let suite = "PulseTrackTests.save.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        var snapshot = PersistedWidgetSnapshot.empty
        snapshot.readiness = 64
        snapshot.headline = "Balanced — pace yourself"
        snapshot.todaySteps = 3_210
        snapshot.updatedAt = Date().timeIntervalSince1970
        WidgetSnapshotStore.save(snapshot, defaults: defaults)

        let loaded = WidgetSnapshotStore.load(defaults: defaults)
        #expect(loaded.readiness == 64)
        #expect(loaded.todaySteps == 3_210)
        #expect(loaded.isStalePlaceholder == false)
        #expect(defaults.data(forKey: PersistedWidgetSnapshot.userDefaultsKey) != nil)
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func legacyKeysStillDecode() {
        let suite = "PulseTrackTests.legacy.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(77, forKey: "widget.readiness")
        defaults.set("Solid training mode", forKey: "widget.headline")
        defaults.set(1_234, forKey: "widget.todaySteps")
        defaults.set(Date().timeIntervalSince1970, forKey: "widget.updatedAt")
        let loaded = WidgetSnapshotStore.load(defaults: defaults)
        #expect(loaded.readiness == 77)
        #expect(loaded.todaySteps == 1_234)
        #expect(loaded.updatedDate != nil)
        defaults.removePersistentDomain(forName: suite)
    }
}

struct MetricFormattingTests {
    @Test func relativeUpdateUsesJustNowUnderOneMinute() {
        let now = Date()
        let label = MetricFormatting.relativeUpdated(from: now.addingTimeInterval(-10), now: now)
        #expect(label == L10n.string("sync.just_now"))
    }

    @Test func sleepHoursFormatContainsNumber() {
        let formatted = MetricFormatting.sleepHours(7.5)
        #expect(formatted.contains("7"))
    }
}
