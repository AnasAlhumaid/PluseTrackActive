//
//  SleepIntervalMath.swift
//  PulseTrack
//
//  Foundation-only sleep interval union and night clustering.
//

import Foundation

struct SleepSession: Equatable, Sendable {
    let start: Date
    let end: Date
    let asleepDuration: TimeInterval

    var asleepHours: Double { asleepDuration / 3600 }
}

enum SleepIntervalMath {
    static let sessionGap: TimeInterval = 2 * 3600
    static let minimumMainSleep: TimeInterval = 60 * 60
    static let currentSleepMaxAge: TimeInterval = 36 * 3600

    static func mergeOverlapping(_ intervals: [(start: Date, end: Date)]) -> [(start: Date, end: Date)] {
        let sorted = intervals
            .filter { $0.end > $0.start }
            .sorted { $0.start < $1.start }
        guard var current = sorted.first else { return [] }
        var merged: [(start: Date, end: Date)] = []
        for interval in sorted.dropFirst() {
            if interval.start <= current.end {
                current.end = max(current.end, interval.end)
            } else {
                merged.append(current)
                current = interval
            }
        }
        merged.append(current)
        return merged
    }

    static func unionDuration(_ intervals: [(start: Date, end: Date)]) -> TimeInterval {
        mergeOverlapping(intervals).reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
    }

    static func clusterSessions(
        _ intervals: [(start: Date, end: Date)],
        gap: TimeInterval = sessionGap
    ) -> [SleepSession] {
        let merged = mergeOverlapping(intervals)
        guard var current = merged.first else { return [] }
        var sessions: [SleepSession] = []
        for interval in merged.dropFirst() {
            if interval.start.timeIntervalSince(current.end) <= gap {
                current.end = max(current.end, interval.end)
            } else {
                sessions.append(session(from: current, source: merged))
                current = interval
            }
        }
        sessions.append(session(from: current, source: merged))
        return sessions
    }

    /// Builds one main-sleep night per wake calendar day from asleep intervals only.
    static func nights(
        from asleepIntervals: [(start: Date, end: Date)],
        now: Date,
        calendar: Calendar
    ) -> [SleepNight] {
        let sessions = clusterSessions(asleepIntervals)
            .filter { $0.asleepDuration >= minimumMainSleep && $0.end <= now }
        var longestByWakeDay: [Date: SleepSession] = [:]
        for session in sessions {
            let wakeDay = calendar.startOfDay(for: session.end)
            if let existing = longestByWakeDay[wakeDay] {
                if session.asleepDuration > existing.asleepDuration {
                    longestByWakeDay[wakeDay] = session
                }
            } else {
                longestByWakeDay[wakeDay] = session
            }
        }
        return longestByWakeDay.values
            .map { SleepNight(start: $0.start, end: $0.end, asleepHours: $0.asleepHours) }
            .sorted { $0.end > $1.end }
    }

    static func currentNight(in nights: [SleepNight], now: Date) -> SleepNight? {
        nights.first { now.timeIntervalSince($0.end) <= currentSleepMaxAge }
    }

    static func previousNightHours(
        in nights: [SleepNight],
        excluding current: SleepNight?,
        limit: Int = 14
    ) -> [Double] {
        nights
            .filter { night in
                guard let current else { return true }
                return night.end < current.start || night.start > current.end
            }
            .prefix(limit)
            .map(\.asleepHours)
            .filter(StatsMath.isValidPositive)
    }

    private static func session(
        from span: (start: Date, end: Date),
        source: [(start: Date, end: Date)]
    ) -> SleepSession {
        let pieces = source.filter { $0.start >= span.start && $0.end <= span.end }
        let duration = unionDuration(pieces.isEmpty ? [span] : pieces)
        return SleepSession(start: span.start, end: span.end, asleepDuration: duration)
    }
}
