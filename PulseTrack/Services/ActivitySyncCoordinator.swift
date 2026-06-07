//
//  ActivitySyncCoordinator.swift
//  PulseTrack
//

import Foundation
import HealthKit

/// Coalesces HealthKit / background refresh and pushes results to the dashboard + widget.
actor ActivitySyncCoordinator {
    static let shared = ActivitySyncCoordinator()

    private let activityService: ActivityDataServicing
    private var lastRefreshAt: Date?
    private var refreshInFlight = false
    private let minimumInterval: TimeInterval = 45
    private var uiApplyHandler: (@MainActor (ActivityRefreshOutput) -> Void)?

    init(activityService: ActivityDataServicing = HealthKitActivityService()) {
        self.activityService = activityService
    }

    func setUIApplyHandler(_ handler: @escaping @MainActor (ActivityRefreshOutput) -> Void) {
        uiApplyHandler = handler
    }

    func requestRefresh(force: Bool = false) async {
        guard activityService.isHealthDataAvailable else { return }
        guard !refreshInFlight else { return }
        if !force, let lastRefreshAt, Date().timeIntervalSince(lastRefreshAt) < minimumInterval {
            return
        }

        refreshInFlight = true
        defer {
            refreshInFlight = false
            lastRefreshAt = Date()
        }

        guard isAuthorizedForBackgroundRefresh else { return }

        guard let output = await ActivityRefreshPipeline.refresh(using: activityService) else { return }

        BackgroundRefreshScheduler.scheduleNextRefresh()

        if let uiApplyHandler {
            await uiApplyHandler(output)
        }
    }

    func startHealthKitObservers() {
        guard activityService is HealthKitActivityService else { return }
        HealthKitBackgroundSync.shared.start { [weak self] in
            await self?.requestRefresh(force: false)
        }
    }

    private var isAuthorizedForBackgroundRefresh: Bool {
        guard let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount),
              let service = activityService as? HealthKitActivityService else {
            return false
        }
        return service.authorizationStatus(for: stepType) == .sharingAuthorized
    }
}
