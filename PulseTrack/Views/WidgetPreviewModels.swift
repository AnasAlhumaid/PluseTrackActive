//
//  WidgetPreviewModels.swift
//  PulseTrack
//

import Foundation

struct WidgetPreviewData: Equatable {
    let readiness: Int?
    let headline: String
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

    static let placeholder = WidgetPreviewData(
        readiness: 82,
        headline: L10n.string("readiness.solid"),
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
        exerciseMinutesToday: 36
    )
}

struct WidgetPreviewOptions: Equatable {
    var showReadiness: Bool = true
    var showHeadline: Bool = true
    var showSleep: Bool = false
    var showSteps: Bool = false
    var showRestingHR: Bool = false
    var showHRV: Bool = false
    var showWorkouts: Bool = false
    var showDistance: Bool = false
    var showExerciseMinutes: Bool = false
    var showRings: Bool = true
    var showRingLabels: Bool = true

    var enabledBlockCount: Int {
        [
            showReadiness, showHeadline, showSleep, showSteps,
            showRestingHR, showHRV, showWorkouts, showDistance,
            showExerciseMinutes, showRings,
        ].filter { $0 }.count
    }

    var hasVisibleContent: Bool { enabledBlockCount > 0 }

    func effectiveRingLabels(isMedium: Bool) -> Bool {
        guard showRingLabels, showRings else { return false }
        if isMedium { return enabledBlockCount <= 6 }
        return enabledBlockCount <= 3
    }
}

enum WidgetPreviewSize {
    case small
    case medium

    var isMedium: Bool { self == .medium }
}

extension DashboardViewModel {
    var widgetPreviewData: WidgetPreviewData {
        WidgetPreviewData(
            readiness: readinessScore,
            headline: readinessHeadline.isEmpty || readinessHeadline == "—"
                ? L10n.string("widget.open_app")
                : readinessHeadline,
            move: rings?.move ?? 0,
            exercise: rings?.exercise ?? 0,
            stand: rings?.stand ?? 0,
            todaySteps: todaySteps,
            sleepHours: analytics.sleep?.hours,
            sleepNote: analytics.sleep?.qualityNote,
            restingHR: weeklyRestingHR.last?.bpm,
            hrvMs: weeklyHRV.last?.ms,
            workoutsLast7: workoutsLast7,
            distanceKm: analytics.todayDistanceKm,
            exerciseMinutesToday: rings?.exerciseMinutes ?? 0
        )
    }
}
