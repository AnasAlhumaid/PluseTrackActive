//
//  ReadinessRecoveryWindow.swift
//  PulseTrack
//
//  PulseTrack product windows for morning readiness. Not an Apple-defined
//  “morning HRV” and not a clinically validated interval.
//

import Foundation

struct HRVSample: Equatable, Sendable {
    let date: Date
    let ms: Double
}

struct ReadinessRecoveryWindow: Equatable, Sendable {
    /// Inclusive start of the recovery window.
    let start: Date
    /// Inclusive end of the recovery window.
    let end: Date
    /// Calendar day that owns this recovery window (typically the wake day).
    let sourceDay: Date
    let usesSleep: Bool

    /// Two hours after the selected main sleep end.
    static let postWakeGrace: TimeInterval = 2 * 3600
    /// Sleep longer than this is treated as unusual and falls back to the noon window.
    static let unusualSleepHours = 12.0
    static let morningEndHour = 12
    static let baselineLookbackDays = 28

    func contains(_ date: Date) -> Bool {
        date >= start && date <= end
    }

    /// Current morning/recovery window used for today's Readiness HRV.
    static func current(sleep: SleepNight?, now: Date, calendar: Calendar) -> ReadinessRecoveryWindow? {
        if let sleep, isUsableSleep(sleep) {
            let windowEnd = min(now, sleep.end.addingTimeInterval(postWakeGrace))
            guard windowEnd > sleep.start else { return nil }
            return ReadinessRecoveryWindow(
                start: sleep.start,
                end: windowEnd,
                sourceDay: calendar.startOfDay(for: sleep.end),
                usesSleep: true
            )
        }
        return fallbackMorning(on: calendar.startOfDay(for: now), now: now, calendar: calendar)
    }

    /// Historical recovery window for a completed wake day.
    static func historical(
        wakeDay: Date,
        sleepNights: [SleepNight],
        calendar: Calendar
    ) -> ReadinessRecoveryWindow? {
        let day = calendar.startOfDay(for: wakeDay)
        if let sleep = sleepNights.first(where: { calendar.isDate($0.end, inSameDayAs: day) }),
           isUsableSleep(sleep) {
            let windowEnd = sleep.end.addingTimeInterval(postWakeGrace)
            guard windowEnd > sleep.start else {
                return fallbackMorning(on: day, now: windowEnd, calendar: calendar)
            }
            return ReadinessRecoveryWindow(
                start: sleep.start,
                end: windowEnd,
                sourceDay: day,
                usesSleep: true
            )
        }
        guard let noon = localNoon(on: day, calendar: calendar) else { return nil }
        return ReadinessRecoveryWindow(start: day, end: noon, sourceDay: day, usesSleep: false)
    }

    static func isUsableSleep(_ sleep: SleepNight) -> Bool {
        StatsMath.isValidPositive(sleep.asleepHours)
            && sleep.asleepHours <= unusualSleepHours
            && sleep.end > sleep.start
    }

    static func fallbackMorning(on day: Date, now: Date, calendar: Calendar) -> ReadinessRecoveryWindow? {
        guard let noon = localNoon(on: day, calendar: calendar) else { return nil }
        let windowEnd = min(now, noon)
        guard windowEnd > day else { return nil }
        return ReadinessRecoveryWindow(start: day, end: windowEnd, sourceDay: day, usesSleep: false)
    }

    /// Local calendar noon. Using hour-of-day (not +12h) keeps DST spring-forward deterministic.
    static func localNoon(on day: Date, calendar: Calendar) -> Date? {
        var components = calendar.dateComponents([.year, .month, .day], from: calendar.startOfDay(for: day))
        components.hour = morningEndHour
        components.minute = 0
        components.second = 0
        components.nanosecond = 0
        return calendar.date(from: components)
    }

    static func median(
        of samples: [HRVSample],
        in window: ReadinessRecoveryWindow
    ) -> (ms: Double, asOf: Date)? {
        let selected = samples.filter { sample in
            sample.ms.isFinite
                && ReadinessV2Thresholds.hrvValidRange.contains(sample.ms)
                && window.contains(sample.date)
        }
        guard let ms = StatsMath.median(selected.map(\.ms)),
              let asOf = selected.map(\.date).max() else {
            return nil
        }
        return (ms, asOf)
    }
}
