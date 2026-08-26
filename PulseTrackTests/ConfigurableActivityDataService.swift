//
//  ConfigurableActivityDataService.swift
//  PulseTrackTests
//

import Foundation
@testable import PulseTrack

enum TestActivityError: Error {
    case categoryFailed
}

final class InMemoryHealthAuthorizationStateStore: HealthAuthorizationStateStoring, @unchecked Sendable {
    var hasCompletedAuthorizationRequest = false
}

final class ConfigurableActivityDataService: ActivityDataServicing, @unchecked Sendable {
    var isHealthDataAvailable = true
    var isLiveHealthKit = false
    var authorizationError: Error?
    var delayNanoseconds: UInt64 = 0
    private(set) var refreshStarts = 0

    var failRings = false
    var failExercise = false
    var failRecovery = false
    var failWorkouts = false
    var failSteps = false
    var failRestingHR = false
    var failHRV = false
    var failSleep = false
    var failWorkoutTypes = false
    var failDistance = false
    var failReadinessHistory = false

    var rings: RingProgress?
    var weeklyExercise: [DailyExerciseMinutes] = []
    var recovery = RecoverySignals.empty
    var workoutsLast7 = 0
    var weeklySteps: [DailyStepCount] = []
    var weeklyRestingHR: [DailyRestingHR] = []
    var weeklyHRV: [DailyHRV] = []
    var sleep: SleepSummary?
    var workoutBreakdown: [WorkoutTypeCount] = []
    var distanceKm: Double?
    var watchStepsToday = false
    var readinessHistory = ReadinessHistoryBundle.empty

    func requestAuthorization() async throws {
        if let authorizationError { throw authorizationError }
    }

    func fetchTodayRings() async throws -> RingProgress? {
        await noteRefreshStart()
        if failRings { throw TestActivityError.categoryFailed }
        return rings
    }

    func fetchExerciseMinutesLast7Days() async throws -> [DailyExerciseMinutes] {
        if failExercise { throw TestActivityError.categoryFailed }
        return weeklyExercise
    }

    func fetchRecoverySignals() async throws -> RecoverySignals {
        if failRecovery { throw TestActivityError.categoryFailed }
        return recovery
    }

    func workoutCountLast7Days() async throws -> Int {
        if failWorkouts { throw TestActivityError.categoryFailed }
        return workoutsLast7
    }

    func fetchStepCountsLast7Days() async throws -> [DailyStepCount] {
        if failSteps { throw TestActivityError.categoryFailed }
        return weeklySteps
    }

    func fetchRestingHRHistoryLast7Days() async throws -> [DailyRestingHR] {
        if failRestingHR { throw TestActivityError.categoryFailed }
        return weeklyRestingHR
    }

    func fetchHRVHistoryLast7Days() async throws -> [DailyHRV] {
        if failHRV { throw TestActivityError.categoryFailed }
        return weeklyHRV
    }

    func fetchLastNightSleep() async throws -> SleepSummary? {
        if failSleep { throw TestActivityError.categoryFailed }
        return sleep
    }

    func fetchWorkoutBreakdownLast7Days() async throws -> [WorkoutTypeCount] {
        if failWorkoutTypes { throw TestActivityError.categoryFailed }
        return workoutBreakdown
    }

    func fetchTodayWalkingDistanceKm() async throws -> Double? {
        if failDistance { throw TestActivityError.categoryFailed }
        return distanceKm
    }

    func appleWatchContributedStepsToday() async throws -> Bool {
        watchStepsToday
    }

    func fetchReadinessHistoryInputs() async throws -> ReadinessHistoryBundle {
        if failReadinessHistory { throw TestActivityError.categoryFailed }
        return readinessHistory
    }

    func seedTodaySteps(_ steps: Double) {
        weeklySteps = [DailyStepCount(dayStart: Calendar.current.startOfDay(for: Date()), steps: steps)]
    }

    private func noteRefreshStart() async {
        refreshStarts += 1
        if delayNanoseconds > 0 {
            try? await Task.sleep(nanoseconds: delayNanoseconds)
        }
    }
}
