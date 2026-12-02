//
//  DashboardView.swift
//  PulseTrack
//

import Charts
import SwiftUI

private enum TrendTab: String, CaseIterable, Identifiable {
    case steps
    case exercise
    case hr
    case hrv

    var id: String { rawValue }

    var title: String {
        switch self {
        case .steps: return L10n.string("trend.steps")
        case .exercise: return L10n.string("trend.exercise")
        case .hr: return L10n.string("trend.hr")
        case .hrv: return L10n.string("trend.hrv")
        }
    }

    static func available(for iPhoneExperience: Bool) -> [TrendTab] {
        iPhoneExperience ? [.steps, .exercise] : TrendTab.allCases
    }
}

struct DashboardView: View {
    @ObservedObject var viewModel: DashboardViewModel
    @ObservedObject private var companion = WearableCompanionStore.shared
    @Environment(\.scenePhase) private var scenePhase
    /// Full-height layout for `ImageRenderer` export (no `ScrollView`).
    var forExport: Bool = false
    @State private var trendTab: TrendTab = .steps
    @State private var explainTopic: DashboardMetricTopic?

    private let compactSpacing: CGFloat = 10
    private let chartHeight: CGFloat = 112

    var body: some View {
        NavigationStack {
            ZStack {
                SportyTheme.backgroundGradient
                    .ignoresSafeArea()

                Group {
                    if forExport {
                        exportDashboardContent
                    } else {
                        ScrollView(showsIndicators: false) {
                            exportDashboardContent
                        }
                        .accessibilityIdentifier("dashboard.scroll")
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.heart.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(SportyTheme.accentGradient)
                        Text(L10n.string("app.name"))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    if !forExport {
                        HStack(spacing: 14) {
                            NavigationLink {
                                AboutView()
                            } label: {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(SportyTheme.textSecondary)
                            }
                            .accessibilityLabel(L10n.string("about.title"))
                            if CompanionConfiguration.current.isVisible {
                                NavigationLink {
                                    WearableCompanionView()
                                } label: {
                                    Image(systemName: "applewatch.radiowaves.left.and.right")
                                        .foregroundStyle(SportyTheme.ice)
                                }
                                .accessibilityLabel(L10n.string("companion.title"))
                                .accessibilityIdentifier("companion.open")
                            }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        if !forExport {
                            NavigationLink {
                                WidgetPreviewView(viewModel: viewModel)
                            } label: {
                                Image(systemName: "rectangle.on.rectangle")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(SportyTheme.ice)
                            }
                            .accessibilityLabel(L10n.string("preview.title"))
                        }

                        Button {
                            Task { await viewModel.load() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(SportyTheme.neon)
                        }
                        .accessibilityLabel(L10n.string("dashboard.refresh"))
                    }
                }
            }
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .task {
            if !forExport {
                await viewModel.load()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard !forExport, phase == .active else { return }
            Task { await viewModel.refreshIfStale() }
            Task { await companion.refresh() }
        }
        .sheet(item: $explainTopic) { topic in
            if topic == .readiness {
                ReadinessBreakdownSheet(result: viewModel.readinessV2)
            } else {
                MetricExplainSheet(topic: topic)
            }
        }
        .onChange(of: viewModel.usesIPhoneExperience) { _, usesIPhone in
            if usesIPhone, trendTab == .hr || trendTab == .hrv {
                trendTab = .steps
            }
        }
    }

    @ViewBuilder
    private var exportDashboardContent: some View {
        VStack(alignment: .leading, spacing: compactSpacing) {
            header

            if !forExport, companion.snapshot?.paired == true {
                NavigationLink {
                    WearableCompanionView()
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(companion.snapshot?.device ?? L10n.string("companion.connected"), systemImage: "applewatch.radiowaves.left.and.right")
                            .font(.subheadline).foregroundStyle(SportyTheme.neon)
                        if let sample = companion.snapshot?.latestHeartRate {
                            HStack {
                                Text(L10n.format("companion.heart_rate", Int(sample.value.rounded()))).font(.title2.bold())
                                Spacer()
                                Text(sample.measuredAt, style: .relative).font(.caption)
                            }.foregroundStyle(.white)
                        } else {
                            Text(L10n.string("companion.waiting_reading")).font(.caption).foregroundStyle(SportyTheme.textSecondary)
                        }
                        Text(L10n.string("companion.pilot")).font(.caption).foregroundStyle(SportyTheme.textSecondary)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
                }
            }

            if viewModel.isLoading {
                loadingCard
            } else if let loadError = viewModel.loadError {
                errorCard(loadError)
            } else {
                if let warning = viewModel.loadWarning {
                    loadWarningBanner(warning)
                }
                if viewModel.showNoSamplesHint {
                    noSamplesBanner
                }
                if viewModel.heartRateAvailability == .unreliable {
                    heartRateNoticeBanner
                }
                readinessCard
                todayActivityNote
                if viewModel.usesIPhoneExperience {
                    stepGoalCard
                    sleepRecoveryCard
                }
                activityRingsSection
                if !viewModel.usesIPhoneExperience {
                    stepsAndSourceRow
                } else {
                    iphoneSourceStrip
                }
                insightsCard
                analyticsGrid
                baselinesStrip
                recoveryLine
                workoutBreakdownCard
                highlightsStrip
                trendsCard
                footerNote
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 20)
    }

    // MARK: - Header & states

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(Date.now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(SportyTheme.textSecondary)
                Text(L10n.string("dashboard.offline"))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(SportyTheme.ice.opacity(0.7))
            }
            Spacer()
            if !forExport {
                HStack(spacing: 5) {
                    if viewModel.isRefreshing {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(SportyTheme.neon)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(SportyTheme.neon.opacity(0.75))
                    }
                    Text(SyncStatusFormatter.label(isSyncing: viewModel.isRefreshing, lastUpdated: viewModel.lastUpdatedAt))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.5))
                        .multilineTextAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(SyncStatusFormatter.label(isSyncing: viewModel.isRefreshing, lastUpdated: viewModel.lastUpdatedAt))
            }
        }
        .padding(.top, 4)
    }

    private var heartRateNoticeBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "applewatch")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(SportyTheme.ice)
            Text(L10n.string("heartRate.banner.unreliable"))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(compactCardBackground)
    }

    private var noSamplesBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "heart.text.square")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(SportyTheme.ice)
            Text(L10n.string("dashboard.no_samples_hint"))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(compactCardBackground)
    }

    private func loadWarningBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(SportyTheme.orangeBurst)
            Text(message)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(compactCardBackground)
    }

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView().tint(SportyTheme.neon)
            Text(L10n.string("dashboard.loading"))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(compactCardBackground)
    }

    private func errorCard(_ error: DashboardLoadError) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(errorCardTitle(error), systemImage: errorCardIcon(error))
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.orangeBurst)
            Text(errorCardMessage(error))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(SportyTheme.textSecondary)
            if error == .authorizationFailed {
                Text(L10n.string("dashboard.health_settings_hint"))
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.45))
            }
            Button { Task { await viewModel.load() } } label: {
                Text(L10n.string("dashboard.try_again"))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(SportyTheme.neon.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(compactCardBackground)
    }

    private func errorCardTitle(_ error: DashboardLoadError) -> String {
        switch error {
        case .healthUnavailable:
            return L10n.string("dashboard.health_unavailable_title")
        case .authorizationFailed:
            return L10n.string("dashboard.authorization_failed_title")
        }
    }

    private func errorCardMessage(_ error: DashboardLoadError) -> String {
        switch error {
        case .healthUnavailable:
            return L10n.string("error.health_unavailable")
        case .authorizationFailed:
            return L10n.string("error.authorization_failed")
        }
    }

    private func errorCardIcon(_ error: DashboardLoadError) -> String {
        switch error {
        case .healthUnavailable:
            return "heart.slash"
        case .authorizationFailed:
            return "heart.text.square.fill"
        }
    }

    // MARK: - Core metrics

    private var readinessCard: some View {
        Button {
            explainTopic = .readiness
        } label: {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 10)
                        .frame(width: 88, height: 88)
                    Circle()
                        .trim(from: 0, to: CGFloat(viewModel.readinessScore ?? 0) / 100)
                        .stroke(
                            AngularGradient(
                                colors: [SportyTheme.neon, SportyTheme.ice, SportyTheme.neon],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 88, height: 88)
                    VStack(spacing: 0) {
                        Text(ReadinessPresentation.scoreText(viewModel.readinessScore))
                            .font(.system(size: viewModel.readinessScore == nil ? 22 : 28, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .accessibilityIdentifier("readiness.score")
                        Text(L10n.string("dashboard.ready"))
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundStyle(SportyTheme.textSecondary)
                            .tracking(0.8)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.readinessHeadline)
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .accessibilityIdentifier("readiness.headline")
                    if !viewModel.readinessConfidenceLabel.isEmpty {
                        Text(viewModel.readinessConfidenceLabel)
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(SportyTheme.ice)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(SportyTheme.ice.opacity(0.14))
                            .clipShape(Capsule())
                            .accessibilityIdentifier("readiness.confidence")
                    }
                    Text(viewModel.readinessDetail)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(SportyTheme.textSecondary)
                        .lineLimit(4)
                        .accessibilityIdentifier("readiness.detail")
                    Text(L10n.string("readiness.v2.why"))
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(SportyTheme.neon)
                        .accessibilityIdentifier("readiness.why")
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(compactCardBackground)
            .overlay(alignment: .topTrailing) {
                explainBadge
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("readiness.card")
        .accessibilityLabel(
            ReadinessPresentation.accessibilityLabel(
                score: viewModel.readinessScore,
                headline: viewModel.readinessHeadline,
                confidence: viewModel.readinessConfidenceLabel
            )
        )
        .accessibilityHint(L10n.string("readiness.v2.why"))
    }

    private var todayActivityNote: some View {
        Text(L10n.string("readiness.v2.today_activity_note"))
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(SportyTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    private var stepGoalCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 12)
                    .frame(width: 96, height: 96)
                Circle()
                    .trim(from: 0, to: viewModel.stepGoalProgress)
                    .stroke(
                        AngularGradient(
                            colors: [SportyTheme.ice, SportyTheme.neon, SportyTheme.ice],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 96, height: 96)
                VStack(spacing: 0) {
                    Text(viewModel.todaySteps, format: .number.grouping(.automatic))
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    Text(L10n.string("iphone.steps.label"))
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .foregroundStyle(SportyTheme.textSecondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.string("iphone.step_goal.title"))
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(SportyTheme.textSecondary)

                Menu {
                    ForEach(StepGoalStore.presets, id: \.self) { preset in
                        Button {
                            viewModel.setDailyStepGoal(preset)
                        } label: {
                            if preset == viewModel.dailyStepGoal {
                                Label(L10n.format("iphone.step_goal.option", preset), systemImage: "checkmark")
                            } else {
                                Text(L10n.format("iphone.step_goal.option", preset))
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(L10n.format("iphone.step_goal.current", viewModel.dailyStepGoal))
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(SportyTheme.ice.opacity(0.7))
                    }
                }

                if viewModel.stepGoalProgress >= 1.0 {
                    Text(L10n.string("iphone.step_goal.reached"))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(SportyTheme.neon)
                } else {
                    Text(L10n.format("iphone.step_goal.remaining", viewModel.stepsRemaining))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.55))
                }

                Text(L10n.format("iphone.step_goal.progress_pct", Int((viewModel.stepGoalProgress * 100).rounded())))
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(SportyTheme.ice.opacity(0.8))
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(compactCardBackground)
    }

    private var sleepRecoveryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(SportyTheme.ice)
                Text(L10n.string("iphone.sleep.title"))
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                if let sleep = viewModel.analytics.sleep {
                    Text(MetricFormatting.sleepHours(sleep.hours))
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(SportyTheme.neon)
                }
            }

            if let sleep = viewModel.analytics.sleep {
                Text(sleep.qualityNote)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.7))
            }

            Text(viewModel.sleepRecoveryNote ?? L10n.string("iphone.sleep.no_data"))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(SportyTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(L10n.string("iphone.sleep.footer"))
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.35))
        }
        .padding(12)
        .background(compactCardBackground)
    }

    private var activityRingsSection: some View {
        Group {
            if viewModel.hasMeaningfulRingData {
                ringsRow
            } else if viewModel.usesIPhoneExperience {
                iphoneActivityInfoCard
            } else {
                emptyRingsInfoCard
            }
        }
    }

    private var iphoneActivityInfoCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "iphone.gen3")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(SportyTheme.ice)
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.string("iphone.rings.title"))
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(L10n.string("iphone.rings.body"))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(SportyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(compactCardBackground)
    }

    private var emptyRingsInfoCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "circle.circle")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(SportyTheme.textSecondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.string("dashboard.rings_unavailable.title"))
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(L10n.string("dashboard.rings_unavailable.body"))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(SportyTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(compactCardBackground)
    }

    private var iphoneSourceStrip: some View {
        HStack(spacing: 8) {
            Image(systemName: "iphone")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(SportyTheme.ice)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string("source.iphone"))
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(L10n.string("iphone.source.detail"))
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.45))
            }
            Spacer()
        }
        .padding(10)
        .background(compactCardBackground)
    }

    private var ringsRow: some View {
        HStack(spacing: 8) {
            ringTile(title: L10n.string("ring.move"), progress: viewModel.rings?.move ?? 0, value: energyText, tint: SportyTheme.orangeBurst)
            ringTile(title: L10n.string("ring.ex"), progress: viewModel.rings?.exercise ?? 0, value: exerciseText, tint: SportyTheme.neon)
            ringTile(title: L10n.string("ring.stand"), progress: viewModel.rings?.stand ?? 0, value: standText, tint: SportyTheme.ice)
        }
    }

    private var stepsAndSourceRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string("dashboard.steps_today"))
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(SportyTheme.textSecondary)
                Text(viewModel.todaySteps, format: .number.grouping(.automatic))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                if let km = viewModel.analytics.todayDistanceKm {
                    Text(L10n.format("dashboard.km_walked", km))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(compactCardBackground)

            HStack(spacing: 8) {
                Image(systemName: viewModel.stepDataOrigin == .appleWatchIncluded ? "applewatch" : "iphone")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(viewModel.stepDataOrigin == .appleWatchIncluded ? SportyTheme.neon : SportyTheme.ice)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.stepDataOrigin == .appleWatchIncluded ? L10n.string("source.apple_watch") : L10n.string("source.iphone"))
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(viewModel.stepDataOrigin == .appleWatchIncluded ? L10n.string("source.enhanced") : L10n.string("source.motion_only"))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(compactCardBackground)
        }
    }

    // MARK: - Analytics

    private var insightsCard: some View {
        Group {
            if !viewModel.analytics.insightLines.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.string("dashboard.insights"))
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(SportyTheme.textSecondary)
                    ForEach(viewModel.analytics.insightLines, id: \.self) { line in
                        HStack(alignment: .top, spacing: 6) {
                            Circle()
                                .fill(SportyTheme.neon)
                                .frame(width: 4, height: 4)
                                .padding(.top, 5)
                            Text(line)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.88))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(compactCardBackground)
            }
        }
    }

    private var analyticsGrid: some View {
        let a = viewModel.analytics
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            tappableMiniStat(
                title: L10n.string("dashboard.weekly_load"),
                value: "\(a.weeklyLoadScore)",
                subtitle: a.weeklyLoadCaption,
                topic: .weeklyLoad
            )

            if viewModel.hasMeaningfulRingData, let f = a.ringForecast {
                miniStat(
                    title: L10n.string("dashboard.ring_forecast"),
                    value: "\(f.moveProjectedPercent)%",
                    subtitle: L10n.format("dashboard.ring_forecast_subtitle", f.exerciseProjectedPercent)
                )
            }

            if let sleep = a.sleep {
                miniStat(
                    title: L10n.string("dashboard.sleep"),
                    value: MetricFormatting.sleepHours(sleep.hours),
                    subtitle: sleep.qualityNote
                )
            } else if viewModel.usesIPhoneExperience {
                miniStat(
                    title: L10n.string("dashboard.sleep"),
                    value: "—",
                    subtitle: L10n.string("iphone.sleep.grid_hint")
                )
            } else {
                miniStat(
                    title: L10n.string("dashboard.sleep"),
                    value: "—",
                    subtitle: L10n.string("dashboard.no_sleep")
                )
            }

            if let s = a.streaks {
                miniStat(
                    title: L10n.string("dashboard.streaks"),
                    value: "\(s.stepGoalDays)/7",
                    subtitle: L10n.format("dashboard.streaks_subtitle", s.stepGoalTarget, s.workoutDays)
                )
            }
        }
    }

    private var baselinesStrip: some View {
        Group {
            if let b = viewModel.analytics.baselines {
                Button {
                    explainTopic = .baselines
                } label: {
                    HStack(spacing: 0) {
                        baselineChip(L10n.string("baseline.steps"), "\(b.avgSteps7d)")
                        baselineChip(L10n.string("baseline.ex_min"), "\(b.avgExerciseMin7d)")
                        if let hr = b.medianRestingHR {
                            baselineChip(L10n.string("baseline.rhr"), "\(hr)")
                        }
                        if let hrv = b.medianHRVms {
                            baselineChip(L10n.string("baseline.hrv"), MetricFormatting.hrvMilliseconds(hrv))
                        }
                    }
                    .padding(.vertical, 8)
                    .background(compactCardBackground)
                    .overlay(alignment: .topTrailing) {
                        explainBadge
                            .padding(6)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint(L10n.string("explain.tap_hint"))
            }
        }
    }

    private var recoveryLine: some View {
        Group {
            if let note = viewModel.analytics.recoveryBalance {
                Text(note)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(SportyTheme.ice.opacity(0.9))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(compactCardBackground)
            }
        }
    }

    private var workoutBreakdownCard: some View {
        Group {
            let items = viewModel.analytics.workoutBreakdown
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.string("dashboard.workouts_7d_title"))
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(SportyTheme.textSecondary)
                    let maxCount = items.map(\.count).max() ?? 1
                    ForEach(items.prefix(4)) { item in
                        HStack(spacing: 8) {
                            Text(item.name)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                                .frame(minWidth: 44, maxWidth: 96, alignment: .leading)
                            GeometryReader { geo in
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(SportyTheme.neon.opacity(0.85))
                                    .frame(width: geo.size.width * CGFloat(item.count) / CGFloat(maxCount))
                            }
                            .frame(height: 6)
                            Text("\(item.count)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(SportyTheme.textSecondary)
                                .frame(width: 16, alignment: .trailing)
                        }
                    }
                }
                .padding(10)
                .background(compactCardBackground)
            }
        }
    }

    private var highlightsStrip: some View {
        Group {
            if let h = viewModel.analytics.bestWorst {
                HStack(spacing: 8) {
                    highlightPill(L10n.string("highlight.best_steps"), "\(h.bestStepDay) · \(h.bestStepValue)")
                    if let day = h.lowestHRDay, let val = h.lowestHRValue {
                        highlightPill(L10n.string("highlight.lowest_rhr"), "\(day) · \(val)")
                    }
                }
            }
        }
    }

    private var trendsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.string("dashboard.trends_7d"))
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(SportyTheme.textSecondary)
                Spacer()
            }

            Picker(L10n.string("trend.picker"), selection: $trendTab) {
                ForEach(TrendTab.available(for: viewModel.usesIPhoneExperience)) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .controlSize(.small)

            trendChart
                .frame(height: chartHeight)
        }
        .padding(10)
        .background(compactCardBackground)
    }

    @ViewBuilder
    private var trendChart: some View {
        switch trendTab {
        case .steps:
            if viewModel.weeklySteps.isEmpty {
                emptyTrend(L10n.string("trend.no_steps"))
            } else {
                Chart(viewModel.weeklySteps) { day in
                    BarMark(x: .value(L10n.string("chart.day"), day.dayStart, unit: .day), y: .value(L10n.string("chart.steps"), day.steps))
                        .foregroundStyle(SportyTheme.ice.opacity(0.9))
                        .cornerRadius(3)
                }
                .compactChartAxes()
            }
        case .exercise:
            if viewModel.weeklyExercise.isEmpty {
                emptyTrend(L10n.string("trend.no_exercise"))
            } else {
                Chart(viewModel.weeklyExercise) { day in
                    BarMark(x: .value(L10n.string("chart.day"), day.dayStart, unit: .day), y: .value(L10n.string("chart.minutes"), day.minutes))
                        .foregroundStyle(SportyTheme.neon.opacity(0.9))
                        .cornerRadius(3)
                }
                .compactChartAxes()
            }
        case .hr:
            if viewModel.weeklyRestingHR.isEmpty {
                emptyTrend(heartRateTrendMessage(isHRV: false))
            } else {
                Chart(viewModel.weeklyRestingHR) { day in
                    LineMark(x: .value(L10n.string("chart.day"), day.dayStart, unit: .day), y: .value(L10n.string("chart.bpm"), day.bpm))
                        .foregroundStyle(SportyTheme.orangeBurst)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                .compactChartAxes()
                .chartYScale(domain: .automatic(includesZero: false))
            }
        case .hrv:
            if viewModel.weeklyHRV.isEmpty {
                emptyTrend(heartRateTrendMessage(isHRV: true))
            } else {
                Chart(viewModel.weeklyHRV) { day in
                    LineMark(x: .value(L10n.string("chart.day"), day.dayStart, unit: .day), y: .value(L10n.string("chart.ms"), day.ms))
                        .foregroundStyle(SportyTheme.ice)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                .compactChartAxes()
                .chartYScale(domain: .automatic(includesZero: false))
            }
        }
    }

    private func heartRateTrendMessage(isHRV: Bool) -> String {
        switch viewModel.heartRateAvailability {
        case .watchBacked:
            return isHRV ? L10n.string("trend.no_hrv") : L10n.string("trend.no_hr")
        case .unreliable:
            return L10n.string("heartRate.trend.unavailable")
        case .none:
            return L10n.string("heartRate.trend.needs_watch")
        }
    }

    private func emptyTrend(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(SportyTheme.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footerNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(L10n.string("footer.widget_hint"), systemImage: "lock.shield.fill")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.38))
            Text(L10n.string("footer.disclaimer"))
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.32))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }

    // MARK: - Helpers

    private var explainBadge: some View {
        Image(systemName: "info.circle")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.28))
            .padding(8)
    }

    private func tappableMiniStat(title: String, value: String, subtitle: String, topic: DashboardMetricTopic) -> some View {
        Button {
            explainTopic = topic
        } label: {
            miniStat(title: title, value: value, subtitle: subtitle)
                .overlay(alignment: .topTrailing) {
                    explainBadge
                }
        }
        .buttonStyle(.plain)
        .accessibilityHint(L10n.string("explain.tap_hint"))
    }

    private func miniStat(title: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.textSecondary)
            Text(value)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.45))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(compactCardBackground)
    }

    private func baselineChip(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.textSecondary)
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
    }

    private func highlightPill(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.textSecondary)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(compactCardBackground)
    }

    private var energyText: String {
        guard let r = viewModel.rings else { return "—" }
        return "\(Int(round(r.activeEnergyKcal)))/\(Int(round(r.activeEnergyGoalKcal)))"
    }

    private var exerciseText: String {
        guard let r = viewModel.rings else { return "—" }
        return "\(Int(round(r.exerciseMinutes)))/\(Int(round(r.exerciseGoalMinutes)))m"
    }

    private var standText: String {
        guard let r = viewModel.rings else { return "—" }
        return "\(Int(round(r.standHours)))/\(Int(round(r.standGoalHours)))h"
    }

    private func ringTile(title: String, progress: Double, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.textSecondary)
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(min(progress, 1)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 40, height: 40)
            Text(value)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(compactCardBackground)
    }

    private var compactCardBackground: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(Color.white.opacity(0.05))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(SportyTheme.cardStroke, lineWidth: 1)
            )
    }
}

private extension View {
    func compactChartAxes() -> some View {
        chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow))
                    .foregroundStyle(SportyTheme.textSecondary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisValueLabel()
                    .foregroundStyle(SportyTheme.textSecondary)
            }
        }
    }
}
