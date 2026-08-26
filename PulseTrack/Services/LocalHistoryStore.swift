//
//  LocalHistoryStore.swift
//  PulseTrack
//

import Foundation

/// Offline rolling history (up to 28 days) for week-over-week comparisons.
enum LocalHistoryStore {
    private static let key = "pulsetrack.dailySnapshots"
    private static let migrationFlag = "pulsetrack.history.v2.algorithmTagged"
    private static let maxDays = 28

    static func migrateIfNeeded() {
        if UserDefaults.standard.bool(forKey: migrationFlag) {
            return
        }
        let all = loadAll()
        if !all.isEmpty {
            persist(all)
        }
        UserDefaults.standard.set(true, forKey: migrationFlag)
    }

    static func saveToday(_ snapshot: DailySnapshot) {
        var all = loadAll()
        if let existing = all.first(where: { $0.dayKey == snapshot.dayKey }),
           let identity = snapshot.calculationIdentity,
           existing.calculationIdentity == identity {
            return
        }
        all.removeAll { $0.dayKey == snapshot.dayKey }
        all.append(snapshot)
        persist(all)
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

    private static func persist(_ snapshots: [DailySnapshot]) {
        let cutoff = Calendar.current.date(byAdding: .day, value: -maxDays, to: Date()) ?? Date()
        let formatter = dayFormatter
        let trimmed = snapshots.filter { day in
            guard let d = formatter.date(from: day.dayKey) else { return false }
            return d >= cutoff
        }
        if let data = try? JSONEncoder().encode(trimmed) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static var dayFormatter: DateFormatter {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = .current
        return f
    }
}
