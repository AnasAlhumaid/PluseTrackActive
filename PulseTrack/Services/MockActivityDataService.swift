//
//  MockActivityDataService.swift
//  PulseTrack
//
//  Realistic sample data for App Store screenshots and SwiftUI previews.
//  Enable with launch argument: -ScreenshotMode
//

import Foundation

enum ScreenshotMode {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-ScreenshotMode")
            || ProcessInfo.processInfo.arguments.contains("-ExportScreenshots")
    }
}

/// Run the app to auto-save 3 PNGs with dummy data (see `ScreenshotExportRunnerView`).
enum ScreenshotExportMode {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-ExportScreenshots")
    }
}

final class MockActivityDataService: ActivityDataServicing {
    var isLiveHealthKit: Bool { false }
    var isHealthDataAvailable: Bool { true }
    var scenario: MockReadinessScenario

    init(scenario: MockReadinessScenario = .fromLaunchArguments) {
        self.scenario = scenario
    }

    func requestAuthorization() async throws {}

    func fetchTodayRings() async throws -> RingProgress? {
        RingProgress(
            move: 0.78,
            exercise: 0.62,
            stand: 0.91,
            activeEnergyKcal: 468,
            activeEnergyGoalKcal: 600,
            exerciseMinutes: 37,
            exerciseGoalMinutes: 60,
            standHours: 10,
            standGoalHours: 12
        )
    }

    func fetchExerciseMinutesLast7Days() async throws -> [DailyExerciseMinutes] {
        let values: [Double] = [22, 35, 41, 28, 45, 38, 37]
        return zip(dayStarts(), values).map { DailyExerciseMinutes(dayStart: $0, minutes: $1) }
    }

    func fetchRecoverySignals() async throws -> RecoverySignals {
        switch scenario {
        case .watchHighConfidence:
            return RecoverySignals(
                restingHRBPM: 56,
                restingHRBaseline: 58,
                hrvSDNNms: 55,
                hrvBaseline: 50,
                heartRateAvailability: .watchBacked
            )
        case .iPhoneHighConfidence, .missingData, .iPhoneLoadOnly:
            return .empty
        }
    }

    func workoutCountLast7Days() async throws -> Int { 4 }

    func fetchStepCountsLast7Days() async throws -> [DailyStepCount] {
        let values: [Double]
        switch scenario {
        case .iPhoneLoadOnly:
            values = [6_420, 8_150, 9_280, 7_640, 10_120, 8_890, 1_400]
        case .watchHighConfidence, .iPhoneHighConfidence, .missingData:
            values = [6_420, 8_150, 9_280, 7_640, 10_120, 8_890, 9_842]
        }
        return zip(dayStarts(), values).map { DailyStepCount(dayStart: $0, steps: $1) }
    }

    func fetchRestingHRHistoryLast7Days() async throws -> [DailyRestingHR] {
        let values: [Double] = [62, 61, 63, 60, 62, 59, 58]
        return zip(dayStarts(), values).map { DailyRestingHR(dayStart: $0, bpm: $1) }
    }

    func fetchHRVHistoryLast7Days() async throws -> [DailyHRV] {
        let values: [Double] = [44, 48, 46, 52, 50, 54, 56]
        return zip(dayStarts(), values).map { DailyHRV(dayStart: $0, ms: $1) }
    }

    func fetchLastNightSleep() async throws -> SleepSummary? {
        MockReadinessData.sleepSummary(scenario: scenario)
    }

    func fetchWorkoutBreakdownLast7Days() async throws -> [WorkoutTypeCount] {
        [
            WorkoutTypeCount(name: L10n.string("workout.run"), count: 2),
            WorkoutTypeCount(name: L10n.string("workout.strength"), count: 1),
            WorkoutTypeCount(name: L10n.string("workout.walk"), count: 1),
        ]
    }

    func fetchTodayWalkingDistanceKm() async throws -> Double? { 5.8 }

    func appleWatchContributedStepsToday() async throws -> Bool {
        scenario == .watchHighConfidence
    }

    func fetchReadinessHistoryInputs() async throws -> ReadinessHistoryBundle {
        MockReadinessData.bundle(scenario: scenario)
    }

    private func dayStarts() -> [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
    }
}
