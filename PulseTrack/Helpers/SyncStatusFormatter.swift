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
        return MetricFormatting.relativeUpdated(from: lastUpdated, style: .short)
    }

    static func widgetLabel(updatedAt: Date?) -> String {
        guard let updatedAt else {
            return L10n.string("sync.widget_stale")
        }
        return MetricFormatting.relativeUpdated(from: updatedAt, style: .abbreviated)
    }
}
