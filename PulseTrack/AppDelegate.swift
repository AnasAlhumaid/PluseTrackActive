//
//  AppDelegate.swift
//  PulseTrack
//

import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        guard !ScreenshotExportMode.isEnabled else { return true }

        BackgroundRefreshScheduler.register()
        BackgroundRefreshScheduler.scheduleNextRefresh()
        // HealthKit observers start only after the read-only authorization
        // request has completed (see DashboardViewModel.load).
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        guard !ScreenshotExportMode.isEnabled else { return }
        Task {
            await ActivitySyncCoordinator.shared.requestRefresh(force: false)
        }
    }
}
