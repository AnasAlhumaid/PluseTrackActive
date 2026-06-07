//
//  SyncStatusFormatter.swift
//  PulseTrack
//

import Foundation

enum SyncStatusFormatter {
    static func label(isSyncing: Bool, lastUpdated: Date?) -> String {
        if isSyncing {
            return L10n.string("sync.syncing")
        }
        guard let lastUpdated else {
            return L10n.string("sync.not_yet")
        }
        let interval = Date().timeIntervalSince(lastUpdated)
        if interval < 60 {
            return L10n.string("sync.just_now")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return L10n.format("sync.updated_ago", formatter.localizedString(for: lastUpdated, relativeTo: Date()))
    }

    static func widgetLabel(updatedAt: Date?) -> String {
        guard let updatedAt else {
            return L10n.string("sync.widget_stale")
        }
        let interval = Date().timeIntervalSince(updatedAt)
        if interval < 60 {
            return L10n.string("sync.just_now")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return L10n.format("sync.updated_ago", formatter.localizedString(for: updatedAt, relativeTo: Date()))
    }
}
