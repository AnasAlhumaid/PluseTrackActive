//
//  WidgetSharedData.swift
//  ActivityWidgetExtension
//

import Foundation

enum WidgetSharedKeys {
    static let readiness = "widget.readiness"
    static let headline = "widget.headline"
    static let moveProgress = "widget.moveProgress"
    static let exerciseProgress = "widget.exerciseProgress"
    static let standProgress = "widget.standProgress"
    static let todaySteps = "widget.todaySteps"
    static let hasSleep = "widget.hasSleep"
    static let sleepHours = "widget.sleepHours"
    static let sleepNote = "widget.sleepNote"
    static let hasRestingHR = "widget.hasRestingHR"
    static let restingHR = "widget.restingHR"
    static let hasHRV = "widget.hasHRV"
    static let hrvMs = "widget.hrvMs"
    static let workoutsLast7 = "widget.workoutsLast7"
    static let hasDistance = "widget.hasDistance"
    static let distanceKm = "widget.distanceKm"
    static let exerciseMinutesToday = "widget.exerciseMinutesToday"
    static let dailyStepGoal = "widget.dailyStepGoal"
    static let usesIPhoneMode = "widget.usesIPhoneMode"
    static let updatedAt = "widget.updatedAt"
}

struct WidgetSharedSnapshot {
    let readiness: Int
    let headline: String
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

    static func load(from suiteName: String) -> WidgetSharedSnapshot {
        let def = UserDefaults(suiteName: suiteName)
        let updatedTimestamp = def?.double(forKey: WidgetSharedKeys.updatedAt) ?? 0
        let updatedAt = updatedTimestamp > 0 ? Date(timeIntervalSince1970: updatedTimestamp) : nil

        return WidgetSharedSnapshot(
            readiness: def?.integer(forKey: WidgetSharedKeys.readiness) ?? 0,
            headline: def?.string(forKey: WidgetSharedKeys.headline) ?? "",
            move: def?.double(forKey: WidgetSharedKeys.moveProgress) ?? 0,
            exercise: def?.double(forKey: WidgetSharedKeys.exerciseProgress) ?? 0,
            stand: def?.double(forKey: WidgetSharedKeys.standProgress) ?? 0,
            todaySteps: def?.integer(forKey: WidgetSharedKeys.todaySteps) ?? 0,
            dailyStepGoal: {
                let goal = def?.integer(forKey: WidgetSharedKeys.dailyStepGoal) ?? 0
                return goal > 0 ? goal : 10_000
            }(),
            usesIPhoneMode: def?.bool(forKey: WidgetSharedKeys.usesIPhoneMode) ?? false,
            sleepHours: def?.bool(forKey: WidgetSharedKeys.hasSleep) == true ? def?.double(forKey: WidgetSharedKeys.sleepHours) : nil,
            sleepNote: def?.bool(forKey: WidgetSharedKeys.hasSleep) == true ? def?.string(forKey: WidgetSharedKeys.sleepNote) : nil,
            restingHR: def?.bool(forKey: WidgetSharedKeys.hasRestingHR) == true ? def?.double(forKey: WidgetSharedKeys.restingHR) : nil,
            hrvMs: def?.bool(forKey: WidgetSharedKeys.hasHRV) == true ? def?.double(forKey: WidgetSharedKeys.hrvMs) : nil,
            workoutsLast7: def?.integer(forKey: WidgetSharedKeys.workoutsLast7) ?? 0,
            distanceKm: def?.bool(forKey: WidgetSharedKeys.hasDistance) == true ? def?.double(forKey: WidgetSharedKeys.distanceKm) : nil,
            exerciseMinutesToday: def?.double(forKey: WidgetSharedKeys.exerciseMinutesToday) ?? 0,
            updatedAt: updatedAt
        )
    }
}

enum WidgetSyncFormatter {
    static func label(updatedAt: Date?) -> String {
        guard let updatedAt else {
            return NSLocalizedString("sync.widget_stale", comment: "")
        }
        let interval = Date().timeIntervalSince(updatedAt)
        if interval < 60 {
            return NSLocalizedString("sync.just_now", comment: "")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        let relative = formatter.localizedString(for: updatedAt, relativeTo: Date())
        return String(format: NSLocalizedString("sync.updated_ago", comment: ""), locale: Locale.current, relative)
    }
}
