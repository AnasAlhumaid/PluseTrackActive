//
//  DashboardRootView.swift
//  PulseTrack
//
//  Composition root: owns the ViewModel lifecycle and injects `ActivityDataServicing`.
//

import SwiftUI

struct DashboardRootView: View {
    @StateObject private var viewModel: DashboardViewModel

    init(activityService: ActivityDataServicing? = nil) {
        let service = activityService ?? (ScreenshotMode.isEnabled ? MockActivityDataService() : HealthKitActivityService())
        _viewModel = StateObject(wrappedValue: DashboardViewModel(activityService: service))
    }

    var body: some View {
        DashboardView(viewModel: viewModel)
            .task {
                guard !ScreenshotMode.isEnabled, !ScreenshotExportMode.isEnabled else { return }
                await ActivitySyncCoordinator.shared.setUIApplyHandler { output in
                    viewModel.apply(output)
                }
                await WearableCompanionStore.shared.refresh()
            }
    }
}

#Preview("With sample data") {
    DashboardRootView(activityService: MockActivityDataService())
}
