//
//  HealthRefreshTests.swift
//  PulseTrackTests
//

import Foundation
import Testing
@testable import PulseTrack

struct HealthRefreshEligibilityTests {
    @Test func readOnlyRefreshDoesNotRequireSharingAuthorized() {
        #expect(
            HealthRefreshEligibility.canRefresh(
                isHealthDataAvailable: true,
                hasCompletedAuthorizationRequest: true
            )
        )
        #expect(
            !HealthRefreshEligibility.canRefresh(
                isHealthDataAvailable: true,
                hasCompletedAuthorizationRequest: false
            )
        )
        #expect(
            !HealthRefreshEligibility.canRefresh(
                isHealthDataAvailable: false,
                hasCompletedAuthorizationRequest: true
            )
        )
    }
}

struct BackgroundTaskCompletionGateTests {
    @Test func finishIsCalledExactlyOnce() async {
        let counter = CompletionCounter()
        let gate = BackgroundTaskCompletionGate { success in
            counter.record(success)
        }

        gate.finish(success: true)
        gate.finish(success: false)
        gate.finish(success: true)

        #expect(counter.count == 1)
        #expect(counter.lastSuccess == true)
        #expect(gate.hasCompleted)
    }

    @Test func expirationAndSuccessRaceStillCompletesOnce() async {
        let counter = CompletionCounter()
        let gate = BackgroundTaskCompletionGate { success in
            counter.record(success)
        }

        await withTaskGroup(of: Void.self) { group in
            group.addTask { gate.finish(success: false) }
            group.addTask { gate.finish(success: true) }
            group.addTask { gate.finish(success: true) }
        }

        #expect(counter.count == 1)
        #expect(gate.hasCompleted)
    }
}

private final class CompletionCounter: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var count = 0
    private(set) var lastSuccess: Bool?

    func record(_ success: Bool) {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        lastSuccess = success
    }
}

struct ActivitySyncCoordinatorTests {
    @Test func refreshIsSkippedUntilAuthorizationRequestCompletes() async {
        let service = ConfigurableActivityDataService()
        service.seedTodaySteps(1_200)
        let auth = InMemoryHealthAuthorizationStateStore()
        let coordinator = ActivitySyncCoordinator(activityService: service, authorizationState: auth)

        let skipped = await coordinator.requestRefresh(force: true)
        #expect(skipped == nil)
        #expect(service.refreshStarts == 0)

        await coordinator.markAuthorizationRequestCompleted()
        let output = await coordinator.requestRefresh(force: true)
        #expect(output != nil)
        #expect(service.refreshStarts == 1)
        #expect(output?.todaySteps == 1_200)
    }

    @Test func concurrentRefreshesCoalesceToOneHealthKitPass() async {
        let service = ConfigurableActivityDataService()
        service.delayNanoseconds = 80_000_000
        service.seedTodaySteps(4_000)
        let auth = InMemoryHealthAuthorizationStateStore()
        auth.hasCompletedAuthorizationRequest = true
        let coordinator = ActivitySyncCoordinator(activityService: service, authorizationState: auth)

        async let first = coordinator.requestRefresh(force: true)
        async let second = coordinator.requestRefresh(force: true)
        async let third = coordinator.requestRefresh(force: true)
        let results = await [first, second, third]

        #expect(results.allSatisfy { $0 != nil })
        #expect(service.refreshStarts == 1)
    }

    @Test func unforcedRefreshIsThrottled() async {
        let service = ConfigurableActivityDataService()
        service.seedTodaySteps(900)
        let auth = InMemoryHealthAuthorizationStateStore()
        auth.hasCompletedAuthorizationRequest = true
        let coordinator = ActivitySyncCoordinator(activityService: service, authorizationState: auth)
        _ = await coordinator.requestRefresh(force: true)
        let throttled = await coordinator.requestRefresh(force: false)
        #expect(throttled == nil)
        #expect(service.refreshStarts == 1)

        let forced = await coordinator.requestRefresh(force: true)
        #expect(forced != nil)
        #expect(service.refreshStarts == 2)
    }

    @Test func unavailableHealthKitSkipsRefresh() async {
        let service = ConfigurableActivityDataService()
        service.isHealthDataAvailable = false
        let auth = InMemoryHealthAuthorizationStateStore()
        auth.hasCompletedAuthorizationRequest = true
        let coordinator = ActivitySyncCoordinator(activityService: service, authorizationState: auth)

        let output = await coordinator.requestRefresh(force: true)
        #expect(output == nil)
        #expect(service.refreshStarts == 0)
    }
}

struct ActivityRefreshPipelineTests {
    @Test func partialCategoryFailureDoesNotDropOtherMetrics() async {
        let service = ConfigurableActivityDataService()
        service.seedTodaySteps(6_400)
        service.failRecovery = true
        service.failSleep = true
        service.workoutsLast7 = 2

        let output = await ActivityRefreshPipeline.refresh(using: service)
        #expect(output != nil)
        #expect(output?.todaySteps == 6_400)
        #expect(output?.workoutsLast7 == 2)
        #expect(output?.loadWarning != nil)
        #expect(output?.loadWarning?.contains(L10n.string("category.recovery")) == true)
    }

    @Test func emptyHealthKitIsNotTreatedAsTotalFailure() async {
        let service = ConfigurableActivityDataService()
        let output = await ActivityRefreshPipeline.refresh(using: service)
        #expect(output != nil)
        #expect(output?.todaySteps == 0)
        #expect(output?.loadWarning == nil)
        #expect(output?.readiness.usesIPhoneMode == true)
        #expect(output?.readiness.score == nil)
        #expect(output?.readiness.algorithmVersion == 2)
        #expect(output?.readiness.confidence == .unavailable)
    }
}

struct ReadinessEngineV1CharacterizationTests {
    @Test func baseScoreUnchangedWithoutInputs() {
        let result = ReadinessEngine.compute(
            rings: nil,
            recovery: .empty,
            workoutsLast7Days: 0,
            todaySteps: 0
        )
        #expect(result.score == 72)
        #expect(result.usesIPhoneMode)
        #expect(result.headline == L10n.string("readiness.solid"))
    }

    @Test func scoreRemainsClampedToTwelveAndOneHundred() {
        let fullRings = RingProgress(
            move: 1,
            exercise: 1,
            stand: 1,
            activeEnergyKcal: 600,
            activeEnergyGoalKcal: 600,
            exerciseMinutes: 60,
            exerciseGoalMinutes: 60,
            standHours: 12,
            standGoalHours: 12
        )
        let high = ReadinessEngine.compute(
            rings: fullRings,
            recovery: .empty,
            workoutsLast7Days: 20,
            todaySteps: 20_000,
            sleep: SleepSummary(hours: 8, qualityNote: "ok"),
            dailyStepGoal: 10_000
        )
        #expect(high.score == 100)

        let watchRecovery = RecoverySignals(
            restingHRBPM: 90,
            restingHRBaseline: 60,
            hrvSDNNms: 20,
            hrvBaseline: 50,
            heartRateAvailability: .watchBacked
        )
        let low = ReadinessEngine.compute(
            rings: nil,
            recovery: watchRecovery,
            workoutsLast7Days: 0,
            todaySteps: 0
        )
        #expect(low.score >= 12)
        #expect(low.score <= 100)
        #expect(!low.usesIPhoneMode)
    }
}
