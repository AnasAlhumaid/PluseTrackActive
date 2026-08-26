//
//  PulseTrackWidget.swift
//  ActivityWidgetExtension
//

import AppIntents
import SwiftUI
import WidgetKit

private enum L10n {
    static func string(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }

    static func format(_ key: String, _ args: CVarArg...) -> String {
        let format = NSLocalizedString(key, comment: "")
        guard !args.isEmpty else { return format }
        return withVaList(args) { pointer in
            NSString(format: format, locale: Locale.current, arguments: pointer) as String
        }
    }
}

private enum Keys {
    static let readiness = "widget.readiness"
    static let headline = "widget.headline"
    static let moveProgress = "widget.moveProgress"
    static let exerciseProgress = "widget.exerciseProgress"
    static let standProgress = "widget.standProgress"
    static let todaySteps = "widget.todaySteps"
    static let hasSleep = "widget.hasSleep"
    static let sleepHours = "widget.sleepHours"
    static let sleepNote = "widget.sleepNote"
    static let hasRestingHR = "widget.hasRestingHR"
    static let restingHR = "widget.restingHR"
    static let hasHRV = "widget.hasHRV"
    static let hrvMs = "widget.hrvMs"
    static let workoutsLast7 = "widget.workoutsLast7"
    static let hasDistance = "widget.hasDistance"
    static let distanceKm = "widget.distanceKm"
    static let exerciseMinutesToday = "widget.exerciseMinutesToday"
    static let updatedAt = "widget.updatedAt"
}

private let suiteName = SharedAppGroup.suiteName

struct PulseTrackWidget: Widget {
    let kind: String = "PulseTrackWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: PulseTrackWidgetIntent.self, provider: Provider()) { entry in
            PulseTrackWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetBackgroundView()
                }
        }
        .configurationDisplayName(L10n.string("widget.display_name"))
        .description(L10n.string("widget.description"))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        sampleEntry(configuration: PulseTrackWidgetIntent())
    }

    func snapshot(for configuration: PulseTrackWidgetIntent, in context: Context) async -> Entry {
        loadEntry(configuration: configuration)
    }

    func timeline(for configuration: PulseTrackWidgetIntent, in context: Context) async -> Timeline<Entry> {
        let entry = loadEntry(configuration: configuration)
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
        return Timeline(entries: [entry], policy: .after(next))
    }

    private func sampleEntry(configuration: PulseTrackWidgetIntent) -> Entry {
        Entry(
            date: Date(),
            readiness: 82,
            readinessText: "82",
            headline: L10n.string("readiness.v2.tier.good"),
            confidenceLabel: L10n.string("readiness.v2.confidence.high"),
            hasReadinessScore: true,
            move: 0.72,
            exercise: 0.55,
            stand: 0.88,
            todaySteps: 8_432,
            sleepHours: 7.4,
            sleepNote: L10n.string("sleep.solid"),
            restingHR: 58,
            hrvMs: 42,
            workoutsLast7: 4,
            distanceKm: 5.2,
            exerciseMinutesToday: 36,
            updatedAt: Date(),
            isPlaceholder: false,
            configuration: configuration
        )
    }

    private func loadEntry(configuration: PulseTrackWidgetIntent) -> Entry {
        let snap = WidgetSharedSnapshot.load(from: suiteName)
        return Entry(
            date: Date(),
            readiness: snap.readiness,
            readinessText: snap.readinessText,
            headline: resolvedHeadline(snap),
            confidenceLabel: snap.confidenceKey.map { L10n.string($0) },
            hasReadinessScore: snap.hasReadinessScore,
            move: snap.move,
            exercise: snap.exercise,
            stand: snap.stand,
            todaySteps: snap.todaySteps,
            sleepHours: snap.sleepHours,
            sleepNote: snap.sleepNote,
            restingHR: snap.restingHR,
            hrvMs: snap.hrvMs,
            workoutsLast7: snap.workoutsLast7,
            distanceKm: snap.distanceKm,
            exerciseMinutesToday: snap.exerciseMinutesToday,
            updatedAt: snap.updatedAt,
            isPlaceholder: snap.isPlaceholder,
            configuration: configuration
        )
    }

    private func resolvedHeadline(_ snap: WidgetSharedSnapshot) -> String {
        if !snap.hasReadinessScore, (snap.algorithmVersion ?? 1) >= 2 {
            return snap.headline.isEmpty ? L10n.string("readiness.v2.confidence.unavailable") : snap.headline
        }
        return snap.headline.isEmpty ? L10n.string("widget.open_app") : snap.headline
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let readiness: Int
    let readinessText: String
    let headline: String
    let confidenceLabel: String?
    let hasReadinessScore: Bool
    let move: Double
    let exercise: Double
    let stand: Double
    let todaySteps: Int
    let sleepHours: Double?
    let sleepNote: String?
    let restingHR: Double?
    let hrvMs: Double?
    let workoutsLast7: Int
    let distanceKm: Double?
    let exerciseMinutesToday: Double
    let updatedAt: Date?
    let isPlaceholder: Bool
    let configuration: PulseTrackWidgetIntent
}

// MARK: - Entry view

struct PulseTrackWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: Entry

    private var config: PulseTrackWidgetIntent { entry.configuration }
    private var isMedium: Bool { family == .systemMedium }

    private var density: WidgetLayoutDensity {
        WidgetLayoutDensity.make(blockCount: config.enabledBlockCount, isMedium: isMedium)
    }

    private var resolvedLayoutDirection: LayoutDirection {
        guard let code = Locale.current.language.languageCode?.identifier else {
            return .leftToRight
        }
        return Locale.characterDirection(forLanguage: code) == .rightToLeft ? .rightToLeft : .leftToRight
    }

    var body: some View {
        Group {
            if !config.hasVisibleContent {
                emptyConfigurationLayout
            } else if isMedium {
                mediumLayout
            } else {
                smallLayout
            }
        }
        .environment(\.layoutDirection, resolvedLayoutDirection)
    }

    private var emptyConfigurationLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetBrandRow(isMedium: isMedium)
            Spacer(minLength: 0)
            Text(L10n.string("widget.config.empty_hint"))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(density.padding)
    }

    private var smallLayout: some View {
        VStack(alignment: .leading, spacing: density.rowSpacing) {
            HStack {
                WidgetBrandRow(isMedium: false)
                Spacer(minLength: 0)
                if config.showReadiness {
                    Text(L10n.string("widget.readiness"))
                        .font(.system(size: density.captionSize, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }

            if config.showReadiness {
                Text(entry.readinessText)
                    .font(.system(size: density.readinessSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }

                    if config.showHeadline {
                        Text(entry.headline)
                            .font(.system(size: density.headlineSize, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(density.headlineLines)
                            .minimumScaleFactor(0.8)
                        if let confidence = entry.confidenceLabel, !config.showReadiness {
                            Text(confidence)
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                        }
                    }

            metricTilesGrid

            Spacer(minLength: 0)

            if config.showRings {
                WidgetRingRow(
                    move: entry.move,
                    exercise: entry.exercise,
                    stand: entry.stand,
                    showLabels: config.effectiveRingLabels(isMedium: false),
                    compact: true,
                    density: density
                )
            }

            widgetSyncFooter
        }
        .padding(density.padding)
    }

    private var mediumLayout: some View {
        HStack(alignment: .top, spacing: 10) {
            if leftColumnActive {
                VStack(alignment: .leading, spacing: density.rowSpacing) {
                    WidgetBrandRow(isMedium: true)

                    if config.showReadiness {
                        Text(entry.readinessText)
                            .font(.system(size: density.readinessSize, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text(L10n.string("widget.readiness"))
                            .font(.system(size: density.captionSize, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.55))
                        if let confidence = entry.confidenceLabel {
                            Text(confidence)
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.7))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }

                    leftMetricTiles

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if rightColumnActive {
                VStack(alignment: .leading, spacing: density.rowSpacing) {
                    if !leftColumnActive {
                        WidgetBrandRow(isMedium: true)
                    }

                    if config.showHeadline {
                        Text(entry.headline)
                            .font(.system(size: density.headlineSize, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(density.headlineLines)
                            .minimumScaleFactor(0.85)
                    }

                    rightMetricTiles

                    if config.showRings {
                        WidgetRingRow(
                            move: entry.move,
                            exercise: entry.exercise,
                            stand: entry.stand,
                            showLabels: config.effectiveRingLabels(isMedium: true),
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
        .overlay(alignment: .bottomTrailing) {
            widgetSyncFooter
        }
    }

    private var widgetSyncFooter: some View {
        Text(WidgetSyncFormatter.label(updatedAt: entry.updatedAt, isPlaceholder: entry.isPlaceholder))
            .font(.system(size: max(density.captionSize - 1, 7), weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(0.38))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private var leftColumnActive: Bool {
        config.showReadiness || leftMetricCount > 0
    }

    private var rightColumnActive: Bool {
        config.showHeadline || rightMetricCount > 0 || config.showRings
    }

    private var leftMetricCount: Int {
        [config.showSteps, config.showRestingHR, config.showHRV, config.showWorkouts, config.showDistance, config.showExerciseMinutes].filter { $0 }.count
    }

    private var rightMetricCount: Int {
        [config.showSleep].filter { $0 }.count
    }

    @ViewBuilder
    private var metricTilesGrid: some View {
        let tiles = smallMetricTiles
        if !tiles.isEmpty {
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)],
                spacing: 4
            ) {
                ForEach(tiles, id: \.id) { tile in
                    WidgetMetricTile(tile: tile, density: density)
                }
            }
        }
    }

    @ViewBuilder
    private var leftMetricTiles: some View {
        VStack(alignment: .leading, spacing: 4) {
            if config.showSteps {
                WidgetMetricTile(
                    tile: .init(id: "steps", icon: "figure.walk", tint: WidgetColors.ice, title: L10n.string("widget.steps.title"), value: entry.todaySteps.formatted(.number.grouping(.automatic))),
                    density: density
                )
            }
            if config.showRestingHR {
                WidgetMetricTile(
                    tile: .init(id: "rhr", icon: "heart.fill", tint: WidgetColors.orange, title: L10n.string("widget.rhr.title"), value: entry.restingHR.map { L10n.format("widget.rhr.value", $0) } ?? "—"),
                    density: density
                )
            }
            if config.showHRV {
                WidgetMetricTile(
                    tile: .init(id: "hrv", icon: "waveform.path.ecg", tint: WidgetColors.neon, title: L10n.string("widget.hrv.title"), value: entry.hrvMs.map { L10n.format("widget.hrv.value", $0) } ?? "—"),
                    density: density
                )
            }
            if config.showWorkouts {
                WidgetMetricTile(
                    tile: .init(id: "workouts", icon: "figure.run", tint: WidgetColors.neon, title: L10n.string("widget.workouts.title"), value: L10n.format("widget.workouts.value", entry.workoutsLast7)),
                    density: density
                )
            }
            if config.showDistance {
                WidgetMetricTile(
                    tile: .init(id: "distance", icon: "map.fill", tint: WidgetColors.ice, title: L10n.string("widget.distance.title"), value: entry.distanceKm.map { L10n.format("widget.distance.value", $0) } ?? "—"),
                    density: density
                )
            }
            if config.showExerciseMinutes {
                WidgetMetricTile(
                    tile: .init(id: "exercise", icon: "flame.fill", tint: WidgetColors.orange, title: L10n.string("widget.exercise.title"), value: L10n.format("widget.exercise.value", Int(entry.exerciseMinutesToday.rounded()))),
                    density: density
                )
            }
        }
    }

    @ViewBuilder
    private var rightMetricTiles: some View {
        if config.showSleep {
            WidgetSleepBlock(
                hours: entry.sleepHours,
                note: entry.sleepNote,
                density: density,
                showNote: density != .compact
            )
        }
    }

    private var smallMetricTiles: [WidgetMetricTileModel] {
        var tiles: [WidgetMetricTileModel] = []
        if config.showSleep {
            tiles.append(.init(
                id: "sleep",
                icon: "moon.zzz.fill",
                tint: WidgetColors.sleep,
                title: L10n.string("widget.sleep.title"),
                value: entry.sleepHours.map { L10n.format("widget.sleep.short", $0) } ?? "—"
            ))
        }
        if config.showSteps {
            tiles.append(.init(
                id: "steps",
                icon: "figure.walk",
                tint: WidgetColors.ice,
                title: L10n.string("widget.steps.title"),
                value: entry.todaySteps.formatted(.number.grouping(.automatic))
            ))
        }
        if config.showRestingHR {
            tiles.append(.init(
                id: "rhr",
                icon: "heart.fill",
                tint: WidgetColors.orange,
                title: L10n.string("widget.rhr.title"),
                value: entry.restingHR.map { L10n.format("widget.rhr.value", $0) } ?? "—"
            ))
        }
        if config.showHRV {
            tiles.append(.init(
                id: "hrv",
                icon: "waveform.path.ecg",
                tint: WidgetColors.neon,
                title: L10n.string("widget.hrv.title"),
                value: entry.hrvMs.map { L10n.format("widget.hrv.value", $0) } ?? "—"
            ))
        }
        if config.showWorkouts {
            tiles.append(.init(
                id: "workouts",
                icon: "figure.run",
                tint: WidgetColors.neon,
                title: L10n.string("widget.workouts.title"),
                value: L10n.format("widget.workouts.value", entry.workoutsLast7)
            ))
        }
        if config.showDistance {
            tiles.append(.init(
                id: "distance",
                icon: "map.fill",
                tint: WidgetColors.ice,
                title: L10n.string("widget.distance.title"),
                value: entry.distanceKm.map { L10n.format("widget.distance.value", $0) } ?? "—"
            ))
        }
        if config.showExerciseMinutes {
            tiles.append(.init(
                id: "exercise",
                icon: "flame.fill",
                tint: WidgetColors.orange,
                title: L10n.string("widget.exercise.title"),
                value: L10n.format("widget.exercise.value", Int(entry.exerciseMinutesToday.rounded()))
            ))
        }
        return tiles
    }
}

// MARK: - Layout density

private enum WidgetLayoutDensity {
    case spacious
    case regular
    case compact

    var padding: CGFloat {
        switch self {
        case .spacious: return 14
        case .regular: return 12
        case .compact: return 10
        }
    }

    var rowSpacing: CGFloat {
        switch self {
        case .spacious: return 8
        case .regular: return 6
        case .compact: return 4
        }
    }

    var readinessSize: CGFloat {
        switch self {
        case .spacious: return 48
        case .regular: return 42
        case .compact: return 34
        }
    }

    var headlineSize: CGFloat {
        switch self {
        case .spacious: return 14
        case .regular: return 12
        case .compact: return 10
        }
    }

    var headlineLines: Int {
        switch self {
        case .spacious: return 3
        case .regular: return 2
        case .compact: return 1
        }
    }

    var captionSize: CGFloat {
        switch self {
        case .spacious: return 10
        case .regular: return 9
        case .compact: return 8
        }
    }

    var tileTitleSize: CGFloat {
        switch self {
        case .spacious: return 9
        case .regular: return 8
        case .compact: return 7
        }
    }

    var tileValueSize: CGFloat {
        switch self {
        case .spacious: return 12
        case .regular: return 11
        case .compact: return 10
        }
    }

    static func make(blockCount: Int, isMedium: Bool) -> WidgetLayoutDensity {
        if isMedium {
            switch blockCount {
            case ...3: return .spacious
            case 4...6: return .regular
            default: return .compact
            }
        } else {
            switch blockCount {
            case ...2: return .spacious
            case 3...4: return .regular
            default: return .compact
            }
        }
    }
}

// MARK: - Components

private enum WidgetColors {
    static let neon = Color(red: 0.18, green: 1.0, blue: 0.62)
    static let orange = Color(red: 1.0, green: 0.45, blue: 0.12)
    static let ice = Color(red: 0.55, green: 0.82, blue: 1.0)
    static let sleep = Color(red: 0.62, green: 0.55, blue: 1.0)
}

private struct WidgetMetricTileModel: Identifiable {
    let id: String
    let icon: String
    let tint: Color
    let title: String
    let value: String
}

private struct WidgetBrandRow: View {
    let isMedium: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "bolt.heart.fill")
                .font(.system(size: isMedium ? 14 : 12, weight: .bold))
                .foregroundStyle(WidgetColors.neon)
            Text(L10n.string("app.name"))
                .font(.system(size: isMedium ? 14 : 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
        }
    }
}

private struct WidgetMetricTile: View {
    let tile: WidgetMetricTileModel
    let density: WidgetLayoutDensity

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

private struct WidgetSleepBlock: View {
    let hours: Double?
    let note: String?
    let density: WidgetLayoutDensity
    let showNote: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: density.tileValueSize + 1, weight: .semibold))
                .foregroundStyle(WidgetColors.sleep)

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.string("widget.sleep.title"))
                    .font(.system(size: density.tileTitleSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                if let hours, let note, showNote {
                    Text(L10n.format("widget.sleep.value", hours, note))
                        .font(.system(size: density.tileValueSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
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

private struct WidgetRingRow: View {
    let move: Double
    let exercise: Double
    let stand: Double
    let showLabels: Bool
    let compact: Bool
    let density: WidgetLayoutDensity

    var body: some View {
        HStack(spacing: compact ? 4 : 8) {
            WidgetRingItem(progress: move, color: WidgetColors.orange, title: L10n.string("widget.ring.move"), caption: L10n.string("widget.ring.move_desc"), showLabels: showLabels, compact: compact, density: density)
            WidgetRingItem(progress: exercise, color: WidgetColors.neon, title: L10n.string("widget.ring.ex"), caption: L10n.string("widget.ring.ex_desc"), showLabels: showLabels, compact: compact, density: density)
            WidgetRingItem(progress: stand, color: WidgetColors.ice, title: L10n.string("widget.ring.stand"), caption: L10n.string("widget.ring.stand_desc"), showLabels: showLabels, compact: compact, density: density)
        }
    }
}

private struct WidgetRingItem: View {
    let progress: Double
    let color: Color
    let title: String
    let caption: String
    let showLabels: Bool
    let compact: Bool
    let density: WidgetLayoutDensity

    private var ringSize: CGFloat {
        if compact { return density == .compact ? 26 : 30 }
        return density == .compact ? 32 : 36
    }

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
                Text(title)
                    .font(.system(size: compact ? 7 : 8, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.system(size: compact ? 6 : 7, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                if !compact && density != .compact {
                    Text(caption)
                        .font(.system(size: 6, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.35))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct WidgetBackgroundView: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color(red: 0.06, green: 0.09, blue: 0.14),
                Color(red: 0.02, green: 0.04, blue: 0.07),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
