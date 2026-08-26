//
//  ReadinessEngine.swift
//  PulseTrack
//

import Foundation

/// Legacy V1 formula retained for characterization and migration tests only.
/// Production scoring uses `ReadinessEngineV2`.
enum ReadinessEngine {
    static func compute(
        rings: RingProgress?,
        recovery: RecoverySignals,
        workoutsLast7Days: Int,
        todaySteps: Int = 0,
        sleep: SleepSummary? = nil,
        weeklyLoadScore: Int = 0,
        avgSteps7d: Int? = nil,
        dailyStepGoal: Int = StepGoalStore.defaultGoal
    ) -> ReadinessResult {
        let iPhoneMode = !recovery.isHeartRateReliable
        var score = 72
        var factors: [ReadinessFactor] = []

        let exerciseProgress = rings?.exercise ?? 0
        let moveProgress = rings?.move ?? 0

        score += Int((exerciseProgress * 14).rounded())
        score += Int((moveProgress * 6).rounded())
        score += min(workoutsLast7Days * 2, 10)

        let stepProgress = min(Double(max(todaySteps, 0)) / Double(max(dailyStepGoal, 1)), 1.0)
        score += Int((stepProgress * 12).rounded())

        if iPhoneMode {
            let sleepDelta = applySleepScore(sleep: sleep, score: &score)
            appendSleepFactor(sleep: sleep, sleepDelta: sleepDelta, factors: &factors)
            appendStepFactors(
                todaySteps: todaySteps,
                dailyStepGoal: dailyStepGoal,
                avgSteps7d: avgSteps7d,
                stepProgress: stepProgress,
                factors: &factors
            )
            appendWeeklyLoadFactor(score: weeklyLoadScore, factors: &factors)
            appendWorkoutFactor(workoutsLast7Days: workoutsLast7Days, factors: &factors)
            appendActivityFactor(moveProgress: moveProgress, exerciseProgress: exerciseProgress, factors: &factors)
        } else {
            if let latest = recovery.restingHRBPM, let baseline = recovery.restingHRBaseline, baseline > 0 {
                let delta = (latest - baseline) / baseline
                if delta > 0.08 {
                    score -= 18
                } else if delta > 0.04 {
                    score -= 10
                }
            }

            if let latest = recovery.hrvSDNNms, let baseline = recovery.hrvBaseline, baseline > 0 {
                let delta = (latest - baseline) / baseline
                if delta < -0.12 {
                    score -= 14
                } else if delta < -0.06 {
                    score -= 8
                }
            }
        }

        score = min(max(score, 12), 100)

        let headline: String
        switch score {
        case 85...100:
            headline = L10n.string("readiness.prime")
        case 68..<85:
            headline = L10n.string("readiness.solid")
        case 50..<68:
            headline = L10n.string("readiness.balanced")
        default:
            headline = L10n.string("readiness.recovery")
        }

        let detail = buildDetail(
            recovery: recovery,
            todaySteps: todaySteps,
            iPhoneMode: iPhoneMode
        )

        let sleepRecoveryNote = iPhoneMode ? sleepRecoveryGuidance(sleep: sleep) : nil

        return ReadinessResult(
            score: score,
            headline: headline,
            detail: detail,
            factors: iPhoneMode ? Array(factors.prefix(5)) : [],
            usesIPhoneMode: iPhoneMode,
            sleepRecoveryNote: sleepRecoveryNote
        )
    }

    static func sleepRecoveryGuidance(sleep: SleepSummary?) -> String {
        guard let sleep else {
            return L10n.string("iphone.sleep.no_data")
        }
        switch sleep.hours {
        case 7.5...:
            return L10n.format("iphone.sleep.guidance.good", sleep.hours)
        case 6..<7.5:
            return L10n.format("iphone.sleep.guidance.ok", sleep.hours)
        case 5..<6:
            return L10n.format("iphone.sleep.guidance.low", sleep.hours)
        default:
            return L10n.format("iphone.sleep.guidance.poor", sleep.hours)
        }
    }

    // MARK: - iPhone factors

    private static func applySleepScore(sleep: SleepSummary?, score: inout Int) -> Int {
        guard let sleep else { return 0 }
        switch sleep.hours {
        case 7.5...:
            score += 8
            return 8
        case 6..<7.5:
            score += 3
            return 3
        case 5..<6:
            score -= 6
            return -6
        default:
            score -= 12
            return -12
        }
    }

    private static func appendSleepFactor(sleep: SleepSummary?, sleepDelta: Int, factors: inout [ReadinessFactor]) {
        guard let sleep else {
            factors.append(ReadinessFactor(id: "sleep", label: L10n.string("iphone.factor.no_sleep"), tone: .neutral))
            return
        }
        let tone: ReadinessFactorTone = sleepDelta > 0 ? .positive : (sleepDelta < 0 ? .negative : .neutral)
        let label: String
        switch sleep.hours {
        case 7.5...:
            label = L10n.format("iphone.factor.sleep_good", sleep.hours)
        case 6..<7.5:
            label = L10n.format("iphone.factor.sleep_ok", sleep.hours)
        default:
            label = L10n.format("iphone.factor.sleep_short", sleep.hours)
        }
        factors.append(ReadinessFactor(id: "sleep", label: label, tone: tone))
    }

    private static func appendStepFactors(
        todaySteps: Int,
        dailyStepGoal: Int,
        avgSteps7d: Int?,
        stepProgress: Double,
        factors: inout [ReadinessFactor]
    ) {
        let goalLabel: String
        let goalTone: ReadinessFactorTone
        if stepProgress >= 1.0 {
            goalLabel = L10n.string("iphone.factor.steps_goal_met")
            goalTone = .positive
        } else if stepProgress >= 0.65 {
            goalLabel = L10n.string("iphone.factor.steps_on_track")
            goalTone = .positive
        } else if stepProgress >= 0.35 {
            goalLabel = L10n.string("iphone.factor.steps_building")
            goalTone = .neutral
        } else {
            goalLabel = L10n.string("iphone.factor.steps_low")
            goalTone = .negative
        }
        factors.append(ReadinessFactor(id: "steps_goal", label: goalLabel, tone: goalTone))

        if let avg = avgSteps7d, avg > 0 {
            let delta = todaySteps - avg
            let pct = (Double(delta) / Double(avg)) * 100
            if pct >= 10 {
                factors.append(ReadinessFactor(
                    id: "steps_avg",
                    label: L10n.format("iphone.factor.steps_above_avg", Int(abs(pct).rounded())),
                    tone: .positive
                ))
            } else if pct <= -10 {
                factors.append(ReadinessFactor(
                    id: "steps_avg",
                    label: L10n.format("iphone.factor.steps_below_avg", Int(abs(pct).rounded())),
                    tone: .negative
                ))
            }
        }

        _ = dailyStepGoal
    }

    private static func appendWeeklyLoadFactor(score: Int, factors: inout [ReadinessFactor]) {
        switch score {
        case 80...100:
            factors.append(ReadinessFactor(id: "load", label: L10n.string("iphone.factor.load_high"), tone: .neutral))
        case 55..<80:
            factors.append(ReadinessFactor(id: "load", label: L10n.string("iphone.factor.load_steady"), tone: .positive))
        case 35..<55:
            factors.append(ReadinessFactor(id: "load", label: L10n.string("iphone.factor.load_light"), tone: .neutral))
        default:
            factors.append(ReadinessFactor(id: "load", label: L10n.string("iphone.factor.load_recovery"), tone: .positive))
        }
    }

    private static func appendWorkoutFactor(workoutsLast7Days: Int, factors: inout [ReadinessFactor]) {
        guard workoutsLast7Days > 0 else { return }
        if workoutsLast7Days >= 3 {
            factors.append(ReadinessFactor(
                id: "workouts",
                label: L10n.format("iphone.factor.workouts_active", workoutsLast7Days),
                tone: .positive
            ))
        } else {
            factors.append(ReadinessFactor(
                id: "workouts",
                label: L10n.format("iphone.factor.workouts_some", workoutsLast7Days),
                tone: .neutral
            ))
        }
    }

    private static func appendActivityFactor(
        moveProgress: Double,
        exerciseProgress: Double,
        factors: inout [ReadinessFactor]
    ) {
        let combined = max(moveProgress, exerciseProgress)
        guard combined >= 0.5 else { return }
        factors.append(ReadinessFactor(id: "activity", label: L10n.string("iphone.factor.activity_progress"), tone: .positive))
    }

    private static func buildDetail(
        recovery: RecoverySignals,
        todaySteps: Int,
        iPhoneMode: Bool
    ) -> String {
        let detailParts: [String] = if recovery.isHeartRateReliable {
            [
                recovery.restingHRBPM.map { L10n.format("readiness.resting_hr", $0) },
                recovery.hrvSDNNms.map { L10n.format("readiness.hrv", $0) },
            ].compactMap(\.self)
        } else {
            []
        }

        var detail = detailParts.joined(separator: " · ")
        if todaySteps > 0 {
            let stepsNote = L10n.format("readiness.steps_today", todaySteps.formatted(.number.grouping(.automatic)))
            detail = detail.isEmpty ? stepsNote : detail + " · " + stepsNote
        }
        if detail.isEmpty {
            detail = iPhoneMode
                ? L10n.string("readiness.iphone_detail")
                : L10n.string("readiness.fallback_detail")
        }
        return detail
    }
}
