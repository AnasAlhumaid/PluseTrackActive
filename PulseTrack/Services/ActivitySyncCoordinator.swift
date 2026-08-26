//
//  ActivitySyncCoordinator.swift
//  PulseTrack
//

import Foundation

/// Coalesces HealthKit / background refresh and pushes results to the dashboard + widget.
actor ActivitySyncCoordinator {
    static let shared = ActivitySyncCoordinator()

    private var activityService: ActivityDataServicing
    private let authorizationState: HealthAuthorizationStateStoring
    private var lastRefreshAt: Date?
    private var inFlight: Task<ActivityRefreshOutput?, Never>?
    var minimumInterval: TimeInterval = 45
    private var uiApplyHandler: (@MainActor (ActivityRefreshOutput) -> Void)?

    init(
        activityService: ActivityDataServicing = HealthKitActivityService(),
        authorizationState: HealthAuthorizationStateStoring = UserDefaultsHealthAuthorizationStateStore.shared
    ) {
        self.activityService = activityService
        self.authorizationState = authorizationState
    }

    func setActivityService(_ service: ActivityDataServicing) {
        activityService = service
    }

    func setUIApplyHandler(_ handler: @escaping @MainActor (ActivityRefreshOutput) -> Void) {
        uiApplyHandler = handler
    }

    func markAuthorizationRequestCompleted() {
        authorizationState.hasCompletedAuthorizationRequest = true
    }

    func requestRefresh(force: Bool = false) async -> ActivityRefreshOutput? {
        // Do not use HKAuthorizationStatus.sharingAuthorized here. That flag is
        // write/share status; PulseTrack is read-only and Apple does not expose
        // per-type read grants.
        guard HealthRefreshEligibility.canRefresh(
            isHealthDataAvailable: activityService.isHealthDataAvailable,
            hasCompletedAuthorizationRequest: authorizationState.hasCompletedAuthorizationRequest
        ) else {
            return nil
        }

        if let inFlight {
            return await inFlight.value
        }

        if !force, let lastRefreshAt, Date().timeIntervalSince(lastRefreshAt) < minimumInterval {
            return nil
        }

        let task = Task { await self.performRefresh() }
        inFlight = task
        let output = await task.value
        inFlight = nil
        lastRefreshAt = Date()
        return output
    }

    func startHealthKitObservers() {
        guard activityService.isLiveHealthKit else { return }
        guard authorizationState.hasCompletedAuthorizationRequest else { return }
        HealthKitBackgroundSync.shared.start {
            _ = await ActivitySyncCoordinator.shared.requestRefresh(force: false)
        }
    }

    private func performRefresh() async -> ActivityRefreshOutput? {
        guard let output = await ActivityRefreshPipeline.refresh(using: activityService) else {
            return nil
        }
        BackgroundRefreshScheduler.scheduleNextRefresh()
        if let uiApplyHandler {
            await uiApplyHandler(output)
        }
        return output
    }
}
