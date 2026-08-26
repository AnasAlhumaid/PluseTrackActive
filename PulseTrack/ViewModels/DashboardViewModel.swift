//
//  DashboardViewModel.swift
//  PulseTrack
//

import Combine
import Foundation

enum DashboardLoadError: Equatable {
    case healthUnavailable
    case authorizationFailed
}

@MainActor
final class DashboardViewModel: ObservableObject {
    @Published private(set) var loadError: DashboardLoadError?
    @Published private(set) var isLoading = true
    @Published private(set) var showNoSamplesHint = false
    @Published private(set) var loadWarning: String?
    @Published private(set) var readinessScore: Int?
    @Published private(set) var readinessHeadline: String = "—"
    @Published private(set) var readinessDetail: String = ""
    @Published private(set) var readinessFactors: [ReadinessFactor] = []
    @Published private(set) var readinessV2: ReadinessV2Result?
    @Published private(set) var readinessConfidenceLabel: String = ""
    @Published private(set) var usesIPhoneExperience = false
    @Published private(set) var sleepRecoveryNote: String?
    @Published private(set) var dailyStepGoal: Int = StepGoalStore.dailyGoal
    @Published private(set) var rings: RingProgress?
    @Published private(set) var weeklyExercise: [DailyExerciseMinutes] = []
    @Published private(set) var workoutsLast7: Int = 0
    @Published private(set) var todaySteps: Int = 0
    @Published private(set) var weeklySteps: [DailyStepCount] = []
    @Published private(set) var weeklyRestingHR: [DailyRestingHR] = []
    @Published private(set) var weeklyHRV: [DailyHRV] = []
    @Published private(set) var stepDataOrigin: StepDataOrigin = .iPhoneLedOnly
    @Published private(set) var heartRateAvailability: HeartRateDataAvailability = .none
    @Published private(set) var analytics: DashboardAnalytics = .empty
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastUpdatedAt: Date?

    private let activityService: ActivityDataServicing
    private let authorizationState: HealthAuthorizationStateStoring
    private var hasLoadedOnce = false

    var stepGoalProgress: Double {
        guard dailyStepGoal > 0 else { return 0 }
        return min(Double(todaySteps) / Double(dailyStepGoal), 1.0)
    }

    var stepsRemaining: Int {
        max(dailyStepGoal - todaySteps, 0)
    }

    var hasAnyDisplayedData: Bool {
        todaySteps > 0
            || hasMeaningfulRingData
            || analytics.sleep != nil
            || workoutsLast7 > 0
            || weeklySteps.contains { $0.steps > 0 }
            || weeklyExercise.contains { $0.minutes > 0 }
    }

    /// Rings with real progress from Health (often empty on iPhone-only setups).
    var hasMeaningfulRingData: Bool {
        guard let rings else { return false }
        let hasGoals = rings.activeEnergyGoalKcal > 0
            || rings.exerciseGoalMinutes > 0
            || rings.standGoalHours > 0
        guard hasGoals else { return false }
        return rings.move > 0.01 || rings.exercise > 0.01 || rings.stand > 0.01
    }

    init(
        activityService: ActivityDataServicing,
        authorizationState: HealthAuthorizationStateStoring = UserDefaultsHealthAuthorizationStateStore.shared
    ) {
        self.activityService = activityService
        self.authorizationState = authorizationState
        lastUpdatedAt = WidgetDataStore.lastUpdatedAt
    }

    func load(showLoadingUI: Bool = true) async {
        isRefreshing = true
        if showLoadingUI || !hasLoadedOnce {
            isLoading = true
        }
        loadError = nil
        loadWarning = nil
        showNoSamplesHint = false
        defer {
            isLoading = false
            isRefreshing = false
            hasLoadedOnce = true
        }

        guard activityService.isHealthDataAvailable else {
            loadError = .healthUnavailable
            return
        }

        do {
            try await activityService.requestAuthorization()
            if activityService.isLiveHealthKit {
                authorizationState.hasCompletedAuthorizationRequest = true
                await ActivitySyncCoordinator.shared.markAuthorizationRequestCompleted()
                await ActivitySyncCoordinator.shared.startHealthKitObservers()
            }
        } catch ActivityServiceError.healthKitNotAvailable {
            loadError = .healthUnavailable
            return
        } catch {
            loadError = .authorizationFailed
            return
        }

        dailyStepGoal = StepGoalStore.dailyGoal

        if activityService.isLiveHealthKit {
            if let output = await ActivitySyncCoordinator.shared.requestRefresh(force: true) {
                apply(output)
                return
            }
        }

        guard let output = await ActivityRefreshPipeline.refresh(using: activityService) else { return }
        apply(output)
    }

    func refreshIfStale() async {
        await ActivitySyncCoordinator.shared.requestRefresh(force: false)
    }

    func setDailyStepGoal(_ goal: Int) {
        StepGoalStore.dailyGoal = goal
        dailyStepGoal = StepGoalStore.dailyGoal
        Task { await load(showLoadingUI: false) }
    }

    func apply(_ output: ActivityRefreshOutput) {
        rings = output.rings
        weeklyExercise = output.weeklyExercise
        workoutsLast7 = output.workoutsLast7
        weeklySteps = output.weeklySteps
        weeklyRestingHR = output.weeklyRestingHR
        weeklyHRV = output.weeklyHRV
        stepDataOrigin = output.stepDataOrigin
        heartRateAvailability = output.heartRateAvailability
        todaySteps = output.todaySteps
        analytics = output.analytics
        loadWarning = output.loadWarning
        dailyStepGoal = StepGoalStore.dailyGoal
        applyReadiness(output.readiness)
        lastUpdatedAt = WidgetDataStore.lastUpdatedAt ?? Date()
        showNoSamplesHint = output.loadWarning == nil && !hasAnyDisplayedData
        loadError = nil
    }

    private func applyReadiness(_ result: ReadinessV2Result) {
        readinessV2 = result
        readinessScore = result.score
        readinessHeadline = ReadinessPresentation.headline(result)
        readinessDetail = ReadinessPresentation.detail(result)
        readinessConfidenceLabel = ReadinessPresentation.confidenceLabel(result)
        readinessFactors = []
        usesIPhoneExperience = result.usesIPhoneMode || outputHeartIsUnreliable(heartRateAvailability)
        sleepRecoveryNote = result.usesIPhoneMode ? analytics.sleep.map { ReadinessEngine.sleepRecoveryGuidance(sleep: $0) } : nil
    }

    private func outputHeartIsUnreliable(_ availability: HeartRateDataAvailability) -> Bool {
        availability != .watchBacked
    }
}
