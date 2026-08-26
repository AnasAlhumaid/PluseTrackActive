//
//  ReadinessEngineV2.swift
//  PulseTrack
//
//  Pure deterministic wellness-readiness estimate. Not medical advice.
//  Thresholds are product heuristics, not clinically validated boundaries.
//

import Foundation

enum ReadinessEngineV2 {
    static let algorithmVersion = ReadinessAlgorithmVersion.v2.rawValue

    static func compute(_ inputs: ReadinessV2Inputs) -> ReadinessV2Result {
        let watchMode = inputs.containsWatchHeartSamples
        var sleep = scoreSleep(inputs)
        var hrv = scoreHRV(inputs, watchMode: watchMode)
        var rhr = scoreRHR(inputs, watchMode: watchMode)
        var load = scoreLoad(inputs)

        sleep.intendedWeight = watchMode ? ReadinessV2Thresholds.watchSleepWeight : ReadinessV2Thresholds.iPhoneSleepWeight
        load.intendedWeight = watchMode ? ReadinessV2Thresholds.watchLoadWeight : ReadinessV2Thresholds.iPhoneLoadWeight
        hrv.intendedWeight = watchMode ? ReadinessV2Thresholds.watchHRVWeight : 0
        rhr.intendedWeight = watchMode ? ReadinessV2Thresholds.watchRHRWeight : 0

        if !watchMode {
            hrv = forceUnavailable(hrv, reason: .notWatchBacked, key: "readiness.v2.factor.hrv.not_watch")
            rhr = forceUnavailable(rhr, reason: .notWatchBacked, key: "readiness.v2.factor.rhr.not_watch")
        }

        var factors = [sleep, hrv, rhr, load]
        let available = factors.filter { $0.availability.isAvailable && $0.intendedWeight > 0 }
        let coverage = available.reduce(0) { $0 + $1.intendedWeight }
        let eligible = hasSufficientRecoveryEvidence(
            sleepAvailable: sleep.availability.isAvailable,
            hrvAvailable: hrv.availability.isAvailable,
            rhrAvailable: rhr.availability.isAvailable,
            watchMode: watchMode
        )

        let weightSum = coverage
        if eligible {
            for index in factors.indices {
                if factors[index].availability.isAvailable, factors[index].intendedWeight > 0, weightSum > 0 {
                    factors[index].effectiveWeight = factors[index].intendedWeight / weightSum
                } else {
                    factors[index].effectiveWeight = 0
                }
            }
        } else {
            for index in factors.indices {
                factors[index].effectiveWeight = 0
            }
        }

        let coverageConfidence = confidenceLevel(coverage: coverage)
        let confidence: ReadinessConfidence
        let rawScore: Double?
        let scoreAvailability: ReadinessFactorAvailability
        if !eligible {
            confidence = .unavailable
            rawScore = nil
            scoreAvailability = .insufficientRecoveryEvidence
        } else if coverageConfidence == .unavailable || available.isEmpty {
            confidence = coverageConfidence
            rawScore = nil
            scoreAvailability = .missing
        } else {
            confidence = coverageConfidence
            rawScore = PiecewiseLinear.clampScore(factors.reduce(0.0) { $0 + $1.contribution })
            scoreAvailability = .available
        }
        let score = Self.intScore(from: rawScore)
        let tier = tier(for: score)

        return ReadinessV2Result(
            score: score,
            tier: tier,
            confidence: confidence,
            coverage: coverage,
            algorithmVersion: algorithmVersion,
            calculatedAt: inputs.now,
            evaluationDate: inputs.evaluationDate,
            factors: factors.map(\.published),
            headlineKey: "readiness.v2.tier.\(tier.rawValue)",
            detailKey: detailKey(for: tier, watchMode: watchMode, eligible: eligible),
            confidenceKey: "readiness.v2.confidence.\(confidence.rawValue)",
            usesWatchHeartMetrics: watchMode,
            calculationIdentity: calculationIdentity(inputs: inputs, evaluationDate: inputs.evaluationDate),
            scoreAvailability: scoreAvailability
        )
    }

    static func hasSufficientRecoveryEvidence(
        sleepAvailable: Bool,
        hrvAvailable: Bool,
        rhrAvailable: Bool,
        watchMode: Bool
    ) -> Bool {
        if !watchMode {
            return sleepAvailable
        }
        if sleepAvailable { return true }
        var heartCoverage = 0.0
        if hrvAvailable { heartCoverage += ReadinessV2Thresholds.watchHRVWeight }
        if rhrAvailable { heartCoverage += ReadinessV2Thresholds.watchRHRWeight }
        return heartCoverage + 1e-9 >= ReadinessV2Thresholds.minimumPrimaryRecoveryCoverage
    }

    static func calculationIdentity(inputs: ReadinessV2Inputs, evaluationDate: Date) -> String {
        func token(_ value: Double?) -> String {
            guard let value, value.isFinite else { return "na" }
            return String(format: "%.4f", value)
        }
        let day = ReadinessDayKey.string(from: evaluationDate, calendar: inputs.calendar)
        let hrvDay = inputs.hrvSourceDay.map { ReadinessDayKey.string(from: $0, calendar: inputs.calendar) } ?? "na"
        let rhrDay = inputs.rhrSourceDay.map { ReadinessDayKey.string(from: $0, calendar: inputs.calendar) } ?? "na"
        return [
            "v2",
            day,
            inputs.containsWatchHeartSamples ? "watch" : "iphone",
            "s=\(token(inputs.sleepHours))",
            "sb=\(token(inputs.sleepBaselineHours))",
            "ss=\(token(inputs.sleepStart.map { $0.timeIntervalSince1970 }))",
            "se=\(token(inputs.sleepEnd.map { $0.timeIntervalSince1970 }))",
            "h=\(token(inputs.hrvCurrentMs))",
            "hb=\(token(inputs.hrvBaselineMs))",
            "hd=\(hrvDay)",
            "r=\(token(inputs.rhrCurrentBpm))",
            "rb=\(token(inputs.rhrBaselineBpm))",
            "rd=\(rhrDay)",
            "la=\(token(inputs.acuteLoad))",
            "lb=\(token(inputs.baselineLoad))",
        ].joined(separator: "|")
    }

    static func scoreSleepDurationAbsolute(hours: Double) -> Double {
        guard StatsMath.isValidPositive(hours) else { return .nan }
        return PiecewiseLinear.clampScore(
            PiecewiseLinear.interpolate(x: hours, points: ReadinessV2Thresholds.sleepAbsolutePoints)
        )
    }

    static func scoreSleepPersonalRatio(_ ratio: Double) -> Double {
        guard ratio.isFinite, ratio >= 0 else { return .nan }
        return PiecewiseLinear.clampScore(
            PiecewiseLinear.interpolate(x: ratio, points: ReadinessV2Thresholds.sleepPersonalPoints)
        )
    }

    static func scoreHRVRatio(_ ratio: Double) -> Double {
        guard ratio.isFinite, ratio >= 0 else { return .nan }
        return PiecewiseLinear.clampScore(
            PiecewiseLinear.interpolate(x: ratio, points: ReadinessV2Thresholds.hrvPoints)
        )
    }

    static func scoreRHRRatio(_ ratio: Double) -> Double {
        guard ratio.isFinite, ratio > 0 else { return .nan }
        return PiecewiseLinear.clampScore(
            PiecewiseLinear.interpolate(x: ratio, points: ReadinessV2Thresholds.rhrPoints)
        )
    }

    static func scoreLoadRatio(_ ratio: Double) -> Double {
        guard ratio.isFinite, ratio >= 0 else { return .nan }
        return PiecewiseLinear.clampScore(
            PiecewiseLinear.interpolate(x: ratio, points: ReadinessV2Thresholds.loadPoints)
        )
    }

    static func intScore(from raw: Double?) -> Int? {
        guard let raw, raw.isFinite else { return nil }
        return min(100, max(0, Int(raw.rounded())))
    }

    // MARK: Private scoring

    private static func scoreSleep(_ inputs: ReadinessV2Inputs) -> MutableFactor {
        var factor = MutableFactor(factorID: .sleep, unitKey: "readiness.v2.unit.hours")
        guard let hours = inputs.sleepHours, StatsMath.isValidPositive(hours) else {
            factor.availability = .missing
            factor.explanationKey = "readiness.v2.factor.sleep.missing"
            return factor
        }
        let absolute = scoreSleepDurationAbsolute(hours: hours)
        guard absolute.isFinite else {
            factor.availability = .invalidValue
            factor.currentValue = hours
            factor.explanationKey = "readiness.v2.factor.sleep.invalid"
            return factor
        }
        let combined: Double
        if let baseline = inputs.sleepBaselineHours,
           StatsMath.isValidPositive(baseline),
           inputs.sleepBaselineNightCount > 0 {
            let personal = scoreSleepPersonalRatio(hours / baseline)
            combined = personal.isFinite ? (absolute * 0.70 + personal * 0.30) : absolute
            factor.baselineValue = baseline
        } else {
            combined = absolute
        }
        factor.currentValue = hours
        factor.score = PiecewiseLinear.clampScore(combined)
        factor.availability = .available
        factor.direction = direction(for: factor.score)
        if factor.baselineValue == nil {
            factor.explanationKey = "readiness.v2.factor.sleep.\(factor.direction.rawKey).absolute"
        } else {
            factor.explanationKey = "readiness.v2.factor.sleep.\(factor.direction.rawKey)"
        }
        return factor
    }

    private static func scoreHRV(_ inputs: ReadinessV2Inputs, watchMode: Bool) -> MutableFactor {
        var factor = MutableFactor(factorID: .hrv, unitKey: "readiness.v2.unit.ms")
        guard watchMode else {
            factor.availability = .notWatchBacked
            factor.explanationKey = "readiness.v2.factor.hrv.not_watch"
            return factor
        }
        guard let current = inputs.hrvCurrentMs, let asOf = inputs.hrvCurrentAsOf else {
            factor.availability = .missing
            factor.explanationKey = "readiness.v2.factor.hrv.missing"
            return factor
        }
        guard current.isFinite, ReadinessV2Thresholds.hrvValidRange.contains(current) else {
            factor.availability = .invalidValue
            factor.currentValue = current
            factor.explanationKey = "readiness.v2.factor.hrv.invalid"
            return factor
        }
        if inputs.now.timeIntervalSince(asOf) > ReadinessV2Thresholds.hrvFreshness {
            factor.availability = .stale
            factor.currentValue = current
            factor.explanationKey = "readiness.v2.factor.hrv.stale"
            return factor
        }
        guard let baseline = inputs.hrvBaselineMs,
              StatsMath.isValidPositive(baseline),
              inputs.hrvBaselineDayCount >= ReadinessV2Thresholds.minimumHeartBaselineDays else {
            factor.availability = .insufficientBaseline
            factor.currentValue = current
            factor.explanationKey = "readiness.v2.factor.hrv.insufficient_baseline"
            return factor
        }
        let score = scoreHRVRatio(current / baseline)
        guard score.isFinite else {
            factor.availability = .invalidValue
            factor.currentValue = current
            factor.baselineValue = baseline
            factor.explanationKey = "readiness.v2.factor.hrv.invalid"
            return factor
        }
        factor.score = score
        factor.currentValue = current
        factor.baselineValue = baseline
        factor.availability = .available
        factor.direction = direction(for: score)
        factor.explanationKey = "readiness.v2.factor.hrv.\(factor.direction.rawKey)"
        return factor
    }

    private static func scoreRHR(_ inputs: ReadinessV2Inputs, watchMode: Bool) -> MutableFactor {
        var factor = MutableFactor(factorID: .restingHR, unitKey: "readiness.v2.unit.bpm")
        guard watchMode else {
            factor.availability = .notWatchBacked
            factor.explanationKey = "readiness.v2.factor.rhr.not_watch"
            return factor
        }
        guard let current = inputs.rhrCurrentBpm, let asOf = inputs.rhrCurrentAsOf else {
            factor.availability = .missing
            factor.explanationKey = "readiness.v2.factor.rhr.missing"
            return factor
        }
        guard current.isFinite, ReadinessV2Thresholds.rhrValidRange.contains(current) else {
            factor.availability = .invalidValue
            factor.currentValue = current
            factor.explanationKey = "readiness.v2.factor.rhr.invalid"
            return factor
        }
        if inputs.now.timeIntervalSince(asOf) > ReadinessV2Thresholds.rhrFreshness {
            factor.availability = .stale
            factor.currentValue = current
            factor.explanationKey = "readiness.v2.factor.rhr.stale"
            return factor
        }
        guard let baseline = inputs.rhrBaselineBpm,
              StatsMath.isValidPositive(baseline),
              inputs.rhrBaselineDayCount >= ReadinessV2Thresholds.minimumHeartBaselineDays else {
            factor.availability = .insufficientBaseline
            factor.currentValue = current
            factor.explanationKey = "readiness.v2.factor.rhr.insufficient_baseline"
            return factor
        }
        let score = scoreRHRRatio(current / baseline)
        guard score.isFinite else {
            factor.availability = .invalidValue
            factor.currentValue = current
            factor.baselineValue = baseline
            factor.explanationKey = "readiness.v2.factor.rhr.invalid"
            return factor
        }
        factor.score = score
        factor.currentValue = current
        factor.baselineValue = baseline
        factor.availability = .available
        factor.direction = direction(for: score)
        factor.explanationKey = "readiness.v2.factor.rhr.\(factor.direction.rawKey)"
        return factor
    }

    private static func scoreLoad(_ inputs: ReadinessV2Inputs) -> MutableFactor {
        var factor = MutableFactor(factorID: .recentLoad, unitKey: "readiness.v2.unit.ratio")
        let hasAnyLoad = inputs.acuteLoad != nil || inputs.baselineLoad != nil || inputs.acuteDayCount > 0
        guard inputs.acuteDayCount >= ReadinessV2Thresholds.minimumLoadAcuteDays,
              inputs.baselineDayCount >= ReadinessV2Thresholds.minimumLoadBaselineDays,
              let acute = inputs.acuteLoad,
              let baseline = inputs.baselineLoad,
              StatsMath.isValidPositive(baseline),
              acute.isFinite else {
            factor.availability = hasAnyLoad ? .insufficientBaseline : .missing
            factor.explanationKey = "readiness.v2.factor.load.insufficient"
            factor.currentValue = inputs.acuteLoad
            factor.baselineValue = inputs.baselineLoad
            return factor
        }
        let ratio = max(acute / baseline, 0)
        let score = scoreLoadRatio(ratio)
        guard score.isFinite else {
            factor.availability = .invalidValue
            factor.currentValue = acute
            factor.baselineValue = baseline
            factor.explanationKey = "readiness.v2.factor.load.invalid"
            return factor
        }
        factor.score = score
        factor.currentValue = acute
        factor.baselineValue = baseline
        factor.availability = .available
        if ratio <= ReadinessV2Thresholds.loadUsualMaxRatio {
            factor.direction = .positive
            factor.explanationKey = "readiness.v2.factor.load.positive"
        } else {
            factor.direction = direction(for: score)
            factor.explanationKey = "readiness.v2.factor.load.attention"
        }
        return factor
    }

    private static func confidenceLevel(coverage: Double) -> ReadinessConfidence {
        let coverage = coverage + 1e-9
        if coverage >= ReadinessV2Thresholds.highCoverage { return .high }
        if coverage >= ReadinessV2Thresholds.mediumCoverage { return .medium }
        if coverage >= ReadinessV2Thresholds.lowCoverage { return .low }
        return .unavailable
    }

    private static func tier(for score: Int?) -> ReadinessTier {
        guard let score else { return .unavailable }
        switch score {
        case 85...100: return .high
        case 70...84: return .good
        case 50...69: return .balanced
        default: return .recovery
        }
    }

    private static func direction(for score: Double?) -> ReadinessFactorDirection {
        guard let score else { return .unavailable }
        if score >= 85 { return .positive }
        if score >= 50 { return .neutral }
        return .attention
    }

    private static func detailKey(for tier: ReadinessTier, watchMode: Bool, eligible: Bool) -> String {
        if !eligible { return "readiness.v2.detail.insufficient_recovery" }
        if tier == .unavailable { return "readiness.v2.detail.unavailable" }
        if !watchMode { return "readiness.v2.detail.iphone.\(tier.rawValue)" }
        return "readiness.v2.detail.\(tier.rawValue)"
    }

    private static func forceUnavailable(
        _ factor: MutableFactor,
        reason: ReadinessFactorAvailability,
        key: String
    ) -> MutableFactor {
        var copy = factor
        copy.availability = reason
        copy.score = nil
        copy.effectiveWeight = 0
        copy.intendedWeight = 0
        copy.direction = .unavailable
        copy.explanationKey = key
        return copy
    }
}

enum ReadinessDayKey {
    static func string(from date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }
}

private struct MutableFactor {
    let factorID: ReadinessFactorID
    var score: Double?
    var intendedWeight: Double = 0
    var effectiveWeight: Double = 0
    var availability: ReadinessFactorAvailability = .missing
    var currentValue: Double?
    var baselineValue: Double?
    var direction: ReadinessFactorDirection = .unavailable
    var explanationKey: String
    let unitKey: String

    init(factorID: ReadinessFactorID, unitKey: String) {
        self.factorID = factorID
        self.unitKey = unitKey
        self.explanationKey = "readiness.v2.factor.\(factorID.rawValue).missing"
    }

    var contribution: Double {
        guard let score, availability.isAvailable else { return 0 }
        return score * effectiveWeight
    }

    var published: ReadinessFactorV2 {
        ReadinessFactorV2(
            factorID: factorID,
            score: score,
            intendedWeight: intendedWeight,
            effectiveWeight: effectiveWeight,
            availability: availability,
            currentValue: currentValue,
            baselineValue: baselineValue,
            direction: direction,
            explanationKey: explanationKey,
            unitKey: unitKey
        )
    }
}

extension ReadinessFactorDirection {
    var rawKey: String {
        switch self {
        case .positive: return "positive"
        case .neutral: return "neutral"
        case .attention: return "attention"
        case .unavailable: return "unavailable"
        }
    }
}
