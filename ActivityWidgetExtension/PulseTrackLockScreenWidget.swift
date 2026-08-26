//
//  PulseTrackLockScreenWidget.swift
//  ActivityWidgetExtension
//

import SwiftUI
import WidgetKit

private enum LockL10n {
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

private let lockSuiteName = SharedAppGroup.suiteName

struct PulseTrackLockScreenWidget: Widget {
    let kind: String = "PulseTrackLockWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LockScreenProvider()) { entry in
            PulseTrackLockScreenWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    AccessoryWidgetBackground()
                }
        }
        .configurationDisplayName(LockL10n.string("lock_widget.display_name"))
        .description(LockL10n.string("lock_widget.description"))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockScreenEntry: TimelineEntry {
    let date: Date
    let readiness: Int
    let readinessText: String
    let headline: String
    let todaySteps: Int
    let dailyStepGoal: Int
    let usesIPhoneMode: Bool
    let hasReadinessScore: Bool

    var stepProgress: Double {
        guard dailyStepGoal > 0 else { return 0 }
        return min(Double(todaySteps) / Double(dailyStepGoal), 1.0)
    }
}

struct LockScreenProvider: TimelineProvider {
    func placeholder(in context: Context) -> LockScreenEntry {
        LockScreenEntry(date: Date(), readiness: 82, readinessText: "82", headline: LockL10n.string("readiness.v2.tier.good"), todaySteps: 8_432, dailyStepGoal: 10_000, usesIPhoneMode: true, hasReadinessScore: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (LockScreenEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LockScreenEntry>) -> Void) {
        let entry = loadEntry()
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func loadEntry() -> LockScreenEntry {
        let snap = WidgetSharedSnapshot.load(from: lockSuiteName)
        let headline: String
        if snap.isPlaceholder || snap.headline.isEmpty {
            headline = LockL10n.string("widget.open_app")
        } else {
            headline = snap.headline
        }
        return LockScreenEntry(
            date: Date(),
            readiness: snap.readiness,
            readinessText: snap.readinessText,
            headline: headline,
            todaySteps: snap.todaySteps,
            dailyStepGoal: snap.dailyStepGoal,
            usesIPhoneMode: snap.usesIPhoneMode,
            hasReadinessScore: snap.hasReadinessScore
        )
    }
}

struct PulseTrackLockScreenWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: LockScreenEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                circularLayout
            case .accessoryRectangular:
                rectangularLayout
            case .accessoryInline:
                inlineLayout
            default:
                circularLayout
            }
        }
        .environment(\.layoutDirection, lockLayoutDirection)
    }

    private var lockLayoutDirection: LayoutDirection {
        guard let code = Locale.current.language.languageCode?.identifier else {
            return .leftToRight
        }
        return Locale.characterDirection(forLanguage: code) == .rightToLeft ? .rightToLeft : .leftToRight
    }

    private var circularLayout: some View {
        if entry.usesIPhoneMode {
            Gauge(value: entry.stepProgress, in: 0...1) {
                Text(LockL10n.string("iphone.steps.short"))
            } currentValueLabel: {
                Text(entry.todaySteps, format: .number.notation(.compactName))
                    .font(.system(.body, design: .rounded, weight: .heavy))
            }
            .gaugeStyle(.accessoryCircularCapacity)
        } else {
            Gauge(value: Double(entry.hasReadinessScore ? max(entry.readiness, 0) : 0), in: 0...100) {
                Text(LockL10n.string("lock_widget.ready"))
            } currentValueLabel: {
                Text(entry.readinessText)
                    .font(.system(.body, design: .rounded, weight: .heavy))
            }
            .gaugeStyle(.accessoryCircularCapacity)
        }
    }

    private var rectangularLayout: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Image(systemName: "bolt.heart.fill")
                Text(LockL10n.string("app.name"))
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                Spacer(minLength: 0)
                Text(entry.readinessText)
                    .font(.system(.headline, design: .rounded, weight: .heavy))
            }
            Text(
                entry.usesIPhoneMode
                    ? LockL10n.format("lock_widget.rect_steps", entry.todaySteps, entry.dailyStepGoal, entry.readiness)
                    : LockL10n.format("lock_widget.rect_subtitle", entry.todaySteps, entry.headline)
            )
                .font(.system(.caption, design: .rounded, weight: .medium))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
    }

    private var inlineLayout: some View {
        if entry.hasReadinessScore {
            Text(
                entry.usesIPhoneMode
                    ? LockL10n.format("lock_widget.inline_steps", entry.todaySteps, entry.dailyStepGoal, max(entry.readiness, 0))
                    : LockL10n.format("lock_widget.inline", max(entry.readiness, 0), entry.todaySteps)
            )
        } else {
            Text(LockL10n.format("lock_widget.inline_unavailable", entry.todaySteps))
        }
    }
}
