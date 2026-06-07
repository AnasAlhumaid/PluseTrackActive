//
//  StepGoalStore.swift
//  PulseTrack
//

import Foundation

enum StepGoalStore {
    static let defaultGoal = 10_000
    static let presets = [6_000, 8_000, 10_000, 12_000, 15_000]

    private static let key = "pulsetrack.dailyStepGoal"

    static var dailyGoal: Int {
        get {
            if let group = UserDefaults(suiteName: AppGroupConstants.suiteName)?.integer(forKey: key), group > 0 {
                return group
            }
            let local = UserDefaults.standard.integer(forKey: key)
            return local > 0 ? local : defaultGoal
        }
        set {
            let clamped = max(1_000, min(newValue, 50_000))
            UserDefaults(suiteName: AppGroupConstants.suiteName)?.set(clamped, forKey: key)
            UserDefaults.standard.set(clamped, forKey: key)
        }
    }
}
