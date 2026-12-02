//
//  AboutView.swift
//  PulseTrack
//

import SwiftUI

struct AboutView: View {
    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return L10n.format("about.version", version, build)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                hero
                if CompanionConfiguration.current.isVisible {
                    NavigationLink {
                        WearableCompanionView()
                    } label: {
                        Label(L10n.string("companion.title"), systemImage: "applewatch.radiowaves.left.and.right")
                            .foregroundStyle(SportyTheme.neon)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(cardBackground)
                    }
                }
                infoSection(title: L10n.string("about.what.title"), body: L10n.string("about.what.body"))
                infoSection(title: L10n.string("about.how.title"), body: L10n.string("about.how.body"))
                infoSection(title: L10n.string("about.readiness.title"), body: L10n.string("about.readiness.body"))
                trainingLoadSection
                infoSection(title: L10n.string("about.baselines.title"), body: L10n.string("about.baselines.body"))
                infoSection(title: L10n.string("about.iphone.title"), body: L10n.string("about.iphone.body"))
                infoSection(title: L10n.string("about.watch.title"), body: L10n.string("about.watch.body"))
                infoSection(title: L10n.string("about.privacy.title"), body: L10n.string("about.privacy.body"))
                infoSection(title: L10n.string("about.disclaimer.title"), body: L10n.string("about.disclaimer.body"))
                Text(appVersion)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.35))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .background(SportyTheme.backgroundGradient.ignoresSafeArea())
        .navigationTitle(L10n.string("about.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var hero: some View {
        VStack(spacing: 12) {
            Image(systemName: "bolt.heart.fill")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(SportyTheme.accentGradient)
            Text(L10n.string("app.name"))
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(L10n.string("about.tagline"))
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(SportyTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 14)
        .background(cardBackground)
        .padding(.top, 8)
    }

    private var trainingLoadSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("about.load.title"))
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(L10n.string("about.load.body"))
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                loadLevelRow(label: L10n.string("load.high"), detail: L10n.string("about.load.high"), color: SportyTheme.orangeBurst)
                loadLevelRow(label: L10n.string("load.moderate"), detail: L10n.string("about.load.moderate"), color: SportyTheme.neon)
                loadLevelRow(label: L10n.string("load.light"), detail: L10n.string("about.load.light"), color: SportyTheme.ice)
                loadLevelRow(label: L10n.string("load.recovery"), detail: L10n.string("about.load.recovery"), color: SportyTheme.textSecondary)
            }
            .padding(.top, 2)

            Text(L10n.string("about.load.formula"))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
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

    private func infoSection(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(body)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.white.opacity(0.05))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(SportyTheme.cardStroke, lineWidth: 1)
            )
    }
}

#Preview {
    NavigationStack {
        AboutView()
    }
    .preferredColorScheme(.dark)
}
