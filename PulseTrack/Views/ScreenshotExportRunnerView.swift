//
//  ScreenshotExportRunnerView.swift
//  PulseTrack
//
//  Launch with -ExportScreenshots to save 3 PNGs with dummy Health data.
//

import SwiftUI

struct ScreenshotExportRunnerView: View {
    @StateObject private var viewModel = DashboardViewModel(activityService: MockActivityDataService())
    @State private var status = "Loading sample data…"
    @State private var savedPaths: [URL] = []

    var body: some View {
        ZStack {
            SportyTheme.backgroundGradient.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                Label("Screenshot export", systemImage: "camera.fill")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(SportyTheme.neon)

                Text(status)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)

                if !savedPaths.isEmpty {
                    Text("Files saved:")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(SportyTheme.textSecondary)

                    ForEach(savedPaths, id: \.absoluteString) { url in
                        Text(url.lastPathComponent)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(SportyTheme.ice)
                    }

                    Text("Find them in the Simulator container under Documents/Screenshots/, or open Finder → Go → Go to Folder and paste the path shown in Xcode’s console after export.")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.45))
                }

                Spacer()
            }
            .padding(24)
        }
        .preferredColorScheme(.dark)
        .task {
            await runExport()
        }
    }

    @MainActor
    private func runExport() async {
        await viewModel.load()
        guard viewModel.errorMessage == nil else {
            status = viewModel.errorMessage ?? "Failed to load sample data."
            return
        }

        status = "Rendering dashboard…"
        do {
            let urls = try ScreenshotExporter.exportScreenshots(viewModel: viewModel)
            savedPaths = urls
            let folder = ScreenshotExporter.screenshotsDirectory().path
            status = "Done — 3 PNGs saved.\n\nFolder:\n\(folder)"
            for url in urls {
                print("[PulseTrack] Screenshot: \(url.path)")
            }
        } catch {
            status = "Export failed: \(error.localizedDescription)"
        }
    }
}

#Preview {
    ScreenshotExportRunnerView()
}
