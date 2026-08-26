//
//  ReadinessInputBuilder.swift
//  PulseTrack
//
//  Converts completed-day Health history into V2 engine inputs.
//  Today's accumulating activity is excluded from load.
//

import Foundation

enum ReadinessInputBuilder {
    static let loadStepWeight = 0.55
    static let loadExerciseWeight = 0.45
    static let exerciseToStepScale = 80.0
    static let acuteWindowDays = 7
    static let baselineWindowDays = 21

    static func make(
        now: Date,
        calendar: Calendar,
        bundle: ReadinessHistoryBundle
    ) -> ReadinessV2Inputs {
        var inputs = ReadinessV2Inputs.empty(now: now, calendar: calendar)
        inputs.containsWatchHeartSamples = bundle.containsWatchHeartSamples

        applySleep(&inputs, nights: bundle.sleepNights, now: now)
        applyHRV(
            &inputs,
            samples: bundle.hrvSamples,
            nights: bundle.sleepNights,
            now: now,
            calendar: calendar
        )
        applyRHR(&inputs, samples: bundle.dailyRHR, now: now, calendar: calendar)
        applyLoad(&inputs, steps: bundle.dailySteps, exercise: bundle.dailyExercise, now: now, calendar: calendar)
        return inputs
    }

    static func dailyLoad(steps: Double, exerciseMinutes: Double) -> Double {
        let safeSteps = max(steps.isFinite ? steps : 0, 0)
        let safeExercise = max(exerciseMinutes.isFinite ? exerciseMinutes : 0, 0)
        return loadStepWeight * safeSteps + loadExerciseWeight * safeExercise * exerciseToStepScale
    }

    // MARK: Sleep

    private static func applySleep(_ inputs: inout ReadinessV2Inputs, nights: [SleepNight], now: Date) {
        let valid = nights.filter { StatsMath.isValidPositive($0.asleepHours) && $0.end <= now }
        guard let current = SleepIntervalMath.currentNight(in: valid, now: now) else { return }
        inputs.sleepHours = current.asleepHours
        inputs.sleepStart = current.start
        inputs.sleepEnd = current.end
        let previous = SleepIntervalMath.previousNightHours(in: valid, excluding: current, limit: 14)
        inputs.sleepBaselineNightCount = previous.count
        inputs.sleepBaselineHours = StatsMath.median(previous)
    }

    // MARK: HRV

    private static func applyHRV(
        _ inputs: inout ReadinessV2Inputs,
        samples: [HRVSample],
        nights: [SleepNight],
        now: Date,
        calendar: Calendar
    ) {
        let currentSleep = SleepIntervalMath.currentNight(in: nights, now: now)
        guard let window = ReadinessRecoveryWindow.current(sleep: currentSleep, now: now, calendar: calendar) else {
            return
        }
        inputs.hrvSourceDay = window.sourceDay
        if let selected = ReadinessRecoveryWindow.median(of: samples, in: window) {
            inputs.hrvCurrentMs = selected.ms
            inputs.hrvCurrentAsOf = selected.asOf
        }

        let sourceDay = window.sourceDay
        let evaluation = calendar.startOfDay(for: now)
        let isolated = samples.filter { !window.contains($0.date) }
        var baselineValues: [Double] = []
        for offset in 0..<ReadinessRecoveryWindow.baselineLookbackDays {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: evaluation) else { continue }
            if calendar.isDate(day, inSameDayAs: sourceDay) { continue }
            guard let historical = ReadinessRecoveryWindow.historical(
                wakeDay: day,
                sleepNights: nights,
                calendar: calendar
            ) else { continue }
            if let selected = ReadinessRecoveryWindow.median(of: isolated, in: historical) {
                baselineValues.append(selected.ms)
            }
        }
        inputs.hrvBaselineDayCount = baselineValues.count
        inputs.hrvBaselineMs = StatsMath.median(baselineValues)
    }

    // MARK: RHR

    private static func applyRHR(
        _ inputs: inout ReadinessV2Inputs,
        samples: [DailyRestingHR],
        now: Date,
        calendar: Calendar
    ) {
        let evaluation = calendar.startOfDay(for: now)
        let valid = samples.filter { ReadinessV2Thresholds.rhrValidRange.contains($0.bpm) && $0.bpm.isFinite }
        let completed = valid.filter { calendar.startOfDay(for: $0.dayStart) < evaluation }
        guard let current = completed.max(by: { $0.dayStart < $1.dayStart }) else { return }

        let sourceDay = calendar.startOfDay(for: current.dayStart)
        inputs.rhrCurrentBpm = current.bpm
        inputs.rhrCurrentAsOf = current.asOf
        inputs.rhrSourceDay = sourceDay

        let baselineValues = completed
            .filter { !calendar.isDate($0.dayStart, inSameDayAs: sourceDay) }
            .map(\.bpm)
        inputs.rhrBaselineDayCount = baselineValues.count
        inputs.rhrBaselineBpm = StatsMath.median(baselineValues)
    }

    // MARK: Load

    private static func applyLoad(
        _ inputs: inout ReadinessV2Inputs,
        steps: [DailyStepCount],
        exercise: [DailyExerciseMinutes],
        now: Date,
        calendar: Calendar
    ) {
        let evaluation = calendar.startOfDay(for: now)
        var loadByDay: [Date: Double] = [:]

        for sample in steps {
            let day = calendar.startOfDay(for: sample.dayStart)
            guard day < evaluation else { continue }
            loadByDay[day, default: 0] += dailyLoad(steps: sample.steps, exerciseMinutes: 0)
        }
        for sample in exercise {
            let day = calendar.startOfDay(for: sample.dayStart)
            guard day < evaluation else { continue }
            loadByDay[day, default: 0] += dailyLoad(steps: 0, exerciseMinutes: sample.minutes)
        }

        guard let newest = calendar.date(byAdding: .day, value: -1, to: evaluation) else { return }

        let acuteDays = (0..<acuteWindowDays).compactMap { offset -> Date? in
            calendar.date(byAdding: .day, value: -offset, to: newest)
        }
        let baselineDays = (0..<baselineWindowDays).compactMap { offset -> Date? in
            calendar.date(byAdding: .day, value: -(acuteWindowDays + offset), to: newest)
        }

        let acuteValues = acuteDays.map { loadByDay[$0] ?? 0 }
        let baselineValues = baselineDays.map { loadByDay[$0] ?? 0 }
        inputs.acuteDayCount = acuteDays.filter { loadByDay[$0] != nil }.count
        inputs.baselineDayCount = baselineDays.filter { loadByDay[$0] != nil }.count

        guard inputs.acuteDayCount > 0 else { return }
        inputs.acuteLoad = acuteValues.reduce(0, +) / Double(acuteWindowDays)
        if inputs.baselineDayCount > 0 {
            inputs.baselineLoad = baselineValues.reduce(0, +) / Double(baselineWindowDays)
        }
    }
}
