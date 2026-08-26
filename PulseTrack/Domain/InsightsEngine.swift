//
//  InsightsEngine.swift
//  PulseTrack
//

import Foundation

enum InsightsEngine {
    static func build(
        rings: RingProgress?,
        recovery: RecoverySignals,
        weeklySteps: [DailyStepCount],
        weeklyExercise: [DailyExerciseMinutes],
        weeklyRestingHR: [DailyRestingHR],
        weeklyHRV: [DailyHRV],
        workoutsLast7: Int,
        workoutBreakdown: [WorkoutTypeCount],
        todaySteps: Int,
        sleep: SleepSummary?,
        todayDistanceKm: Double?,
        history: [DailySnapshot]
    ) -> DashboardAnalytics {
        let baselines = computeBaselines(
            weeklySteps: weeklySteps,
            weeklyExercise: weeklyExercise,
            recovery: recovery
        )
        let load = weeklyLoad(weeklySteps: weeklySteps, weeklyExercise: weeklyExercise)
        let forecast = ringForecast(rings: rings)
        let bestWorst = highlights(weeklySteps: weeklySteps, weeklyRestingHR: weeklyRestingHR)
        let streaks = computeStreaks(weeklySteps: weeklySteps, workoutsLast7: workoutsLast7)
        let recoveryBalance = recoveryNote(
            recovery: recovery,
            weeklyExercise: weeklyExercise,
            sleep: sleep
        )
        let insights = insightLines(
            weeklySteps: weeklySteps,
            weeklyRestingHR: weeklyRestingHR,
            history: history,
            todaySteps: todaySteps,
            workoutsLast7: workoutsLast7,
            sleep: sleep,
            todayDistanceKm: todayDistanceKm
        )

        return DashboardAnalytics(
            insightLines: insights,
            weeklyLoadScore: load.score,
            weeklyLoadCaption: load.caption,
            ringForecast: forecast,
            sleep: sleep,
            baselines: baselines,
            bestWorst: bestWorst,
            streaks: streaks,
            recoveryBalance: recoveryBalance,
            workoutBreakdown: workoutBreakdown,
            todayDistanceKm: todayDistanceKm
        )
    }

    // MARK: - Private

    private static func computeBaselines(
        weeklySteps: [DailyStepCount],
        weeklyExercise: [DailyExerciseMinutes],
        recovery: RecoverySignals
    ) -> PersonalBaselines? {
        guard !weeklySteps.isEmpty || !weeklyExercise.isEmpty else { return nil }
        let avgSteps = weeklySteps.isEmpty ? 0 : Int((weeklySteps.map(\.steps).reduce(0, +) / Double(weeklySteps.count)).rounded())
        let avgEx = weeklyExercise.isEmpty ? 0 : Int((weeklyExercise.map(\.minutes).reduce(0, +) / Double(weeklyExercise.count)).rounded())
        let hr = recovery.isHeartRateReliable ? recovery.restingHRBaseline.map { Int($0.rounded()) } : nil
        let hrv = recovery.isHeartRateReliable ? recovery.hrvBaseline.map { Int($0.rounded()) } : nil
        return PersonalBaselines(avgSteps7d: avgSteps, avgExerciseMin7d: avgEx, medianRestingHR: hr, medianHRVms: hrv)
    }

    private static func weeklyLoad(weeklySteps: [DailyStepCount], weeklyExercise: [DailyExerciseMinutes]) -> (score: Int, caption: String) {
        let stepTotal = weeklySteps.map(\.steps).reduce(0, +)
        let exTotal = weeklyExercise.map(\.minutes).reduce(0, +)
        let stepScore = min(stepTotal / 70_000, 1.0)
        let exScore = min(exTotal / 150, 1.0)
        let combined = (stepScore * 0.55 + exScore * 0.45)
        let score = Int((combined * 100).rounded())
        let label: String
        switch score {
        case 80...100: label = L10n.string("load.high")
        case 55..<80: label = L10n.string("load.moderate")
        case 35..<55: label = L10n.string("load.light")
        default: label = L10n.string("load.recovery")
        }
        return (score, label)
    }

    private static func ringForecast(rings: RingProgress?) -> RingForecast? {
        guard let rings else { return nil }
        let calendar = Calendar.current
        let now = Date()
        let start = calendar.startOfDay(for: now)
        let elapsed = now.timeIntervalSince(start)
        let dayLength: TimeInterval = 24 * 3600
        guard elapsed > 0.05 * dayLength else { return nil }
        let factor = dayLength / elapsed
        let moveP = min(Int((rings.move * factor * 100).rounded()), 100)
        let exP = min(Int((rings.exercise * factor * 100).rounded()), 100)
        return RingForecast(moveProjectedPercent: moveP, exerciseProjectedPercent: exP)
    }

    private static func highlights(weeklySteps: [DailyStepCount], weeklyRestingHR: [DailyRestingHR]) -> BestWorstHighlights? {
        guard let best = weeklySteps.max(by: { $0.steps < $1.steps }) else { return nil }
        let dayFmt = Date.FormatStyle().weekday(.abbreviated)
        let bestDay = best.dayStart.formatted(dayFmt)
        let bestVal = Int(best.steps.rounded())
        if let lowHR = weeklyRestingHR.min(by: { $0.bpm < $1.bpm }) {
            return BestWorstHighlights(
                bestStepDay: bestDay,
                bestStepValue: bestVal,
                lowestHRDay: lowHR.dayStart.formatted(dayFmt),
                lowestHRValue: Int(lowHR.bpm.rounded())
            )
        }
        return BestWorstHighlights(bestStepDay: bestDay, bestStepValue: bestVal, lowestHRDay: nil, lowestHRValue: nil)
    }

    private static func computeStreaks(weeklySteps: [DailyStepCount], workoutsLast7: Int) -> ActivityStreaks {
        let goal = StepGoalStore.dailyGoal
        let stepDays = weeklySteps.filter { $0.steps >= Double(goal) }.count
        return ActivityStreaks(stepGoalDays: stepDays, stepGoalTarget: goal, workoutDays: workoutsLast7)
    }

    private static func recoveryNote(
        recovery: RecoverySignals,
        weeklyExercise: [DailyExerciseMinutes],
        sleep: SleepSummary?
    ) -> String? {
        if !recovery.isHeartRateReliable {
            if let sleep, sleep.hours < 6 {
                return L10n.string("recovery.short_sleep")
            }
            if let sleep, sleep.hours >= 7 {
                return L10n.format("iphone.recovery.sleep_ok", sleep.hours)
            }
            return nil
        }
        var parts: [String] = []
        if let sleep, sleep.hours < 6 {
            parts.append(L10n.string("recovery.short_sleep"))
        }
        if weeklyExercise.count >= 2, recovery.isHeartRateReliable {
            let sorted = weeklyExercise.sorted { $0.dayStart < $1.dayStart }
            let yesterday = sorted.dropLast().last?.minutes ?? 0
            if yesterday >= 45 {
                if let hr = recovery.restingHRBPM, let base = recovery.restingHRBaseline, base > 0, hr > base * 1.05 {
                    parts.append(L10n.string("recovery.demanding"))
                }
            }
        }
        if parts.isEmpty, recovery.isHeartRateReliable {
            if let hr = recovery.restingHRBPM, let hrv = recovery.hrvSDNNms {
                return L10n.format("recovery.stable", hr, hrv)
            }
            return nil
        }
        return parts.joined(separator: " ")
    }

    private static func insightLines(
        weeklySteps: [DailyStepCount],
        weeklyRestingHR: [DailyRestingHR],
        history: [DailySnapshot],
        todaySteps: Int,
        workoutsLast7: Int,
        sleep: SleepSummary?,
        todayDistanceKm: Double?
    ) -> [String] {
        var lines: [String] = []
        if weeklySteps.count >= 2 {
            let recent = weeklySteps.suffix(7).map(\.steps)
            let firstHalf = recent.prefix(recent.count / 2).reduce(0, +)
            let secondHalf = recent.suffix(recent.count / 2).reduce(0, +)
            if firstHalf > 0 {
                let pct = ((secondHalf - firstHalf) / firstHalf) * 100
                if abs(pct) >= 8 {
                    let direction = pct >= 0 ? L10n.string("insight.steps_up") : L10n.string("insight.steps_down")
                    lines.append(L10n.format("insight.steps_vs_week", direction, abs(pct)))
                }
            }
        }
        let priorWeek = history.filter { $0.dayKey != LocalHistoryStore.dayKey() }
        // Steps and exercise summaries remain comparable across algorithm versions.
        // Readiness scores must use ReadinessHistoryPolicy.readinessComparableSnapshots.
        if priorWeek.count >= 3 {
            let avgPast = priorWeek.map(\.steps).reduce(0, +) / priorWeek.count
            if avgPast > 0 {
                let delta = ((todaySteps - avgPast) * 100) / avgPast
                if abs(delta) >= 10 {
                    let sign = delta >= 0 ? "+" : ""
                    lines.append(L10n.format("insight.today_vs_avg", sign, delta))
                }
            }
        }
        if workoutsLast7 >= 3 {
            lines.append(L10n.format("insight.workouts", workoutsLast7))
        }
        if let sleep {
            lines.append(L10n.format("insight.sleep", sleep.hours, sleep.qualityNote))
        }
        if let km = todayDistanceKm, km > 0.1 {
            lines.append(L10n.format("insight.distance", km))
        }
        if weeklyRestingHR.count >= 2 {
            let vals = weeklyRestingHR.map(\.bpm)
            let spread = (vals.max() ?? 0) - (vals.min() ?? 0)
            if spread < 4 {
                lines.append(L10n.string("insight.hr_steady"))
            }
        }
        return Array(lines.prefix(4))
    }
}
