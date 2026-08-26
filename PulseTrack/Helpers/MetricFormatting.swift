//
//  MetricFormatting.swift
//  PulseTrack
//

import Foundation

enum MetricFormatting {
    static func sleepHours(_ hours: Double) -> String {
        L10n.format("sleep.hours_short", hours)
    }

    static func hrvMilliseconds(_ value: Int) -> String {
        L10n.format("baseline.hrv_value", value)
    }

    static func relativeUpdated(from date: Date, now: Date = Date(), style: RelativeDateTimeFormatter.UnitsStyle = .short) -> String {
        let interval = now.timeIntervalSince(date)
        if interval < 60 {
            return L10n.string("sync.just_now")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = style
        formatter.locale = .current
        return L10n.format("sync.updated_ago", formatter.localizedString(for: date, relativeTo: now))
    }
}
