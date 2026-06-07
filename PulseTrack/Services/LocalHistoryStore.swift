//
//  LocalHistoryStore.swift
//  PulseTrack
//

import Foundation

/// Offline rolling history (up to 28 days) for week-over-week comparisons.
enum LocalHistoryStore {
    private static let key = "pulsetrack.dailySnapshots"
    private static let maxDays = 28

    static func saveToday(_ snapshot: DailySnapshot) {
        var all = loadAll()
        all.removeAll { $0.dayKey == snapshot.dayKey }
        all.append(snapshot)
        let cutoff = Calendar.current.date(byAdding: .day, value: -maxDays, to: Date()) ?? Date()
        let formatter = dayFormatter
        all = all.filter { day in
            guard let d = formatter.date(from: day.dayKey) else { return false }
            return d >= cutoff
        }
        if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func loadAll() -> [DailySnapshot] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([DailySnapshot].self, from: data) else {
            return []
        }
        return decoded
    }

    static func dayKey(for date: Date = Date()) -> String {
        dayFormatter.string(from: Calendar.current.startOfDay(for: date))
    }

    private static var dayFormatter: DateFormatter {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = .current
        return f
    }
}
