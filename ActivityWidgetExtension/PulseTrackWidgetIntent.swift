//
//  PulseTrackWidgetIntent.swift
//  ActivityWidgetExtension
//

import AppIntents
import WidgetKit

struct PulseTrackWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "widget.config.title"
    static var description = IntentDescription(LocalizedStringResource("widget.config.description"))

    @Parameter(title: LocalizedStringResource("widget.config.show_readiness"), default: true)
    var showReadiness: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_headline"), default: true)
    var showHeadline: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_sleep"), default: false)
    var showSleep: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_steps"), default: false)
    var showSteps: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_resting_hr"), default: false)
    var showRestingHR: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_hrv"), default: false)
    var showHRV: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_workouts"), default: false)
    var showWorkouts: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_distance"), default: false)
    var showDistance: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_exercise"), default: false)
    var showExerciseMinutes: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_rings"), default: true)
    var showRings: Bool

    @Parameter(title: LocalizedStringResource("widget.config.show_ring_labels"), default: true)
    var showRingLabels: Bool
}

extension PulseTrackWidgetIntent {
    var enabledBlockCount: Int {
        [
            showReadiness, showHeadline, showSleep, showSteps,
            showRestingHR, showHRV, showWorkouts, showDistance,
            showExerciseMinutes, showRings,
        ].filter { $0 }.count
    }

    var hasVisibleContent: Bool { enabledBlockCount > 0 }

    /// Ring captions take space — hide on small widgets when crowded.
    func effectiveRingLabels(isMedium: Bool) -> Bool {
        guard showRingLabels, showRings else { return false }
        if isMedium { return enabledBlockCount <= 6 }
        return enabledBlockCount <= 3
    }
}
