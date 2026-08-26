//
//  WidgetDataStore.swift
//  PulseTrack
//

import Foundation
import WidgetKit

enum WidgetDataStore {
    static func saveSnapshot(
        readiness: Int,
        headline: String,
        moveProgress: Double,
        exerciseProgress: Double,
        standProgress: Double,
        todaySteps: Int,
        dailyStepGoal: Int,
        sleepHours: Double?,
        sleepNote: String?,
        restingHR: Double?,
        hrvMs: Double?,
        workoutsLast7: Int,
        distanceKm: Double?,
        exerciseMinutesToday: Double,
        usesIPhoneMode: Bool,
        readinessScoreV2: Int? = nil,
        algorithmVersion: Int? = nil,
        confidenceKey: String? = nil,
        hasReadinessScore: Bool? = nil
    ) {
        let snapshot = PersistedWidgetSnapshot(
            schemaVersion: PersistedWidgetSnapshot.currentSchemaVersion,
            readiness: readiness,
            headline: headline,
            moveProgress: moveProgress,
            exerciseProgress: exerciseProgress,
            standProgress: standProgress,
            todaySteps: todaySteps,
            dailyStepGoal: dailyStepGoal,
            usesIPhoneMode: usesIPhoneMode,
            sleepHours: sleepHours,
            sleepNote: sleepNote,
            restingHR: restingHR,
            hrvMs: hrvMs,
            workoutsLast7: workoutsLast7,
            distanceKm: distanceKm,
            exerciseMinutesToday: exerciseMinutesToday,
            updatedAt: Date().timeIntervalSince1970,
            readinessScoreV2: readinessScoreV2,
            algorithmVersion: algorithmVersion,
            confidenceKey: confidenceKey,
            hasReadinessScore: hasReadinessScore
        )
        WidgetSnapshotStore.save(snapshot)
        WidgetCenter.shared.reloadTimelines(ofKind: "PulseTrackWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "PulseTrackLockWidget")
    }

    static var lastUpdatedAt: Date? {
        WidgetSnapshotStore.load().updatedDate
    }
}
