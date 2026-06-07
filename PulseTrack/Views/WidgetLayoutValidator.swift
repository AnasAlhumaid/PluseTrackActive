//
//  WidgetLayoutValidator.swift
//  PulseTrack
//

import CoreGraphics
import Foundation

enum WidgetFitStatus: Equatable {
    case fits
    case tight
    case overflows
}

struct WidgetFitReport: Equatable {
    let status: WidgetFitStatus
    let measuredSize: CGSize
    let bounds: CGSize
    let overflowHeight: CGFloat
    let overflowWidth: CGFloat
    let suggestionKeys: [String]

    var isOverflowing: Bool { status == .overflows }

    static func evaluate(
        measured: CGSize,
        bounds: CGSize,
        options: WidgetPreviewOptions,
        size: WidgetPreviewSize
    ) -> WidgetFitReport {
        let heightOver = max(0, measured.height - bounds.height)
        let widthOver = max(0, measured.width - bounds.width)
        let heuristic = WidgetLayoutEstimator.estimatedSize(options: options, size: size)

        // Prefer live measurement; fall back to estimator before layout pass completes.
        let effectiveHeight = measured.height > 1 ? measured.height : heuristic.height
        let effectiveWidth = measured.width > 1 ? measured.width : heuristic.width

        let effHeightOver = max(0, effectiveHeight - bounds.height)
        let effWidthOver = max(0, effectiveWidth - bounds.width)

        let status: WidgetFitStatus
        if effHeightOver > 4 || effWidthOver > 4 {
            status = .overflows
        } else if effHeightOver > 1 || effWidthOver > 1 || options.enabledBlockCount > (size.isMedium ? 7 : 4) {
            status = .tight
        } else {
            status = .fits
        }

        return WidgetFitReport(
            status: status,
            measuredSize: CGSize(width: effectiveWidth, height: effectiveHeight),
            bounds: bounds,
            overflowHeight: effHeightOver,
            overflowWidth: effWidthOver,
            suggestionKeys: WidgetLayoutValidator.suggestionKeys(
                options: options,
                size: size,
                status: status,
                heightOver: effHeightOver,
                widthOver: effWidthOver
            )
        )
    }
}

enum WidgetLayoutValidator {
    static func suggestionKeys(
        options: WidgetPreviewOptions,
        size: WidgetPreviewSize,
        status: WidgetFitStatus,
        heightOver: CGFloat,
        widthOver: CGFloat
    ) -> [String] {
        guard status != .fits else { return [] }

        var keys: [String] = []

        if !size.isMedium && (status == .overflows || heightOver > 0) {
            keys.append("preview.overflow.suggest_medium")
        }
        if options.showRings && options.showRingLabels {
            keys.append("preview.overflow.suggest_labels")
        }
        if options.showHeadline && options.enabledBlockCount >= 4 {
            keys.append("preview.overflow.suggest_headline")
        }
        if options.enabledBlockCount >= (size.isMedium ? 8 : 5) {
            keys.append("preview.overflow.suggest_fewer")
        }
        if widthOver > 0 && options.showRings {
            keys.append("preview.overflow.suggest_labels")
        }

        var seen = Set<String>()
        return keys.filter { seen.insert($0).inserted }
    }
}

/// Height/width budget model aligned with `PulseTrackWidget` layout rules.
private enum WidgetLayoutEstimator {
    static func estimatedSize(options: WidgetPreviewOptions, size: WidgetPreviewSize) -> CGSize {
        if size.isMedium {
            return estimateMedium(options: options)
        }
        return estimateSmall(options: options)
    }

    private static func estimateSmall(options: WidgetPreviewOptions) -> CGSize {
        let density = density(for: options, isMedium: false)
        let padding = density.padding * 2
        var height = padding + 14 // brand row

        if options.showReadiness {
            height += density.readinessSize + density.rowSpacing + 10 // badge row share
        }
        if options.showHeadline {
            height += density.headlineSize * CGFloat(density.headlineLines) + density.rowSpacing
        }

        let metricCount = smallMetricCount(options: options)
        if metricCount > 0 {
            let rows = ceil(Double(metricCount) / 2.0)
            height += CGFloat(rows) * 30 + density.rowSpacing
        }

        if options.showRings {
            height += ringHeight(options: options, isMedium: false, density: density) + density.rowSpacing
        }

        height += 4 // layout slack

        let width: CGFloat = 170
        return CGSize(width: width, height: height)
    }

    private static func estimateMedium(options: WidgetPreviewOptions) -> CGSize {
        let density = density(for: options, isMedium: true)
        let padding = density.padding * 2
        var leftHeight = padding + 14
        var rightHeight = padding

        if options.showReadiness || leftMetricCount(options: options) > 0 {
            leftHeight += 14 // brand
        }
        if options.showReadiness {
            leftHeight += density.readinessSize + 12 + density.rowSpacing
        }
        leftHeight += CGFloat(leftMetricCount(options: options)) * 28

        if options.showHeadline || options.showSleep || options.showRings {
            if !options.showReadiness && leftMetricCount(options: options) == 0 {
                rightHeight += 14
            }
        }
        if options.showHeadline {
            rightHeight += density.headlineSize * CGFloat(min(density.headlineLines, 2)) + density.rowSpacing
        }
        if options.showSleep {
            rightHeight += options.effectiveRingLabels(isMedium: true) && density == .compact ? 34 : 42
        }
        if options.showRings {
            rightHeight += ringHeight(options: options, isMedium: true, density: density)
        }

        let height = max(leftHeight, rightHeight) + 4
        var width: CGFloat = 364

        if options.showRings && options.effectiveRingLabels(isMedium: true) {
            width = max(width, 340) // ring captions need horizontal space in column
        }

        return CGSize(width: width, height: height)
    }

    private static func smallMetricCount(options: WidgetPreviewOptions) -> Int {
        [options.showSleep, options.showSteps, options.showRestingHR, options.showHRV, options.showWorkouts, options.showDistance, options.showExerciseMinutes].filter { $0 }.count
    }

    private static func leftMetricCount(options: WidgetPreviewOptions) -> Int {
        [options.showSteps, options.showRestingHR, options.showHRV, options.showWorkouts, options.showDistance, options.showExerciseMinutes].filter { $0 }.count
    }

    private static func ringHeight(options: WidgetPreviewOptions, isMedium: Bool, density: PreviewWidgetDensity) -> CGFloat {
        let labels = options.effectiveRingLabels(isMedium: isMedium)
        if !labels { return isMedium ? 38 : 32 }
        if isMedium && density != .compact { return 62 }
        return isMedium ? 48 : 44
    }

    private static func density(for options: WidgetPreviewOptions, isMedium: Bool) -> PreviewWidgetDensity {
        PreviewWidgetDensity.make(blockCount: options.enabledBlockCount, isMedium: isMedium)
    }
}

// Shared density helper (matches preview + widget extension logic).
enum PreviewWidgetDensity {
    case spacious, regular, compact

    var padding: CGFloat { self == .spacious ? 14 : (self == .regular ? 12 : 10) }
    var rowSpacing: CGFloat { self == .spacious ? 8 : (self == .regular ? 6 : 4) }
    var readinessSize: CGFloat { self == .spacious ? 48 : (self == .regular ? 42 : 34) }
    var headlineSize: CGFloat { self == .spacious ? 14 : (self == .regular ? 12 : 10) }
    var headlineLines: Int { self == .compact ? 1 : (self == .regular ? 2 : 3) }
    var captionSize: CGFloat { self == .spacious ? 10 : (self == .regular ? 9 : 8) }
    var tileTitleSize: CGFloat { self == .spacious ? 9 : (self == .regular ? 8 : 7) }
    var tileValueSize: CGFloat { self == .spacious ? 12 : (self == .regular ? 11 : 10) }

    static func make(blockCount: Int, isMedium: Bool) -> PreviewWidgetDensity {
        if isMedium {
            switch blockCount { case ...3: return .spacious; case 4...6: return .regular; default: return .compact }
        } else {
            switch blockCount { case ...2: return .spacious; case 3...4: return .regular; default: return .compact }
        }
    }
}
