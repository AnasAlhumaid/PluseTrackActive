//
//  ReadinessEvidenceGateTests.swift
//  PulseTrackTests
//

import Foundation
import Testing
@testable import PulseTrack

struct ReadinessEvidenceGateTests {
    @Test func loadOnlyDoesNotProduceReadinessScore() {
        let result = ReadinessEngineV2.compute(Self.loadOnlyIPhone())
        #expect(result.score == nil)
        #expect(result.tier == .unavailable)
        #expect(result.confidence == .unavailable)
        #expect(result.scoreAvailability == .insufficientRecoveryEvidence)
        let load = result.factors.first { $0.factorID == .recentLoad }
        #expect(load?.availability == .available)
        #expect(load?.score == 100)
        #expect(load?.effectiveWeight == 0)
    }

    @Test func iPhoneWithoutSleepDoesNotProduceScore() {
        let result = ReadinessEngineV2.compute(Self.loadOnlyIPhone())
        #expect(result.usesIPhoneMode)
        #expect(result.score == nil)
        #expect(result.headlineKey == "readiness.v2.tier.unavailable")
    }

    @Test func iPhoneSleepOnlyCanProduceMediumConfidenceScore() {
        var inputs = Self.loadOnlyIPhone()
        inputs.acuteLoad = nil
        inputs.baselineLoad = nil
        inputs.acuteDayCount = 0
        inputs.baselineDayCount = 0
        inputs.sleepHours = 8
        inputs.sleepBaselineHours = 7.8
        inputs.sleepBaselineNightCount = 10
        let result = ReadinessEngineV2.compute(inputs)
        #expect(result.score != nil)
        #expect(result.confidence == .medium)
        #expect(abs(result.coverage - 0.70) < 0.0001)
    }

    @Test func iPhoneSleepAndLoadCanProduceScore() {
        var inputs = Self.loadOnlyIPhone()
        inputs.sleepHours = 8
        inputs.sleepBaselineHours = 7.8
        inputs.sleepBaselineNightCount = 10
        let result = ReadinessEngineV2.compute(inputs)
        #expect(result.score != nil)
        #expect(result.confidence == .high)
        #expect(result.usesIPhoneMode)
    }

    @Test func watchHRVOnlyDoesNotProduceScore() {
        var inputs = ReadinessV2WeightingTests.watchInputs()
        inputs.sleepHours = nil
        inputs.rhrCurrentBpm = nil
        inputs.rhrCurrentAsOf = nil
        inputs.acuteLoad = nil
        inputs.baselineLoad = nil
        inputs.acuteDayCount = 0
        inputs.baselineDayCount = 0
        let result = ReadinessEngineV2.compute(inputs)
        #expect(abs(result.coverage - 0.30) < 0.0001)
        #expect(result.score == nil)
        #expect(result.scoreAvailability == .insufficientRecoveryEvidence)
        #expect(result.factors.first { $0.factorID == .hrv }?.availability == .available)
    }

    @Test func watchRHROnlyDoesNotProduceScore() {
        var inputs = ReadinessV2WeightingTests.watchInputs()
        inputs.sleepHours = nil
        inputs.hrvCurrentMs = nil
        inputs.hrvCurrentAsOf = nil
        inputs.acuteLoad = nil
        inputs.baselineLoad = nil
        inputs.acuteDayCount = 0
        inputs.baselineDayCount = 0
        let result = ReadinessEngineV2.compute(inputs)
        #expect(abs(result.coverage - 0.20) < 0.0001)
        #expect(result.score == nil)
        #expect(result.factors.first { $0.factorID == .restingHR }?.availability == .available)
    }

    @Test func watchHRVAndRHRCanProduceScore() {
        var inputs = ReadinessV2WeightingTests.watchInputs()
        inputs.sleepHours = nil
        inputs.acuteLoad = nil
        inputs.baselineLoad = nil
        inputs.acuteDayCount = 0
        inputs.baselineDayCount = 0
        let result = ReadinessEngineV2.compute(inputs)
        #expect(result.score != nil)
        #expect(abs(result.coverage - 0.50) < 0.0001)
        #expect(result.confidence == .medium)
    }

    @Test func watchSleepOnlyCanProduceScore() {
        var inputs = ReadinessV2WeightingTests.watchInputs()
        inputs.hrvCurrentMs = nil
        inputs.hrvCurrentAsOf = nil
        inputs.rhrCurrentBpm = nil
        inputs.rhrCurrentAsOf = nil
        inputs.acuteLoad = nil
        inputs.baselineLoad = nil
        inputs.acuteDayCount = 0
        inputs.baselineDayCount = 0
        let result = ReadinessEngineV2.compute(inputs)
        #expect(result.score != nil)
        #expect(result.confidence == .low)
        #expect(abs(result.coverage - 0.35) < 0.0001)
    }

    @Test func today1400StepsDoNotMakeLoadOnlyEligible() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 16))!
        let today = calendar.startOfDay(for: now)
        var steps: [DailyStepCount] = []
        var exercise: [DailyExerciseMinutes] = []
        for offset in 0..<28 {
            let day = calendar.date(byAdding: .day, value: -offset, to: today)!
            steps.append(DailyStepCount(dayStart: day, steps: offset == 0 ? 1_400 : 8_200))
            exercise.append(DailyExerciseMinutes(dayStart: day, minutes: offset == 0 ? 0 : 34))
        }
        let bundle = ReadinessHistoryBundle(
            sleepNights: [],
            hrvSamples: [],
            dailyHRV: [],
            dailyRHR: [],
            dailySteps: steps,
            dailyExercise: exercise,
            containsWatchHeartSamples: false
        )
        let first = ReadinessInputBuilder.make(now: now, calendar: calendar, bundle: bundle)
        let firstResult = ReadinessEngineV2.compute(first)
        #expect(firstResult.score == nil)
        #expect(firstResult.factors.first { $0.factorID == .recentLoad }?.score == 100)

        var extraToday = steps
        extraToday[0] = DailyStepCount(dayStart: today, steps: 40_000)
        let secondBundle = ReadinessHistoryBundle(
            sleepNights: [],
            hrvSamples: [],
            dailyHRV: [],
            dailyRHR: [],
            dailySteps: extraToday,
            dailyExercise: exercise,
            containsWatchHeartSamples: false
        )
        let second = ReadinessEngineV2.compute(ReadinessInputBuilder.make(now: now, calendar: calendar, bundle: secondBundle))
        #expect(second.score == nil)
        #expect(firstResult.calculationIdentity == second.calculationIdentity)
        #expect(firstResult.factors.first { $0.factorID == .recentLoad }?.currentValue == second.factors.first { $0.factorID == .recentLoad }?.currentValue)
    }

    @Test func reportedFixtureDisplaysUnavailableScore() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 5, day: 1, hour: 10))!
        let result = MockReadinessData.result(scenario: .iPhoneLoadOnly, now: now, calendar: calendar)
        #expect(result.score == nil)
        #expect(ReadinessPresentation.scoreText(result.score) == "--")
        #expect(result.tier == .unavailable)
        #expect(result.confidence == .unavailable)
        #expect(result.factors.first { $0.factorID == .recentLoad }?.availability == .available)
    }

    static func loadOnlyIPhone(now: Date = Date(timeIntervalSince1970: 1_700_000_000)) -> ReadinessV2Inputs {
        var inputs = ReadinessV2Inputs.empty(now: now, calendar: Calendar(identifier: .gregorian))
        inputs.containsWatchHeartSamples = false
        inputs.acuteLoad = 2_000
        inputs.baselineLoad = 8_000
        inputs.acuteDayCount = 7
        inputs.baselineDayCount = 21
        return inputs
    }
}

struct ReadinessEvidencePresentationTests {
    @Test func missingSleepIsNotMentionedAsSupportingTheScore() {
        let result = ReadinessEngineV2.compute(ReadinessEvidenceGateTests.loadOnlyIPhone())
        let detail = ReadinessPresentation.detail(result)
        #expect(detail.contains("Recent activity alone") || detail.contains("النشاط السابق"))
        #expect(!detail.contains("Sleep and recent activity"))
        #expect(!detail.contains("near your usual range"))
        #expect(!detail.contains("Last night"))
        #expect(!detail.contains("النوم والنشاط الأخير قريبان"))
        #expect(result.headlineKey == "readiness.v2.tier.unavailable")
        #expect(ReadinessPresentation.headline(result) == L10n.string("readiness.v2.tier.unavailable"))
    }

    @Test func recentLoadPresentationDoesNotExposeRawCompositeUnits() {
        let result = ReadinessEngineV2.compute(ReadinessEvidenceGateTests.loadOnlyIPhone())
        let load = result.factors.first { $0.factorID == .recentLoad }!
        let comparison = ReadinessPresentation.loadComparisonText(for: load)
        let percent = ReadinessPresentation.loadPercentOfUsual(for: load) ?? ""
        let status = ReadinessPresentation.factorScoreText(load)
        #expect(!comparison.contains("×"))
        #expect(!percent.contains("×"))
        #expect(!status.contains("×"))
        #expect(!comparison.contains("799"))
        #expect(status != "100")
        #expect(comparison == L10n.string("readiness.v2.factor.load.band.below")
            || comparison == L10n.string("readiness.v2.factor.load.band.within"))
    }

    @Test func recentLoadPresentationDoesNotClaim100PercentContribution() {
        let result = ReadinessEngineV2.compute(ReadinessEvidenceGateTests.loadOnlyIPhone())
        let load = result.factors.first { $0.factorID == .recentLoad }!
        let footnote = ReadinessPresentation.factorFootnote(load, result: result)
        #expect(footnote == L10n.string("readiness.v2.factor.load.not_enough"))
        #expect(!(footnote?.contains("100%") ?? false))
        #expect(footnote != L10n.format("readiness.v2.contribution", 100))

        var eligible = ReadinessEvidenceGateTests.loadOnlyIPhone()
        eligible.sleepHours = 8
        eligible.sleepBaselineHours = 7.8
        eligible.sleepBaselineNightCount = 10
        let scored = ReadinessEngineV2.compute(eligible)
        let scoredLoad = scored.factors.first { $0.factorID == .recentLoad }!
        let intended = ReadinessPresentation.factorFootnote(scoredLoad, result: scored)
        #expect(intended?.contains("30") == true)
        #expect(!(intended?.contains("100") == true))
    }

    @Test func iPhoneSleepOnlyDetailDoesNotClaimLoadSupport() {
        var inputs = ReadinessEvidenceGateTests.loadOnlyIPhone()
        inputs.acuteLoad = nil
        inputs.baselineLoad = nil
        inputs.acuteDayCount = 0
        inputs.baselineDayCount = 0
        inputs.sleepHours = 8
        let result = ReadinessEngineV2.compute(inputs)
        let detail = ReadinessPresentation.detail(result)
        #expect(!detail.contains("Sleep and recent activity"))
        #expect(!detail.contains("النوم والنشاط الأخير"))
    }

    @Test func widgetShowsDashesForLoadOnlyEvidence() {
        let result = ReadinessEngineV2.compute(ReadinessEvidenceGateTests.loadOnlyIPhone())
        var snapshot = PersistedWidgetSnapshot.empty
        snapshot.algorithmVersion = 2
        snapshot.readiness = result.score ?? 100
        snapshot.readinessScoreV2 = result.score
        snapshot.hasReadinessScore = result.score != nil
        snapshot.headline = ReadinessPresentation.headline(result)
        #expect(snapshot.displayedReadinessText == "--")
        #expect(snapshot.displayedReadinessScore == nil)
        #expect(snapshot.headline == L10n.string("readiness.v2.tier.unavailable")
            || snapshot.headline == "More data needed"
            || snapshot.headline.contains("بيانات"))
    }
}
