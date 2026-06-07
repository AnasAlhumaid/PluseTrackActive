//
//  MetricExplainSheet.swift
//  PulseTrack
//

import SwiftUI

enum DashboardMetricTopic: String, Identifiable {
    case readiness
    case weeklyLoad
    case baselines

    var id: String { rawValue }
}

struct MetricExplainSheet: View {
    let topic: DashboardMetricTopic
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    content
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(SportyTheme.backgroundGradient.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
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

    private var title: String {
        switch topic {
        case .readiness: return L10n.string("about.readiness.title")
        case .weeklyLoad: return L10n.string("about.load.title")
        case .baselines: return L10n.string("about.baselines.title")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch topic {
        case .readiness:
            explainBody(L10n.string("about.readiness.body"))
        case .weeklyLoad:
            explainBody(L10n.string("about.load.body"))
            loadLevels
            Text(L10n.string("about.load.formula"))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        case .baselines:
            explainBody(L10n.string("about.baselines.body"))
        }
    }

    private var loadLevels: some View {
        VStack(alignment: .leading, spacing: 8) {
            loadLevelRow(label: L10n.string("load.high"), detail: L10n.string("about.load.high"), color: SportyTheme.orangeBurst)
            loadLevelRow(label: L10n.string("load.moderate"), detail: L10n.string("about.load.moderate"), color: SportyTheme.neon)
            loadLevelRow(label: L10n.string("load.light"), detail: L10n.string("about.load.light"), color: SportyTheme.ice)
            loadLevelRow(label: L10n.string("load.recovery"), detail: L10n.string("about.load.recovery"), color: SportyTheme.textSecondary)
        }
    }

    private func explainBody(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.78))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func loadLevelRow(label: String, detail: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .padding(.top, 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                Text(detail)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
