//
//  ReadinessPresentation.swift
//  PulseTrack
//
//  UI localization for V2 results. Engine stays free of display strings.
//

import Foundation

enum ReadinessPresentation {
    static func scoreText(_ score: Int?) -> String {
        guard let score else { return "--" }
        return "\(score)"
    }

    static func headline(_ result: ReadinessV2Result) -> String {
        L10n.string(result.headlineKey)
    }

    static func detail(_ result: ReadinessV2Result) -> String {
        L10n.string(result.detailKey)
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

    static func contributionPercent(_ factor: ReadinessFactorV2) -> String {
        let percent = Int((factor.effectiveWeight * 100).rounded())
        return L10n.format("readiness.v2.contribution", percent)
    }

    static func accessibilityLabel(score: Int?, headline: String, confidence: String) -> String {
        if let score {
            return L10n.format("readiness.v2.a11y.score", score, headline, confidence)
        }
        return L10n.format("readiness.v2.a11y.unavailable", headline, confidence)
    }
}
