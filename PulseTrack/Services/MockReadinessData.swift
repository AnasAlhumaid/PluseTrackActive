//
//  MockReadinessData.swift
//  PulseTrack
//
//  Deterministic V2 fixtures that pass through ReadinessEngineV2.
//

import Foundation

enum MockReadinessScenario: String {
    case watchHighConfidence
    case iPhoneHighConfidence
    case missingData
    case iPhoneLoadOnly

    static var fromLaunchArguments: MockReadinessScenario {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-ScreenshotMissingReadiness") { return .missingData }
        if args.contains("-ScreenshotLoadOnly") { return .iPhoneLoadOnly }
        if args.contains("-ScreenshotIPhone") { return .iPhoneHighConfidence }
        return .watchHighConfidence
    }
}

enum MockReadinessData {
    static func bundle(
        scenario: MockReadinessScenario,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ReadinessHistoryBundle {
        switch scenario {
        case .missingData:
            return .empty
        case .watchHighConfidence:
            return makeBundle(now: now, calendar: calendar, watchHeart: true)
        case .iPhoneHighConfidence:
            return makeBundle(now: now, calendar: calendar, watchHeart: false)
        case .iPhoneLoadOnly:
            return makeBundle(
                now: now,
                calendar: calendar,
                watchHeart: false,
                includeSleep: false,
                todaySteps: 1_400
            )
        }
    }

    static func result(
        scenario: MockReadinessScenario,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ReadinessV2Result {
        let inputs = ReadinessInputBuilder.make(
            now: now,
            calendar: calendar,
            bundle: bundle(scenario: scenario, now: now, calendar: calendar)
        )
        return ReadinessEngineV2.compute(inputs)
    }

    static func sleepSummary(scenario: MockReadinessScenario, now: Date = Date(), calendar: Calendar = .current) -> SleepSummary? {
        let nights = bundle(scenario: scenario, now: now, calendar: calendar).sleepNights
        guard let current = SleepIntervalMath.currentNight(in: nights, now: now) else { return nil }
        return SleepSummary(
            hours: current.asleepHours,
            qualityNote: L10n.string("sleep.solid"),
            start: current.start,
            end: current.end
        )
    }

    private static func makeBundle(
        now: Date,
        calendar: Calendar,
        watchHeart: Bool,
        includeSleep: Bool = true,
        todaySteps: Double = 9_842
    ) -> ReadinessHistoryBundle {
        let today = calendar.startOfDay(for: now)
        var sleepNights: [SleepNight] = []
        var hrv: [DailyHRV] = []
        var hrvSamples: [HRVSample] = []
        var rhr: [DailyRestingHR] = []
        var steps: [DailyStepCount] = []
        var exercise: [DailyExerciseMinutes] = []

        for offset in 0...28 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let isToday = offset == 0
            let stepValue: Double = isToday ? todaySteps : 8_200
            let exerciseValue: Double = isToday ? 37 : 34
            steps.append(DailyStepCount(dayStart: day, steps: stepValue))
            exercise.append(DailyExerciseMinutes(dayStart: day, minutes: exerciseValue))

            if includeSleep, offset <= 14 {
                let hours: Double = offset == 0 ? 8.0 : 7.8
                let end = calendar.date(byAdding: .hour, value: 7, to: day) ?? day
                if end <= now {
                    let start = end.addingTimeInterval(-hours * 3600)
                    sleepNights.append(SleepNight(start: start, end: end, asleepHours: hours))
                }
            }

            if watchHeart, offset <= 28 {
                let asOf = calendar.date(byAdding: .hour, value: 7, to: day) ?? day
                let hrvValue: Double = offset == 0 ? 55 : 50
                let rhrValue: Double = offset == 0 ? 56 : 58
                hrv.append(DailyHRV(dayStart: day, ms: hrvValue, asOf: min(asOf, now)))
                rhr.append(DailyRestingHR(dayStart: day, bpm: rhrValue, asOf: min(asOf, now)))
                if asOf <= now {
                    hrvSamples.append(HRVSample(date: asOf, ms: hrvValue))
                }
            }
        }

        return ReadinessHistoryBundle(
            sleepNights: sleepNights,
            hrvSamples: hrvSamples,
            dailyHRV: hrv,
            dailyRHR: rhr,
            dailySteps: steps,
            dailyExercise: exercise,
            containsWatchHeartSamples: watchHeart
        )
    }
}
