//
//  ReadinessPresentation.swift
//  PulseTrack
//
//  UI localization for V2 results. Engine stays free of display strings.
//

import Foundation

enum ReadinessLoadBand: Equatable, Sendable {
    case belowUsual
    case withinUsual
    case aboveUsual
    case unavailable
}

enum ReadinessPresentation {
    static func scoreText(_ score: Int?) -> String {
        guard let score else { return "--" }
        return "\(score)"
    }

    static func headline(_ result: ReadinessV2Result) -> String {
        L10n.string(result.headlineKey)
    }

    static func detail(_ result: ReadinessV2Result) -> String {
        let available = Set(result.factors.filter(\.availability.isAvailable).map(\.factorID))
        let hasSleep = available.contains(.sleep)
        let hasHRV = available.contains(.hrv)
        let hasRHR = available.contains(.restingHR)
        let hasLoad = available.contains(.recentLoad)
        let hasPrimary = hasSleep || hasHRV || hasRHR

        if result.score == nil {
            if hasLoad && !hasPrimary {
                var text = L10n.string("readiness.v2.detail.insufficient_recovery")
                if result.usesIPhoneMode {
                    text += " " + L10n.string("readiness.v2.detail.iphone.sleep_help")
                }
                return text
            }
            return L10n.string("readiness.v2.detail.unavailable")
        }

        if result.usesIPhoneMode, hasSleep, hasLoad {
            return L10n.string("readiness.v2.detail.iphone.\(result.tier.rawValue)")
        }
        if result.usesIPhoneMode, hasSleep {
            return L10n.string("readiness.v2.detail.\(result.tier.rawValue)")
                + " "
                + L10n.string("readiness.v2.watch_not_included")
        }
        return L10n.string("readiness.v2.detail.\(result.tier.rawValue)")
    }

    static func confidenceLabel(_ result: ReadinessV2Result) -> String {
        L10n.string(result.confidenceKey)
    }

    static func factorTitle(_ id: ReadinessFactorID) -> String {
        switch id {
        case .sleep: return L10n.string("readiness.v2.factor.sleep.title")
        case .hrv: return L10n.string("readiness.v2.factor.hrv.title")
        case .restingHR: return L10n.string("readiness.v2.factor.rhr.title")
        case .recentLoad: return L10n.string("readiness.v2.factor.load.title")
        }
    }

    static func formattedValue(_ value: Double?, unitKey: String) -> String {
        guard let value, value.isFinite else { return "—" }
        switch unitKey {
        case "readiness.v2.unit.hours":
            return L10n.format("readiness.v2.value.hours", value)
        case "readiness.v2.unit.ms":
            return L10n.format("readiness.v2.value.ms", value)
        case "readiness.v2.unit.bpm":
            return L10n.format("readiness.v2.value.bpm", value)
        case "readiness.v2.unit.ratio":
            return L10n.format("readiness.v2.value.ratio", value)
        default:
            return value.formatted(.number.precision(.fractionLength(1)))
        }
    }

    static func loadBand(for factor: ReadinessFactorV2) -> ReadinessLoadBand {
        guard factor.factorID == .recentLoad,
              factor.availability.isAvailable,
              let current = factor.currentValue,
              let baseline = factor.baselineValue,
              StatsMath.isValidPositive(baseline),
              current.isFinite else {
            return .unavailable
        }
        let ratio = current / baseline
        if ratio < 1 {
            return .belowUsual
        }
        if ratio <= ReadinessV2Thresholds.loadUsualMaxRatio {
            return .withinUsual
        }
        return .aboveUsual
    }

    static func loadStatusText(for factor: ReadinessFactorV2) -> String {
        switch loadBand(for: factor) {
        case .belowUsual, .withinUsual:
            return L10n.string("readiness.v2.factor.load.status.within")
        case .aboveUsual:
            return L10n.string("readiness.v2.factor.load.status.above")
        case .unavailable:
            return L10n.string("readiness.v2.factor.load.status.unavailable")
        }
    }

    static func loadComparisonText(for factor: ReadinessFactorV2) -> String {
        switch loadBand(for: factor) {
        case .belowUsual:
            return L10n.string("readiness.v2.factor.load.band.below")
        case .withinUsual:
            return L10n.string("readiness.v2.factor.load.band.within")
        case .aboveUsual:
            return L10n.string("readiness.v2.factor.load.band.above")
        case .unavailable:
            return "—"
        }
    }

    static func loadPercentOfUsual(for factor: ReadinessFactorV2) -> String? {
        guard factor.availability.isAvailable,
              let current = factor.currentValue,
              let baseline = factor.baselineValue,
              StatsMath.isValidPositive(baseline),
              current.isFinite else {
            return nil
        }
        let percent = Int(((current / baseline) * 100).rounded())
        return L10n.format("readiness.v2.factor.load.percent_of_usual", percent)
    }

    static func factorScoreText(_ factor: ReadinessFactorV2) -> String {
        if factor.factorID == .recentLoad {
            return loadStatusText(for: factor)
        }
        return factor.score.map { "\(Int($0.rounded()))" } ?? "—"
    }

    static func factorFootnote(_ factor: ReadinessFactorV2, result: ReadinessV2Result) -> String? {
        if result.score == nil {
            if factor.factorID == .recentLoad, factor.availability.isAvailable {
                return L10n.string("readiness.v2.factor.load.not_enough")
            }
            return nil
        }
        guard factor.availability.isAvailable, factor.intendedWeight > 0 else { return nil }
        let percent = Int((factor.intendedWeight * 100).rounded())
        return L10n.format("readiness.v2.contribution.up_to", percent)
    }

    static func contributionPercent(_ factor: ReadinessFactorV2) -> String {
        let percent = Int((factor.intendedWeight * 100).rounded())
        return L10n.format("readiness.v2.contribution.up_to", percent)
    }

    static func accessibilityLabel(score: Int?, headline: String, confidence: String) -> String {
        if let score {
            return L10n.format("readiness.v2.a11y.score", score, headline, confidence)
        }
        return L10n.format("readiness.v2.a11y.unavailable", headline, confidence)
    }
}
