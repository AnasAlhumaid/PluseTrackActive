//
//  ActivityDataServicing.swift
//  PulseTrack
//

import Foundation

/// Abstraction over HealthKit / activity data for MVVM and testing.
protocol ActivityDataServicing: AnyObject {
    var isHealthDataAvailable: Bool { get }
    /// True only for the live HealthKit service. Mocks skip observers and the shared coordinator path.
    var isLiveHealthKit: Bool { get }

    func requestAuthorization() async throws
    func fetchTodayRings() async throws -> RingProgress?
    func fetchExerciseMinutesLast7Days() async throws -> [DailyExerciseMinutes]
    func fetchRecoverySignals() async throws -> RecoverySignals
    func workoutCountLast7Days() async throws -> Int

    func fetchStepCountsLast7Days() async throws -> [DailyStepCount]
    func fetchRestingHRHistoryLast7Days() async throws -> [DailyRestingHR]
    func fetchHRVHistoryLast7Days() async throws -> [DailyHRV]
    func fetchLastNightSleep() async throws -> SleepSummary?
    func fetchWorkoutBreakdownLast7Days() async throws -> [WorkoutTypeCount]
    func fetchTodayWalkingDistanceKm() async throws -> Double?

    /// `true` if any step sample **today** is attributed to Apple Watch (source/device).
    func appleWatchContributedStepsToday() async throws -> Bool

    /// Completed-day history for V2 readiness. Must not require today's rings or workouts.
    func fetchReadinessHistoryInputs() async throws -> ReadinessHistoryBundle
}
