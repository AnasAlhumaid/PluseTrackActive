//
//  ReadinessBreakdownSheet.swift
//  PulseTrack
//

import SwiftUI

struct ReadinessBreakdownSheet: View {
    let result: ReadinessV2Result?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    Text(L10n.string("readiness.v2.disclaimer"))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(L10n.string("readiness.v2.today_activity_note"))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                    if result?.usesIPhoneMode == true {
                        Text(L10n.string("readiness.v2.watch_not_included"))
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(SportyTheme.ice.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(visibleFactors) { factor in
                        factorRow(factor, result: result)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(SportyTheme.backgroundGradient.ignoresSafeArea())
            .navigationTitle(L10n.string("readiness.v2.breakdown.title"))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("readiness.breakdown")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.string("explain.done")) { dismiss() }
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(SportyTheme.neon)
                }
            }
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var visibleFactors: [ReadinessFactorV2] {
        let factors = result?.factors ?? []
        if result?.usesWatchHeartMetrics == true {
            return factors
        }
        return factors.filter { $0.factorID == .sleep || $0.factorID == .recentLoad }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ReadinessPresentation.scoreText(result?.score))
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .accessibilityLabel(
                    ReadinessPresentation.accessibilityLabel(
                        score: result?.score,
                        headline: result.map(ReadinessPresentation.headline) ?? "",
                        confidence: result.map(ReadinessPresentation.confidenceLabel) ?? ""
                    )
                )
            Text(result.map(ReadinessPresentation.headline) ?? L10n.string("readiness.v2.tier.unavailable"))
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            if let result {
                Text(ReadinessPresentation.confidenceLabel(result))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(SportyTheme.ice)
                Text(ReadinessPresentation.detail(result))
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func factorRow(_ factor: ReadinessFactorV2, result: ReadinessV2Result?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(ReadinessPresentation.factorTitle(factor.factorID))
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(ReadinessPresentation.factorScoreText(factor))
                    .font(.system(size: factor.factorID == .recentLoad ? 12 : 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(color(for: factor.direction))
                    .padding(.horizontal, factor.factorID == .recentLoad ? 8 : 0)
                    .padding(.vertical, factor.factorID == .recentLoad ? 4 : 0)
                    .background(
                        factor.factorID == .recentLoad
                            ? color(for: factor.direction).opacity(0.16)
                            : Color.clear
                    )
                    .clipShape(Capsule())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(L10n.string(factor.explanationKey))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
            if factor.factorID == .recentLoad {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ReadinessPresentation.loadComparisonText(for: factor))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    if let percent = ReadinessPresentation.loadPercentOfUsual(for: factor) {
                        Text(percent)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.72))
                    }
                }
            } else {
                HStack {
                    labeledValue(L10n.string("readiness.v2.current"), ReadinessPresentation.formattedValue(factor.currentValue, unitKey: factor.unitKey))
                    labeledValue(L10n.string("readiness.v2.baseline"), ReadinessPresentation.formattedValue(factor.baselineValue, unitKey: factor.unitKey))
                }
            }
            if let result, let footnote = ReadinessPresentation.factorFootnote(factor, result: result) {
                Text(footnote)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(SportyTheme.ice.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("readiness.factor.\(factor.factorID.rawValue)")
        .accessibilityLabel("\(ReadinessPresentation.factorTitle(factor.factorID)), \(L10n.string(factor.explanationKey))")
    }

    private func labeledValue(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.textSecondary)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func color(for direction: ReadinessFactorDirection) -> Color {
        switch direction {
        case .positive: return SportyTheme.neon
        case .neutral: return SportyTheme.ice
        case .attention: return SportyTheme.orangeBurst
        case .unavailable: return SportyTheme.textSecondary
        }
    }
}
