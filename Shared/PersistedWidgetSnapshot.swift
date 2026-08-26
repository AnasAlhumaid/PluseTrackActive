//
//  PersistedWidgetSnapshot.swift
//  PulseTrack
//

import Foundation

/// Single App Group payload shared by the app and widget extension.
/// Encoded as one JSON blob so a save is atomic per UserDefaults key.
struct PersistedWidgetSnapshot: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1
    static let userDefaultsKey = "widget.snapshot.v1"

    var schemaVersion: Int
    var readiness: Int
    var headline: String
    var moveProgress: Double
    var exerciseProgress: Double
    var standProgress: Double
    var todaySteps: Int
    var dailyStepGoal: Int
    var usesIPhoneMode: Bool
    var sleepHours: Double?
    var sleepNote: String?
    var restingHR: Double?
    var hrvMs: Double?
    var workoutsLast7: Int
    var distanceKm: Double?
    var exerciseMinutesToday: Double
    /// Seconds since 1970. Nil means the widget has never been synced.
    var updatedAt: TimeInterval?

    static let empty = PersistedWidgetSnapshot(
        schemaVersion: currentSchemaVersion,
        readiness: 0,
        headline: "",
        moveProgress: 0,
        exerciseProgress: 0,
        standProgress: 0,
        todaySteps: 0,
        dailyStepGoal: 10_000,
        usesIPhoneMode: false,
        sleepHours: nil,
        sleepNote: nil,
        restingHR: nil,
        hrvMs: nil,
        workoutsLast7: 0,
        distanceKm: nil,
        exerciseMinutesToday: 0,
        updatedAt: nil
    )

    var updatedDate: Date? {
        guard let updatedAt, updatedAt > 0 else { return nil }
        return Date(timeIntervalSince1970: updatedAt)
    }

    var isStalePlaceholder: Bool {
        updatedAt == nil
    }
}

enum WidgetSnapshotStore {
    static func save(_ snapshot: PersistedWidgetSnapshot, defaults: UserDefaults? = UserDefaults(suiteName: SharedAppGroup.suiteName)) {
        guard let defaults else { return }
        var payload = snapshot
        payload.schemaVersion = PersistedWidgetSnapshot.currentSchemaVersion
        guard let data = try? JSONEncoder().encode(payload) else { return }
        defaults.set(data, forKey: PersistedWidgetSnapshot.userDefaultsKey)
    }

    static func load(defaults: UserDefaults? = UserDefaults(suiteName: SharedAppGroup.suiteName)) -> PersistedWidgetSnapshot {
        guard let defaults else { return .empty }

        if let data = defaults.data(forKey: PersistedWidgetSnapshot.userDefaultsKey) {
            if let decoded = try? JSONDecoder().decode(PersistedWidgetSnapshot.self, from: data) {
                return decoded
            }
        }

        return loadLegacy(from: defaults)
    }

    /// Previous per-key layout from PulseTrack 1.1 / build 2.
    static func loadLegacy(from defaults: UserDefaults) -> PersistedWidgetSnapshot {
        let updatedTimestamp = defaults.double(forKey: "widget.updatedAt")
        let hasSleep = defaults.bool(forKey: "widget.hasSleep")
        let hasRestingHR = defaults.bool(forKey: "widget.hasRestingHR")
        let hasHRV = defaults.bool(forKey: "widget.hasHRV")
        let hasDistance = defaults.bool(forKey: "widget.hasDistance")
        let goal = defaults.integer(forKey: "widget.dailyStepGoal")

        let snapshot = PersistedWidgetSnapshot(
            schemaVersion: PersistedWidgetSnapshot.currentSchemaVersion,
            readiness: defaults.integer(forKey: "widget.readiness"),
            headline: defaults.string(forKey: "widget.headline") ?? "",
            moveProgress: defaults.double(forKey: "widget.moveProgress"),
            exerciseProgress: defaults.double(forKey: "widget.exerciseProgress"),
            standProgress: defaults.double(forKey: "widget.standProgress"),
            todaySteps: defaults.integer(forKey: "widget.todaySteps"),
            dailyStepGoal: goal > 0 ? goal : 10_000,
            usesIPhoneMode: defaults.bool(forKey: "widget.usesIPhoneMode"),
            sleepHours: hasSleep ? defaults.double(forKey: "widget.sleepHours") : nil,
            sleepNote: hasSleep ? defaults.string(forKey: "widget.sleepNote") : nil,
            restingHR: hasRestingHR ? defaults.double(forKey: "widget.restingHR") : nil,
            hrvMs: hasHRV ? defaults.double(forKey: "widget.hrvMs") : nil,
            workoutsLast7: defaults.integer(forKey: "widget.workoutsLast7"),
            distanceKm: hasDistance ? defaults.double(forKey: "widget.distanceKm") : nil,
            exerciseMinutesToday: defaults.double(forKey: "widget.exerciseMinutesToday"),
            updatedAt: updatedTimestamp > 0 ? updatedTimestamp : nil
        )

        if snapshot == .empty && snapshot.updatedAt == nil && snapshot.headline.isEmpty && snapshot.readiness == 0 {
            return .empty
        }
        return snapshot
    }
}
