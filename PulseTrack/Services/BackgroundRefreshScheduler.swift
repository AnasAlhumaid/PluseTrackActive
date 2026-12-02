//
//  BackgroundRefreshScheduler.swift
//  PulseTrack
//

import BackgroundTasks
import Foundation

enum BackgroundRefreshScheduler {
    static let taskIdentifier = "AnasAlhumaid.PulseTrack.refresh"

    private static var didRegister = false
    private static let registerLock = NSLock()

    static func register() {
        registerLock.lock()
        defer { registerLock.unlock() }
        guard !didRegister else { return }
        didRegister = true

        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refreshTask)
        }
    }

    /// Submits a background refresh request. iOS chooses the actual fire time.
    static func scheduleNextRefresh(after interval: TimeInterval = 15 * 60) {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: interval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Best-effort only; a failed submit must not affect foreground use.
        }
    }

    private static func handle(_ task: BGAppRefreshTask) {
        scheduleNextRefresh()

        let completer = BackgroundTaskCompletionGate { success in
            task.setTaskCompleted(success: success)
        }

        let refresh = Task {
            _ = await ActivitySyncCoordinator.shared.requestRefresh(force: true)
            guard !Task.isCancelled else { return }
            await WearableCompanionStore.shared.refresh()
        }

        task.expirationHandler = {
            refresh.cancel()
            completer.finish(success: false)
        }

        Task {
            let outcome = await refresh.result
            let success: Bool
            switch outcome {
            case .success:
                success = !refresh.isCancelled
            case .failure:
                success = false
            }
            completer.finish(success: success)
        }
    }
}
