//
//  PersistedWidgetSnapshot.swift
//  PulseTrack
//

import Foundation

/// Single App Group payload shared by the app and widget extension.
/// Encoded as one JSON blob so a save is atomic per UserDefaults key.
struct PersistedWidgetSnapshot: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 2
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
    var readinessScoreV2: Int?
    var algorithmVersion: Int?
    var confidenceKey: String?
    var hasReadinessScore: Bool?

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
        updatedAt: nil,
        readinessScoreV2: nil,
        algorithmVersion: nil,
        confidenceKey: nil,
        hasReadinessScore: nil
    )

    var updatedDate: Date? {
        guard let updatedAt, updatedAt > 0 else { return nil }
        return Date(timeIntervalSince1970: updatedAt)
    }

    var isStalePlaceholder: Bool {
        updatedAt == nil
    }

    var displayedReadinessText: String {
        if let score = displayedReadinessScore {
            return "\(score)"
        }
        if (algorithmVersion ?? 1) >= 2 {
            return "--"
        }
        return "\(readiness)"
    }

    var displayedReadinessScore: Int? {
        if (algorithmVersion ?? 1) >= 2 {
            if hasReadinessScore == false { return nil }
            if let readinessScoreV2 { return readinessScoreV2 }
            if hasReadinessScore == true { return readiness }
            return nil
        }
        return readiness
    }

    var displayedConfidenceKey: String? {
        guard (algorithmVersion ?? 1) >= 2 else { return nil }
        return confidenceKey
    }

    init(
        schemaVersion: Int,
        readiness: Int,
        headline: String,
        moveProgress: Double,
        exerciseProgress: Double,
        standProgress: Double,
        todaySteps: Int,
        dailyStepGoal: Int,
        usesIPhoneMode: Bool,
        sleepHours: Double?,
        sleepNote: String?,
        restingHR: Double?,
        hrvMs: Double?,
        workoutsLast7: Int,
        distanceKm: Double?,
        exerciseMinutesToday: Double,
        updatedAt: TimeInterval?,
        readinessScoreV2: Int? = nil,
        algorithmVersion: Int? = nil,
        confidenceKey: String? = nil,
        hasReadinessScore: Bool? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.readiness = readiness
        self.headline = headline
        self.moveProgress = moveProgress
        self.exerciseProgress = exerciseProgress
        self.standProgress = standProgress
        self.todaySteps = todaySteps
        self.dailyStepGoal = dailyStepGoal
        self.usesIPhoneMode = usesIPhoneMode
        self.sleepHours = sleepHours
        self.sleepNote = sleepNote
        self.restingHR = restingHR
        self.hrvMs = hrvMs
        self.workoutsLast7 = workoutsLast7
        self.distanceKm = distanceKm
        self.exerciseMinutesToday = exerciseMinutesToday
        self.updatedAt = updatedAt
        self.readinessScoreV2 = readinessScoreV2
        self.algorithmVersion = algorithmVersion
        self.confidenceKey = confidenceKey
        self.hasReadinessScore = hasReadinessScore
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        readiness = try container.decodeIfPresent(Int.self, forKey: .readiness) ?? 0
        headline = try container.decodeIfPresent(String.self, forKey: .headline) ?? ""
        moveProgress = try container.decodeIfPresent(Double.self, forKey: .moveProgress) ?? 0
        exerciseProgress = try container.decodeIfPresent(Double.self, forKey: .exerciseProgress) ?? 0
        standProgress = try container.decodeIfPresent(Double.self, forKey: .standProgress) ?? 0
        todaySteps = try container.decodeIfPresent(Int.self, forKey: .todaySteps) ?? 0
        dailyStepGoal = try container.decodeIfPresent(Int.self, forKey: .dailyStepGoal) ?? 10_000
        usesIPhoneMode = try container.decodeIfPresent(Bool.self, forKey: .usesIPhoneMode) ?? false
        sleepHours = try container.decodeIfPresent(Double.self, forKey: .sleepHours)
        sleepNote = try container.decodeIfPresent(String.self, forKey: .sleepNote)
        restingHR = try container.decodeIfPresent(Double.self, forKey: .restingHR)
        hrvMs = try container.decodeIfPresent(Double.self, forKey: .hrvMs)
        workoutsLast7 = try container.decodeIfPresent(Int.self, forKey: .workoutsLast7) ?? 0
        distanceKm = try container.decodeIfPresent(Double.self, forKey: .distanceKm)
        exerciseMinutesToday = try container.decodeIfPresent(Double.self, forKey: .exerciseMinutesToday) ?? 0
        updatedAt = try container.decodeIfPresent(TimeInterval.self, forKey: .updatedAt)
        readinessScoreV2 = try container.decodeIfPresent(Int.self, forKey: .readinessScoreV2)
        algorithmVersion = try container.decodeIfPresent(Int.self, forKey: .algorithmVersion)
        confidenceKey = try container.decodeIfPresent(String.self, forKey: .confidenceKey)
        hasReadinessScore = try container.decodeIfPresent(Bool.self, forKey: .hasReadinessScore)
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
            schemaVersion: 1,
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
