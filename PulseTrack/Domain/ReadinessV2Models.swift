//
//  ReadinessV2Models.swift
//  PulseTrack
//
//  Foundation-only V2 readiness domain. Not a medical score or clinical model.
//

import Foundation

enum ReadinessAlgorithmVersion: Int, Equatable, Sendable {
    case v1 = 1
    case v2 = 2
}

enum ReadinessFactorID: String, Equatable, Sendable, CaseIterable {
    case sleep
    case hrv
    case restingHR
    case recentLoad
}

enum ReadinessFactorAvailability: Equatable, Sendable {
    case available
    case missing
    case stale
    case insufficientBaseline
    case invalidValue
    case notWatchBacked
    case belowCoverage
    case insufficientRecoveryEvidence

    var isAvailable: Bool { self == .available }
}

enum ReadinessFactorDirection: Equatable, Sendable {
    case positive
    case neutral
    case attention
    case unavailable
}

enum ReadinessConfidence: String, Equatable, Sendable {
    case high
    case medium
    case low
    case unavailable
}

enum ReadinessTier: String, Equatable, Sendable {
    case high
    case good
    case balanced
    case recovery
    case unavailable
}

struct SleepNight: Equatable, Sendable {
    let start: Date
    let end: Date
    let asleepHours: Double
}

struct ReadinessHistoryBundle: Equatable, Sendable {
    var sleepNights: [SleepNight]
    var hrvSamples: [HRVSample]
    var dailyHRV: [DailyHRV]
    var dailyRHR: [DailyRestingHR]
    var dailySteps: [DailyStepCount]
    var dailyExercise: [DailyExerciseMinutes]
    var containsWatchHeartSamples: Bool

    static let empty = ReadinessHistoryBundle(
        sleepNights: [],
        hrvSamples: [],
        dailyHRV: [],
        dailyRHR: [],
        dailySteps: [],
        dailyExercise: [],
        containsWatchHeartSamples: false
    )
}

struct ReadinessV2Inputs: Equatable, Sendable {
    var now: Date
    var calendar: Calendar
    var sleepHours: Double?
    var sleepStart: Date?
    var sleepEnd: Date?
    var sleepBaselineHours: Double?
    var sleepBaselineNightCount: Int
    var hrvCurrentMs: Double?
    var hrvCurrentAsOf: Date?
    var hrvSourceDay: Date?
    var hrvBaselineMs: Double?
    var hrvBaselineDayCount: Int
    var rhrCurrentBpm: Double?
    var rhrCurrentAsOf: Date?
    var rhrSourceDay: Date?
    var rhrBaselineBpm: Double?
    var rhrBaselineDayCount: Int
    var acuteLoad: Double?
    var baselineLoad: Double?
    var acuteDayCount: Int
    var baselineDayCount: Int
    var containsWatchHeartSamples: Bool

    var evaluationDate: Date { calendar.startOfDay(for: now) }

    static func empty(now: Date = Date(), calendar: Calendar = .current) -> ReadinessV2Inputs {
        ReadinessV2Inputs(
            now: now,
            calendar: calendar,
            sleepHours: nil,
            sleepStart: nil,
            sleepEnd: nil,
            sleepBaselineHours: nil,
            sleepBaselineNightCount: 0,
            hrvCurrentMs: nil,
            hrvCurrentAsOf: nil,
            hrvSourceDay: nil,
            hrvBaselineMs: nil,
            hrvBaselineDayCount: 0,
            rhrCurrentBpm: nil,
            rhrCurrentAsOf: nil,
            rhrSourceDay: nil,
            rhrBaselineBpm: nil,
            rhrBaselineDayCount: 0,
            acuteLoad: nil,
            baselineLoad: nil,
            acuteDayCount: 0,
            baselineDayCount: 0,
            containsWatchHeartSamples: false
        )
    }
}

struct ReadinessFactorV2: Equatable, Sendable, Identifiable {
    var id: ReadinessFactorID { factorID }
    let factorID: ReadinessFactorID
    let score: Double?
    let intendedWeight: Double
    let effectiveWeight: Double
    let availability: ReadinessFactorAvailability
    let currentValue: Double?
    let baselineValue: Double?
    let direction: ReadinessFactorDirection
    let explanationKey: String
    let unitKey: String

    var contribution: Double {
        guard let score, availability.isAvailable else { return 0 }
        return score * effectiveWeight
    }
}

struct ReadinessV2Result: Equatable, Sendable {
    let score: Int?
    let tier: ReadinessTier
    let confidence: ReadinessConfidence
    let coverage: Double
    let algorithmVersion: Int
    let calculatedAt: Date
    let evaluationDate: Date
    let factors: [ReadinessFactorV2]
    let headlineKey: String
    let detailKey: String
    let confidenceKey: String
    let usesWatchHeartMetrics: Bool
    let calculationIdentity: String
    let scoreAvailability: ReadinessFactorAvailability

    var usesIPhoneMode: Bool { !usesWatchHeartMetrics }
}

enum ReadinessV2Thresholds {
    // Product heuristics — not clinically validated boundaries.
    static let sleepAbsolutePoints: [(Double, Double)] = [
        (4, 10), (5, 40), (6, 70), (7, 90), (7.5, 100), (9, 100),
    ]
    static let sleepPersonalPoints: [(Double, Double)] = [
        (0.70, 35), (0.80, 60), (0.90, 80), (1.00, 100),
    ]
    static let hrvPoints: [(Double, Double)] = [
        (0.60, 5), (0.70, 25), (0.80, 50), (0.90, 75), (1.00, 90), (1.10, 100),
    ]
    static let rhrPoints: [(Double, Double)] = [
        (0.96, 100), (1.00, 90), (1.04, 75), (1.08, 50), (1.12, 25), (1.16, 5),
    ]
    static let loadPoints: [(Double, Double)] = [
        (1.20, 100), (1.40, 85), (1.70, 65), (2.00, 40),
    ]

    static let hrvFreshness: TimeInterval = 36 * 3600
    static let rhrFreshness: TimeInterval = 48 * 3600
    static let minimumHeartBaselineDays = 7
    static let minimumLoadAcuteDays = 5
    static let minimumLoadBaselineDays = 14
    static let hrvValidRange: ClosedRange<Double> = 1...400
    static let rhrValidRange: ClosedRange<Double> = 20...220

    static let watchSleepWeight = 0.35
    static let watchHRVWeight = 0.30
    static let watchRHRWeight = 0.20
    static let watchLoadWeight = 0.15
    static let iPhoneSleepWeight = 0.70
    static let iPhoneLoadWeight = 0.30

    static let highCoverage = 0.80
    static let mediumCoverage = 0.50
    static let lowCoverage = 0.25
    /// Primary recovery evidence required before a numeric score. Load is excluded.
    static let minimumPrimaryRecoveryCoverage = 0.35
    /// Load ratios at or below this do not reduce readiness.
    static let loadUsualMaxRatio = 1.20
}

enum ReadinessHistoryPolicy {
    /// V1 and V2 scores are not comparable trend inputs.
    static func readinessComparableSnapshots(_ history: [DailySnapshot]) -> [DailySnapshot] {
        history.filter { $0.algorithmVersion >= ReadinessAlgorithmVersion.v2.rawValue }
    }
}
