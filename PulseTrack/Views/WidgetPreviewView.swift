//
//  WidgetPreviewView.swift
//  PulseTrack
//

import SwiftUI

struct WidgetPreviewView: View {
    @ObservedObject var viewModel: DashboardViewModel
    @State private var options = WidgetPreviewOptions()
    @State private var smallMeasuredSize: CGSize = .zero
    @State private var mediumMeasuredSize: CGSize = .zero

    private let smallSize = CGSize(width: 170, height: 170)
    private let mediumSize = CGSize(width: 364, height: 170)

    private var previewData: WidgetPreviewData {
        viewModel.isLoading ? .placeholder : viewModel.widgetPreviewData
    }

    private var smallReport: WidgetFitReport {
        WidgetFitReport.evaluate(
            measured: smallMeasuredSize,
            bounds: smallSize,
            options: options,
            size: .small
        )
    }

    private var mediumReport: WidgetFitReport {
        WidgetFitReport.evaluate(
            measured: mediumMeasuredSize,
            bounds: mediumSize,
            options: options,
            size: .medium
        )
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                if smallReport.status != .fits || mediumReport.status != .fits {
                    overflowSummaryCard
                }
                optionsCard
                previewSection(
                    title: L10n.string("preview.small"),
                    size: smallSize,
                    widgetSize: .small,
                    report: smallReport,
                    measuredSize: $smallMeasuredSize
                )
                previewSection(
                    title: L10n.string("preview.medium"),
                    size: mediumSize,
                    widgetSize: .medium,
                    report: mediumReport,
                    measuredSize: $mediumMeasuredSize
                )
                hintCard
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .background(SportyTheme.backgroundGradient.ignoresSafeArea())
        .accessibilityIdentifier("preview.screen")
        .navigationTitle(L10n.string("preview.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var overflowSummaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L10n.string("preview.overflow.title"), systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.orangeBurst)

            if smallReport.status != .fits {
                Text(overflowMessage(for: smallReport, sizeName: L10n.string("preview.small")))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
            }
            if mediumReport.status != .fits {
                Text(overflowMessage(for: mediumReport, sizeName: L10n.string("preview.medium")))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
            }

            if !combinedSuggestions.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(combinedSuggestions, id: \.self) { key in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                                .foregroundStyle(SportyTheme.neon)
                            Text(L10n.string(key))
                                .foregroundStyle(Color.white.opacity(0.55))
                        }
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(SportyTheme.orangeBurst.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(SportyTheme.orangeBurst.opacity(0.35), lineWidth: 1)
                )
        )
        .padding(.top, 8)
    }

    private var combinedSuggestions: [String] {
        var keys: [String] = []
        var seen = Set<String>()
        for key in smallReport.suggestionKeys + mediumReport.suggestionKeys where seen.insert(key).inserted {
            keys.append(key)
        }
        return keys
    }

    private func overflowMessage(for report: WidgetFitReport, sizeName: String) -> String {
        switch report.status {
        case .fits:
            return ""
        case .tight:
            return L10n.format("preview.overflow.tight", sizeName)
        case .overflows:
            let points = max(report.overflowHeight, report.overflowWidth)
            return L10n.format("preview.overflow.message", points, sizeName)
        }
    }

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.string("widget.config.description"))
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.textSecondary)

            Group {
                optionToggle(L10n.string("widget.config.show_readiness"), isOn: $options.showReadiness)
                optionToggle(L10n.string("widget.config.show_headline"), isOn: $options.showHeadline)
                optionToggle(L10n.string("widget.config.show_sleep"), description: L10n.string("widget.config.show_sleep_desc"), isOn: $options.showSleep)
                optionToggle(L10n.string("widget.config.show_steps"), description: L10n.string("widget.config.show_steps_desc"), isOn: $options.showSteps)
                optionToggle(L10n.string("widget.config.show_resting_hr"), description: L10n.string("widget.config.show_resting_hr_desc"), isOn: $options.showRestingHR)
                optionToggle(L10n.string("widget.config.show_hrv"), description: L10n.string("widget.config.show_hrv_desc"), isOn: $options.showHRV)
                optionToggle(L10n.string("widget.config.show_workouts"), description: L10n.string("widget.config.show_workouts_desc"), isOn: $options.showWorkouts)
                optionToggle(L10n.string("widget.config.show_distance"), description: L10n.string("widget.config.show_distance_desc"), isOn: $options.showDistance)
                optionToggle(L10n.string("widget.config.show_exercise"), description: L10n.string("widget.config.show_exercise_desc"), isOn: $options.showExerciseMinutes)
                optionToggle(L10n.string("widget.config.show_rings"), isOn: $options.showRings)
            }

            if options.showRings {
                optionToggle(
                    L10n.string("widget.config.show_ring_labels"),
                    description: L10n.string("widget.config.show_ring_labels_desc"),
                    isOn: $options.showRingLabels
                )
                .padding(.leading, 8)
            }

            Text(L10n.string("preview.size_note"))
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.38))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 14, weight: .medium, design: .rounded))
        .foregroundStyle(.white)
        .tint(SportyTheme.neon)
        .padding(14)
        .background(previewCardBackground)
    }

    private func optionToggle(_ title: String, description: String? = nil, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Toggle(title, isOn: isOn)
            if let description {
                Text(description)
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.42))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func previewSection(
        title: String,
        size: CGSize,
        widgetSize: WidgetPreviewSize,
        report: WidgetFitReport,
        measuredSize: Binding<CGSize>
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(SportyTheme.textSecondary)
                Spacer()
                statusBadge(for: report)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                WidgetPreviewFrame(width: size.width, height: size.height, measuredSize: measuredSize) {
                    WidgetPreviewContentView(data: previewData, options: options, size: widgetSize)
                }
            }

            if report.status != .fits {
                Text(overflowMessage(for: report, sizeName: title))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(SportyTheme.orangeBurst.opacity(0.9))
            }
        }
        .accessibilityIdentifier(widgetSize.isMedium ? "preview.medium" : "preview.small")
    }

    @ViewBuilder
    private func statusBadge(for report: WidgetFitReport) -> some View {
        switch report.status {
        case .fits:
            Label(L10n.string("preview.fit.ok"), systemImage: "checkmark.circle.fill")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.neon)
        case .tight:
            Label(L10n.string("preview.fit.tight"), systemImage: "minus.circle.fill")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.55))
        case .overflows:
            Label(L10n.string("preview.fit.clip"), systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(SportyTheme.orangeBurst)
        }
    }

    private var hintCard: some View {
        Label(L10n.string("preview.hint"), systemImage: "hand.tap.fill")
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.55))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(previewCardBackground)
    }

    private var previewCardBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.white.opacity(0.05))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(SportyTheme.cardStroke, lineWidth: 1))
    }
}

#Preview {
    NavigationStack {
        WidgetPreviewView(viewModel: DashboardViewModel(activityService: MockActivityDataService()))
    }
    .preferredColorScheme(.dark)
}
