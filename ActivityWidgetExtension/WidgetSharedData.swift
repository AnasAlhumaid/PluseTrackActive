//
//  WidgetSharedData.swift
//  ActivityWidgetExtension
//

import Foundation

struct WidgetSharedSnapshot {
    let readiness: Int
    let readinessText: String
    let headline: String
    let confidenceKey: String?
    let algorithmVersion: Int?
    let hasReadinessScore: Bool
    let move: Double
    let exercise: Double
    let stand: Double
    let todaySteps: Int
    let dailyStepGoal: Int
    let usesIPhoneMode: Bool
    let sleepHours: Double?
    let sleepNote: String?
    let restingHR: Double?
    let hrvMs: Double?
    let workoutsLast7: Int
    let distanceKm: Double?
    let exerciseMinutesToday: Double
    let updatedAt: Date?
    let isPlaceholder: Bool

    static func load(from suiteName: String) -> WidgetSharedSnapshot {
        let defaults = UserDefaults(suiteName: suiteName)
        let persisted = WidgetSnapshotStore.load(defaults: defaults)
        return WidgetSharedSnapshot(
            readiness: persisted.readiness,
            readinessText: persisted.displayedReadinessText,
            headline: persisted.headline,
            confidenceKey: persisted.displayedConfidenceKey,
            algorithmVersion: persisted.algorithmVersion,
            hasReadinessScore: persisted.displayedReadinessScore != nil,
            move: persisted.moveProgress,
            exercise: persisted.exerciseProgress,
            stand: persisted.standProgress,
            todaySteps: persisted.todaySteps,
            dailyStepGoal: persisted.dailyStepGoal,
            usesIPhoneMode: persisted.usesIPhoneMode,
            sleepHours: persisted.sleepHours,
            sleepNote: persisted.sleepNote,
            restingHR: persisted.restingHR,
            hrvMs: persisted.hrvMs,
            workoutsLast7: persisted.workoutsLast7,
            distanceKm: persisted.distanceKm,
            exerciseMinutesToday: persisted.exerciseMinutesToday,
            updatedAt: persisted.updatedDate,
            isPlaceholder: persisted.isStalePlaceholder
        )
    }
}

enum WidgetSyncFormatter {
    static func label(updatedAt: Date?, isPlaceholder: Bool) -> String {
        if isPlaceholder || updatedAt == nil {
            return NSLocalizedString("sync.widget_stale", comment: "")
        }
        guard let updatedAt else {
            return NSLocalizedString("sync.widget_stale", comment: "")
        }
        let interval = Date().timeIntervalSince(updatedAt)
        if interval < 60 {
            return NSLocalizedString("sync.just_now", comment: "")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.locale = .current
        let relative = formatter.localizedString(for: updatedAt, relativeTo: Date())
        return String(format: NSLocalizedString("sync.updated_ago", comment: ""), locale: Locale.current, relative)
    }
}
