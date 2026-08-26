//
//  ActivityRefreshPipeline.swift
//  PulseTrack
//

import Foundation

struct ActivityRefreshOutput {
    var rings: RingProgress?
    var weeklyExercise: [DailyExerciseMinutes]
    var workoutsLast7: Int
    var weeklySteps: [DailyStepCount]
    var weeklyRestingHR: [DailyRestingHR]
    var weeklyHRV: [DailyHRV]
    var stepDataOrigin: StepDataOrigin
    var heartRateAvailability: HeartRateDataAvailability
    var readiness: ReadinessV2Result
    var analytics: DashboardAnalytics
    var todaySteps: Int
    var loadWarning: String?
}

enum ActivityRefreshPipeline {
    static func refresh(using activityService: ActivityDataServicing) async -> ActivityRefreshOutput? {
        guard activityService.isHealthDataAvailable else { return nil }

        var failedCategories: [String] = []

        let r: RingProgress?
        do {
            r = try await activityService.fetchTodayRings()
        } catch {
            failedCategories.append(L10n.string("category.activity_rings"))
            r = nil
        }

        let week = await loadMetric(L10n.string("category.exercise_history"), &failedCategories) {
            try await activityService.fetchExerciseMinutesLast7Days()
        } ?? []
        let recovery = await loadMetric(L10n.string("category.recovery"), &failedCategories) {
            try await activityService.fetchRecoverySignals()
        } ?? .empty
        let wc = await loadMetric(L10n.string("category.workouts"), &failedCategories) {
            try await activityService.workoutCountLast7Days()
        } ?? 0
        let stepsWeek = await loadMetric(L10n.string("category.step_history"), &failedCategories) {
            try await activityService.fetchStepCountsLast7Days()
        } ?? []
        let hrWeek = await loadMetric(L10n.string("category.resting_hr_history"), &failedCategories) {
            try await activityService.fetchRestingHRHistoryLast7Days()
        } ?? []
        let hrvWeek = await loadMetric(L10n.string("category.hrv_history"), &failedCategories) {
            try await activityService.fetchHRVHistoryLast7Days()
        } ?? []
        let sleep = await loadMetric(L10n.string("category.sleep"), &failedCategories) {
            try await activityService.fetchLastNightSleep()
        }
        let breakdown = await loadMetric(L10n.string("category.workout_types"), &failedCategories) {
            try await activityService.fetchWorkoutBreakdownLast7Days()
        } ?? []
        let distanceKm = await loadMetric(L10n.string("category.distance"), &failedCategories) {
            try await activityService.fetchTodayWalkingDistanceKm()
        }
        let readinessHistory = await loadMetric(L10n.string("category.readiness_history"), &failedCategories) {
            try await activityService.fetchReadinessHistoryInputs()
        } ?? .empty

        let todaySteps = stepsTodayFromWeek(stepsWeek)
        let todayExercise = exerciseTodayFromWeek(week)

        let stepDataOrigin: StepDataOrigin
        do {
            let watchToday = try await activityService.appleWatchContributedStepsToday()
            stepDataOrigin = watchToday ? .appleWatchIncluded : .iPhoneLedOnly
        } catch {
            stepDataOrigin = .iPhoneLedOnly
        }

        let dailyStepGoal = StepGoalStore.dailyGoal

        LocalHistoryStore.migrateIfNeeded()

        let v2Inputs = ReadinessInputBuilder.make(
            now: Date(),
            calendar: Calendar.current,
            bundle: readinessHistory
        )
        let result = ReadinessEngineV2.compute(v2Inputs)
        let presentationHeadline = ReadinessPresentation.headline(result)

        if activityService is MockActivityDataService {
            seedMockHistoryIfNeeded()
        }

        let history = LocalHistoryStore.loadAll()
        let analytics = InsightsEngine.build(
            rings: r,
            recovery: recovery,
            weeklySteps: stepsWeek,
            weeklyExercise: week,
            weeklyRestingHR: recovery.isHeartRateReliable ? hrWeek : [],
            weeklyHRV: recovery.isHeartRateReliable ? hrvWeek : [],
            workoutsLast7: wc,
            workoutBreakdown: breakdown,
            todaySteps: todaySteps,
            sleep: sleep ?? nil,
            todayDistanceKm: distanceKm ?? nil,
            history: history
        )

        LocalHistoryStore.saveToday(
            DailySnapshot(
                dayKey: LocalHistoryStore.dayKey(),
                steps: todaySteps,
                exerciseMinutes: todayExercise,
                readiness: result.score,
                algorithmVersion: ReadinessEngineV2.algorithmVersion,
                calculationIdentity: result.calculationIdentity
            )
        )

        WidgetDataStore.saveSnapshot(
            readiness: result.score ?? 0,
            headline: presentationHeadline,
            moveProgress: r?.move ?? 0,
            exerciseProgress: r?.exercise ?? 0,
            standProgress: r?.stand ?? 0,
            todaySteps: todaySteps,
            dailyStepGoal: dailyStepGoal,
            sleepHours: sleep??.hours,
            sleepNote: sleep??.qualityNote,
            restingHR: recovery.isHeartRateReliable ? recovery.restingHRBPM : nil,
            hrvMs: recovery.isHeartRateReliable ? recovery.hrvSDNNms : nil,
            workoutsLast7: wc,
            distanceKm: distanceKm ?? nil,
            exerciseMinutesToday: todayExercise,
            usesIPhoneMode: result.usesIPhoneMode,
            readinessScoreV2: result.score,
            algorithmVersion: result.algorithmVersion,
            confidenceKey: result.confidenceKey,
            hasReadinessScore: result.score != nil
        )

        let loadWarning: String?
        if failedCategories.isEmpty {
            loadWarning = nil
        } else {
            loadWarning = L10n.format("warning.partial_load", failedCategories.joined(separator: ", "))
        }

        return ActivityRefreshOutput(
            rings: r,
            weeklyExercise: week,
            workoutsLast7: wc,
            weeklySteps: stepsWeek,
            weeklyRestingHR: recovery.isHeartRateReliable ? hrWeek : [],
            weeklyHRV: recovery.isHeartRateReliable ? hrvWeek : [],
            stepDataOrigin: stepDataOrigin,
            heartRateAvailability: recovery.heartRateAvailability,
            readiness: result,
            analytics: analytics,
            todaySteps: todaySteps,
            loadWarning: loadWarning
        )
    }

    private static func loadMetric<T>(
        _ label: String,
        _ failedCategories: inout [String],
        _ work: () async throws -> T
    ) async -> T? {
        do {
            return try await work()
        } catch {
            failedCategories.append(label)
            return nil
        }
    }

    private static func stepsTodayFromWeek(_ days: [DailyStepCount]) -> Int {
        let calendar = Calendar.current
        let today = Date()
        guard let match = days.first(where: { calendar.isDate($0.dayStart, inSameDayAs: today) }) else {
            return 0
        }
        return Int(match.steps.rounded())
    }

    private static func exerciseTodayFromWeek(_ days: [DailyExerciseMinutes]) -> Double {
        let calendar = Calendar.current
        let today = Date()
        return days.first(where: { calendar.isDate($0.dayStart, inSameDayAs: today) })?.minutes ?? 0
    }

    private static func seedMockHistoryIfNeeded() {
        let calendar = Calendar.current
        guard let day1 = calendar.date(byAdding: .day, value: -3, to: Date()) else { return }
        let samples = [
            DailySnapshot(dayKey: LocalHistoryStore.dayKey(for: day1), steps: 7_800, exerciseMinutes: 32, readiness: 74, algorithmVersion: 2, calculationIdentity: "mock-3"),
            DailySnapshot(dayKey: LocalHistoryStore.dayKey(for: calendar.date(byAdding: .day, value: -2, to: Date()) ?? day1), steps: 8_400, exerciseMinutes: 28, readiness: 79, algorithmVersion: 2, calculationIdentity: "mock-2"),
            DailySnapshot(dayKey: LocalHistoryStore.dayKey(for: calendar.date(byAdding: .day, value: -1, to: Date()) ?? day1), steps: 9_100, exerciseMinutes: 41, readiness: 85, algorithmVersion: 2, calculationIdentity: "mock-1"),
        ]
        for sample in samples {
            LocalHistoryStore.saveToday(sample)
        }
    }
}
