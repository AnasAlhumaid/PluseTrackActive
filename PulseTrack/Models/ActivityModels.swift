//
//  ActivityModels.swift
//  PulseTrack
//

import Foundation

struct DailyExerciseMinutes: Identifiable, Equatable {
    let dayStart: Date
    let minutes: Double
    var id: Date { dayStart }
}

struct DailyStepCount: Identifiable, Equatable {
    let dayStart: Date
    let steps: Double
    var id: Date { dayStart }
}

struct DailyRestingHR: Identifiable, Equatable {
    let dayStart: Date
    let bpm: Double
    let asOf: Date
    var id: Date { dayStart }

    init(dayStart: Date, bpm: Double, asOf: Date? = nil) {
        self.dayStart = dayStart
        self.bpm = bpm
        self.asOf = asOf ?? dayStart
    }
}

struct DailyHRV: Identifiable, Equatable {
    let dayStart: Date
    let ms: Double
    let asOf: Date
    var id: Date { dayStart }

    init(dayStart: Date, ms: Double, asOf: Date? = nil) {
        self.dayStart = dayStart
        self.ms = ms
        self.asOf = asOf ?? dayStart
    }
}

enum StepDataOrigin: Equatable {
    case appleWatchIncluded
    case iPhoneLedOnly
}

/// Whether resting HR / HRV are trustworthy for display and readiness.
enum HeartRateDataAvailability: Equatable, Sendable {
    /// No resting HR or HRV samples in Health.
    case none
    /// Apple Watch contributed heart data in the last 7 days.
    case watchBacked
    /// Samples exist but not from Apple Watch recently (iPhone-only or stale data).
    case unreliable
}

struct RingProgress: Sendable, Equatable {
    let move: Double
    let exercise: Double
    let stand: Double
    let activeEnergyKcal: Double
    let activeEnergyGoalKcal: Double
    let exerciseMinutes: Double
    let exerciseGoalMinutes: Double
    let standHours: Double
    let standGoalHours: Double
}

struct RecoverySignals: Sendable, Equatable {
    let restingHRBPM: Double?
    let restingHRBaseline: Double?
    let hrvSDNNms: Double?
    let hrvBaseline: Double?
    let heartRateAvailability: HeartRateDataAvailability

    var isHeartRateReliable: Bool { heartRateAvailability == .watchBacked }

    static let empty = RecoverySignals(
        restingHRBPM: nil,
        restingHRBaseline: nil,
        hrvSDNNms: nil,
        hrvBaseline: nil,
        heartRateAvailability: .none
    )
}

struct ReadinessResult: Equatable {
    let score: Int
    let headline: String
    let detail: String
    let factors: [ReadinessFactor]
    let usesIPhoneMode: Bool
    let sleepRecoveryNote: String?
}

enum ReadinessFactorTone: Equatable {
    case positive
    case neutral
    case negative
}

struct ReadinessFactor: Equatable, Identifiable {
    let id: String
    let label: String
    let tone: ReadinessFactorTone
}

struct SleepSummary: Equatable {
    let hours: Double
    let qualityNote: String
    let start: Date?
    let end: Date?

    init(hours: Double, qualityNote: String, start: Date? = nil, end: Date? = nil) {
        self.hours = hours
        self.qualityNote = qualityNote
        self.start = start
        self.end = end
    }
}

struct WorkoutTypeCount: Identifiable, Equatable {
    let name: String
    let count: Int
    var id: String { name }
}

struct RingForecast: Equatable {
    let moveProjectedPercent: Int
    let exerciseProjectedPercent: Int
}

struct PersonalBaselines: Equatable {
    let avgSteps7d: Int
    let avgExerciseMin7d: Int
    let medianRestingHR: Int?
    let medianHRVms: Int?
}

struct BestWorstHighlights: Equatable {
    let bestStepDay: String
    let bestStepValue: Int
    let lowestHRDay: String?
    let lowestHRValue: Int?
}

struct ActivityStreaks: Equatable {
    let stepGoalDays: Int
    let stepGoalTarget: Int
    let workoutDays: Int
}

struct DashboardAnalytics: Equatable {
    let insightLines: [String]
    let weeklyLoadScore: Int
    let weeklyLoadCaption: String
    let ringForecast: RingForecast?
    let sleep: SleepSummary?
    let baselines: PersonalBaselines?
    let bestWorst: BestWorstHighlights?
    let streaks: ActivityStreaks?
    let recoveryBalance: String?
    let workoutBreakdown: [WorkoutTypeCount]
    let todayDistanceKm: Double?

    static let empty = DashboardAnalytics(
        insightLines: [],
        weeklyLoadScore: 0,
        weeklyLoadCaption: "—",
        ringForecast: nil,
        sleep: nil,
        baselines: nil,
        bestWorst: nil,
        streaks: nil,
        recoveryBalance: nil,
        workoutBreakdown: [],
        todayDistanceKm: nil
    )
}

struct DailySnapshot: Codable, Equatable {
    let dayKey: String
    let steps: Int
    let exerciseMinutes: Double
    /// Nil when V2 confidence is unavailable. Legacy V1 entries always have a score.
    let readiness: Int?
    /// Missing in stored V1 JSON; decode defaults to 1.
    let algorithmVersion: Int
    let calculationIdentity: String?

    init(
        dayKey: String,
        steps: Int,
        exerciseMinutes: Double,
        readiness: Int?,
        algorithmVersion: Int = 1,
        calculationIdentity: String? = nil
    ) {
        self.dayKey = dayKey
        self.steps = steps
        self.exerciseMinutes = exerciseMinutes
        self.readiness = readiness
        self.algorithmVersion = algorithmVersion
        self.calculationIdentity = calculationIdentity
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        dayKey = try container.decode(String.self, forKey: .dayKey)
        steps = try container.decode(Int.self, forKey: .steps)
        exerciseMinutes = try container.decode(Double.self, forKey: .exerciseMinutes)
        readiness = try container.decodeIfPresent(Int.self, forKey: .readiness)
        algorithmVersion = try container.decodeIfPresent(Int.self, forKey: .algorithmVersion) ?? 1
        calculationIdentity = try container.decodeIfPresent(String.self, forKey: .calculationIdentity)
    }
}
