//
//  WidgetPreviewContentView.swift
//  PulseTrack
//

import SwiftUI

struct WidgetPreviewContentView: View {
    let data: WidgetPreviewData
    let options: WidgetPreviewOptions
    let size: WidgetPreviewSize

    private var isMedium: Bool { size.isMedium }

    private var density: PreviewWidgetDensity {
        PreviewWidgetDensity.make(blockCount: options.enabledBlockCount, isMedium: isMedium)
    }

    var body: some View {
        ZStack {
            WidgetPreviewBackgroundView()

            Group {
                if !options.hasVisibleContent {
                    emptyConfigurationLayout
                } else if isMedium {
                    mediumLayout
                } else {
                    smallLayout
                }
            }
        }
    }

    private var emptyConfigurationLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            PreviewBrandRow(isMedium: isMedium)
            Spacer(minLength: 0)
            Text(L10n.string("widget.config.empty_hint"))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(density.padding)
    }

    private var smallLayout: some View {
        VStack(alignment: .leading, spacing: density.rowSpacing) {
            HStack {
                PreviewBrandRow(isMedium: false)
                Spacer()
                if options.showReadiness {
                    Text(L10n.string("widget.readiness"))
                        .font(.system(size: density.captionSize, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }

            if options.showReadiness {
                Text(data.readiness.map { "\($0)" } ?? "--")
                    .font(.system(size: density.readinessSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }

            if options.showHeadline {
                Text(data.headline)
                    .font(.system(size: density.headlineSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(density.headlineLines)
                    .minimumScaleFactor(0.8)
            }

            if !smallMetricTiles.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                    ForEach(smallMetricTiles, id: \.id) { tile in
                        PreviewMetricTile(tile: tile, density: density)
                    }
                }
            }

            Spacer(minLength: 0)

            if options.showRings {
                PreviewRingRow(
                    move: data.move,
                    exercise: data.exercise,
                    stand: data.stand,
                    showLabels: options.effectiveRingLabels(isMedium: false),
                    compact: true,
                    density: density
                )
            }
        }
        .padding(density.padding)
    }

    private var mediumLayout: some View {
        HStack(alignment: .top, spacing: 10) {
            if leftColumnActive {
                VStack(alignment: .leading, spacing: density.rowSpacing) {
                    PreviewBrandRow(isMedium: true)
                    if options.showReadiness {
                        Text(data.readiness.map { "\($0)" } ?? "--")
                            .font(.system(size: density.readinessSize, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(L10n.string("widget.readiness"))
                            .font(.system(size: density.captionSize, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    leftMetricTiles
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if rightColumnActive {
                VStack(alignment: .leading, spacing: density.rowSpacing) {
                    if !leftColumnActive { PreviewBrandRow(isMedium: true) }
                    if options.showHeadline {
                        Text(data.headline)
                            .font(.system(size: density.headlineSize, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(density.headlineLines)
                            .minimumScaleFactor(0.85)
                    }
                    if options.showSleep {
                        PreviewSleepBlock(hours: data.sleepHours, note: data.sleepNote, density: density, showNote: density != .compact)
                    }
                    if options.showRings {
                        PreviewRingRow(
                            move: data.move,
                            exercise: data.exercise,
                            stand: data.stand,
                            showLabels: options.effectiveRingLabels(isMedium: true),
                            compact: density == .compact,
                            density: density
                        )
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(density.padding)
    }

    private var leftColumnActive: Bool {
        options.showReadiness || [options.showSteps, options.showRestingHR, options.showHRV, options.showWorkouts, options.showDistance, options.showExerciseMinutes].contains(true)
    }

    private var rightColumnActive: Bool {
        options.showHeadline || options.showSleep || options.showRings
    }

    @ViewBuilder
    private var leftMetricTiles: some View {
        VStack(alignment: .leading, spacing: 4) {
            if options.showSteps {
                PreviewMetricTile(tile: .init(id: "steps", icon: "figure.walk", tint: SportyTheme.ice, title: L10n.string("widget.steps.title"), value: data.todaySteps.formatted(.number.grouping(.automatic))), density: density)
            }
            if options.showRestingHR {
                PreviewMetricTile(tile: .init(id: "rhr", icon: "heart.fill", tint: SportyTheme.orangeBurst, title: L10n.string("widget.rhr.title"), value: data.restingHR.map { L10n.format("widget.rhr.value", $0) } ?? "—"), density: density)
            }
            if options.showHRV {
                PreviewMetricTile(tile: .init(id: "hrv", icon: "waveform.path.ecg", tint: SportyTheme.neon, title: L10n.string("widget.hrv.title"), value: data.hrvMs.map { L10n.format("widget.hrv.value", $0) } ?? "—"), density: density)
            }
            if options.showWorkouts {
                PreviewMetricTile(tile: .init(id: "workouts", icon: "figure.run", tint: SportyTheme.neon, title: L10n.string("widget.workouts.title"), value: L10n.format("widget.workouts.value", data.workoutsLast7)), density: density)
            }
            if options.showDistance {
                PreviewMetricTile(tile: .init(id: "distance", icon: "map.fill", tint: SportyTheme.ice, title: L10n.string("widget.distance.title"), value: data.distanceKm.map { L10n.format("widget.distance.value", $0) } ?? "—"), density: density)
            }
            if options.showExerciseMinutes {
                PreviewMetricTile(tile: .init(id: "exercise", icon: "flame.fill", tint: SportyTheme.orangeBurst, title: L10n.string("widget.exercise.title"), value: L10n.format("widget.exercise.value", Int(data.exerciseMinutesToday.rounded()))), density: density)
            }
        }
    }

    private var smallMetricTiles: [PreviewMetricTileModel] {
        var tiles: [PreviewMetricTileModel] = []
        if options.showSleep {
            tiles.append(.init(id: "sleep", icon: "moon.zzz.fill", tint: Color(red: 0.62, green: 0.55, blue: 1.0), title: L10n.string("widget.sleep.title"), value: data.sleepHours.map { L10n.format("widget.sleep.short", $0) } ?? "—"))
        }
        if options.showSteps {
            tiles.append(.init(id: "steps", icon: "figure.walk", tint: SportyTheme.ice, title: L10n.string("widget.steps.title"), value: data.todaySteps.formatted(.number.grouping(.automatic))))
        }
        if options.showRestingHR {
            tiles.append(.init(id: "rhr", icon: "heart.fill", tint: SportyTheme.orangeBurst, title: L10n.string("widget.rhr.title"), value: data.restingHR.map { L10n.format("widget.rhr.value", $0) } ?? "—"))
        }
        if options.showHRV {
            tiles.append(.init(id: "hrv", icon: "waveform.path.ecg", tint: SportyTheme.neon, title: L10n.string("widget.hrv.title"), value: data.hrvMs.map { L10n.format("widget.hrv.value", $0) } ?? "—"))
        }
        if options.showWorkouts {
            tiles.append(.init(id: "workouts", icon: "figure.run", tint: SportyTheme.neon, title: L10n.string("widget.workouts.title"), value: L10n.format("widget.workouts.value", data.workoutsLast7)))
        }
        if options.showDistance {
            tiles.append(.init(id: "distance", icon: "map.fill", tint: SportyTheme.ice, title: L10n.string("widget.distance.title"), value: data.distanceKm.map { L10n.format("widget.distance.value", $0) } ?? "—"))
        }
        if options.showExerciseMinutes {
            tiles.append(.init(id: "exercise", icon: "flame.fill", tint: SportyTheme.orangeBurst, title: L10n.string("widget.exercise.title"), value: L10n.format("widget.exercise.value", Int(data.exerciseMinutesToday.rounded()))))
        }
        return tiles
    }
}

// MARK: - Preview layout helpers (mirrors widget extension)

private struct PreviewMetricTileModel: Identifiable {
    let id: String
    let icon: String
    let tint: Color
    let title: String
    let value: String
}

private struct PreviewBrandRow: View {
    let isMedium: Bool
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "bolt.heart.fill")
                .font(.system(size: isMedium ? 14 : 12, weight: .bold))
                .foregroundStyle(SportyTheme.neon)
            Text(L10n.string("app.name"))
                .font(.system(size: isMedium ? 14 : 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
        }
    }
}

private struct PreviewMetricTile: View {
    let tile: PreviewMetricTileModel
    let density: PreviewWidgetDensity

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: tile.icon)
                .font(.system(size: density.tileValueSize, weight: .semibold))
                .foregroundStyle(tile.tint)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(tile.title)
                    .font(.system(size: density.tileTitleSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                Text(tile.value)
                    .font(.system(size: density.tileValueSize, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct PreviewSleepBlock: View {
    let hours: Double?
    let note: String?
    let density: PreviewWidgetDensity
    let showNote: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: density.tileValueSize + 1, weight: .semibold))
                .foregroundStyle(Color(red: 0.62, green: 0.55, blue: 1.0))
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string("widget.sleep.title"))
                    .font(.system(size: density.tileTitleSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                if let hours, let note, showNote {
                    Text(L10n.format("widget.sleep.value", hours, note))
                        .font(.system(size: density.tileValueSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                } else if let hours {
                    Text(L10n.format("widget.sleep.short", hours))
                        .font(.system(size: density.tileValueSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                } else {
                    Text(L10n.string("dashboard.no_sleep"))
                        .font(.system(size: density.tileValueSize, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
        }
    }
}

private struct PreviewRingRow: View {
    let move, exercise, stand: Double
    let showLabels, compact: Bool
    let density: PreviewWidgetDensity

    var body: some View {
        HStack(spacing: compact ? 4 : 8) {
            PreviewRingItem(progress: move, color: SportyTheme.orangeBurst, title: L10n.string("widget.ring.move"), caption: L10n.string("widget.ring.move_desc"), showLabels: showLabels, compact: compact, density: density)
            PreviewRingItem(progress: exercise, color: SportyTheme.neon, title: L10n.string("widget.ring.ex"), caption: L10n.string("widget.ring.ex_desc"), showLabels: showLabels, compact: compact, density: density)
            PreviewRingItem(progress: stand, color: SportyTheme.ice, title: L10n.string("widget.ring.stand"), caption: L10n.string("widget.ring.stand_desc"), showLabels: showLabels, compact: compact, density: density)
        }
    }
}

private struct PreviewRingItem: View {
    let progress: Double
    let color: Color
    let title, caption: String
    let showLabels, compact: Bool
    let density: PreviewWidgetDensity

    private var ringSize: CGFloat { compact ? (density == .compact ? 26 : 30) : (density == .compact ? 32 : 36) }

    var body: some View {
        VStack(spacing: compact ? 2 : 3) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.12), lineWidth: compact ? 4 : 5)
                Circle()
                    .trim(from: 0, to: CGFloat(min(progress, 1)))
                    .stroke(color, style: StrokeStyle(lineWidth: compact ? 4 : 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: ringSize, height: ringSize)
            if showLabels {
                Text(title).font(.system(size: compact ? 7 : 8, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.65)
                Text("\(Int((progress * 100).rounded()))%").font(.system(size: compact ? 6 : 7, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.45))
                if !compact && density != .compact {
                    Text(caption).font(.system(size: 6, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.35)).lineLimit(2).multilineTextAlignment(.center)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct WidgetPreviewBackgroundView: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.06, green: 0.09, blue: 0.14), Color(red: 0.02, green: 0.04, blue: 0.07)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct WidgetPreviewFrame<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    @Binding var measuredSize: CGSize
    @ViewBuilder var content: () -> Content

    private var isOverflowing: Bool {
        measuredSize.height > height + 3 || measuredSize.width > width + 3
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            content()
                .fixedSize(horizontal: true, vertical: true)
                .background {
                    GeometryReader { geo in
                        Color.clear
                            .preference(key: WidgetMeasuredSizeKey.self, value: geo.size)
                    }
                }
                .hidden()
                .allowsHitTesting(false)

            content()
                .frame(width: width, height: height, alignment: .topLeading)
                .clipped()
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(isOverflowing ? SportyTheme.orangeBurst.opacity(0.95) : Color.white.opacity(0.12), lineWidth: isOverflowing ? 2 : 1)
        }
        .overlay(alignment: .topTrailing) {
            if isOverflowing {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(SportyTheme.orangeBurst)
                    .padding(8)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
        .onPreferenceChange(WidgetMeasuredSizeKey.self) { measuredSize = $0 }
    }
}

private struct WidgetMeasuredSizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero

    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        value = CGSize(width: max(value.width, next.width), height: max(value.height, next.height))
    }
}
