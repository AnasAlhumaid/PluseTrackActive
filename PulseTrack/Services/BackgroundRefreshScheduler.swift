//
//  BackgroundRefreshScheduler.swift
//  PulseTrack
//

import BackgroundTasks
import Foundation

enum BackgroundRefreshScheduler {
    static let taskIdentifier = "AnasAlhumaid.PulseTrack.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refreshTask)
        }
    }

    static func scheduleNextRefresh(after interval: TimeInterval = 15 * 60) {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: interval)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        scheduleNextRefresh()

        let refresh = Task {
            await ActivitySyncCoordinator.shared.requestRefresh(force: true)
        }

        task.expirationHandler = {
            refresh.cancel()
        }

        Task {
            _ = await refresh.result
            task.setTaskCompleted(success: !refresh.isCancelled)
        }
    }
}
