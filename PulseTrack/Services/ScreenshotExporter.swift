//
//  ScreenshotExporter.swift
//  PulseTrack
//
//  Renders the real dashboard with mock data and writes 3 PNGs to Documents.
//

import SwiftUI
import UIKit

enum ScreenshotExporter {
    /// iPhone logical width used for export (3× scale → sharp PNGs).
    static let exportWidth: CGFloat = 393

    enum ExportError: LocalizedError {
        case renderFailed
        case writeFailed

        var errorDescription: String? {
            switch self {
            case .renderFailed: return "Could not render the dashboard."
            case .writeFailed: return "Could not save PNG files."
            }
        }
    }

    @MainActor
    static func exportScreenshots(viewModel: DashboardViewModel) throws -> [URL] {
        let content = DashboardView(viewModel: viewModel, forExport: true)
            .frame(width: exportWidth)
            .background(SportyTheme.backgroundGradient)
            .preferredColorScheme(.dark)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 3.0

        guard let fullImage = renderer.uiImage else {
            throw ExportError.renderFailed
        }

        let slices = sliceForAppStore(fullImage)
        let directory = screenshotsDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let names = ["screenshot_01_top", "screenshot_02_mid", "screenshot_03_bottom"]
        var urls: [URL] = []

        for (name, image) in zip(names, slices) {
            let url = directory.appendingPathComponent("\(name).png")
            guard let data = image.pngData() else { throw ExportError.writeFailed }
            try data.write(to: url, options: .atomic)
            urls.append(url)
        }

        return urls
    }

    static func screenshotsDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Screenshots", isDirectory: true)
    }

  /// Three vertical bands (top / middle / bottom) like scrolling the dashboard.
    private static func sliceForAppStore(_ image: UIImage) -> [UIImage] {
        let cg = image.cgImage!
        let width = cg.width
        let height = cg.height
        let bands: [(CGFloat, CGFloat)] = [
            (0.0, 0.42),
            (0.28, 0.48),
            (0.52, 0.48),
        ]

        return bands.compactMap { startFrac, heightFrac in
            let y = Int(CGFloat(height) * startFrac)
            let h = Int(CGFloat(height) * heightFrac)
            let clampedH = min(h, height - y)
            guard clampedH > 0,
                  let cropped = cg.cropping(to: CGRect(x: 0, y: y, width: width, height: clampedH))
            else { return nil }
            return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
        }
    }
}
