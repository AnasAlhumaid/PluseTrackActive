//
//  PulseTrackApp.swift
//  PulseTrack
//

import SwiftUI

@main
struct PulseTrackApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            if ScreenshotExportMode.isEnabled {
                ScreenshotExportRunnerView()
            } else {
                DashboardRootView()
            }
        }
    }
}
