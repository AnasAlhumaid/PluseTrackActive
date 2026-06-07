//
//  WidgetDataStore.swift
//  PulseTrack
//

import Foundation
import WidgetKit

enum WidgetDataStore {
    private enum Keys {
        static let readiness = "widget.readiness"
        static let headline = "widget.headline"
        static let moveProgress = "widget.moveProgress"
        static let exerciseProgress = "widget.exerciseProgress"
        static let standProgress = "widget.standProgress"
        static let todaySteps = "widget.todaySteps"
        static let dailyStepGoal = "widget.dailyStepGoal"
        static let usesIPhoneMode = "widget.usesIPhoneMode"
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
        static let updatedAt = "widget.updatedAt"
    }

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
        usesIPhoneMode: Bool
    ) {
        let defaults = UserDefaults(suiteName: AppGroupConstants.suiteName)
        defaults?.set(readiness, forKey: Keys.readiness)
        defaults?.set(headline, forKey: Keys.headline)
        defaults?.set(moveProgress, forKey: Keys.moveProgress)
        defaults?.set(exerciseProgress, forKey: Keys.exerciseProgress)
        defaults?.set(standProgress, forKey: Keys.standProgress)
        defaults?.set(todaySteps, forKey: Keys.todaySteps)
        defaults?.set(dailyStepGoal, forKey: Keys.dailyStepGoal)
        defaults?.set(usesIPhoneMode, forKey: Keys.usesIPhoneMode)
        defaults?.set(workoutsLast7, forKey: Keys.workoutsLast7)
        defaults?.set(exerciseMinutesToday, forKey: Keys.exerciseMinutesToday)

        if let sleepHours, let sleepNote {
            defaults?.set(true, forKey: Keys.hasSleep)
            defaults?.set(sleepHours, forKey: Keys.sleepHours)
            defaults?.set(sleepNote, forKey: Keys.sleepNote)
        } else {
            defaults?.set(false, forKey: Keys.hasSleep)
            defaults?.removeObject(forKey: Keys.sleepHours)
            defaults?.removeObject(forKey: Keys.sleepNote)
        }

        if let restingHR {
            defaults?.set(true, forKey: Keys.hasRestingHR)
            defaults?.set(restingHR, forKey: Keys.restingHR)
        } else {
            defaults?.set(false, forKey: Keys.hasRestingHR)
            defaults?.removeObject(forKey: Keys.restingHR)
        }

        if let hrvMs {
            defaults?.set(true, forKey: Keys.hasHRV)
            defaults?.set(hrvMs, forKey: Keys.hrvMs)
        } else {
            defaults?.set(false, forKey: Keys.hasHRV)
            defaults?.removeObject(forKey: Keys.hrvMs)
        }

        if let distanceKm {
            defaults?.set(true, forKey: Keys.hasDistance)
            defaults?.set(distanceKm, forKey: Keys.distanceKm)
        } else {
            defaults?.set(false, forKey: Keys.hasDistance)
            defaults?.removeObject(forKey: Keys.distanceKm)
        }

        defaults?.set(Date().timeIntervalSince1970, forKey: Keys.updatedAt)
        WidgetCenter.shared.reloadTimelines(ofKind: "PulseTrackWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "PulseTrackLockWidget")
    }

    static var lastUpdatedAt: Date? {
        let timestamp = UserDefaults(suiteName: AppGroupConstants.suiteName)?.double(forKey: Keys.updatedAt) ?? 0
        return timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil
    }
}
