//
//  ReadinessEngineV2Tests.swift
//  PulseTrackTests
//

import Foundation
import Testing
@testable import PulseTrack

struct PiecewiseLinearTests {
    @Test func interpolatesBetweenPoints() {
        let value = PiecewiseLinear.interpolate(x: 4.5, points: [(4, 10), (5, 40)])
        #expect(abs(value - 25) < 0.0001)
    }

    @Test func plateausOutsideRange() {
        #expect(PiecewiseLinear.interpolate(x: 1, points: [(4, 10), (5, 40)]) == 10)
        #expect(PiecewiseLinear.interpolate(x: 12, points: [(7.5, 100), (9, 100)]) == 100)
    }

    @Test func rejectsNonFiniteInput() {
        #expect(PiecewiseLinear.interpolate(x: .nan, points: [(0, 0), (1, 1)]).isNaN)
        #expect(PiecewiseLinear.interpolate(x: .infinity, points: [(0, 0), (1, 1)]).isNaN)
        #expect(PiecewiseLinear.clampScore(.nan).isNaN)
        #expect(PiecewiseLinear.clampScore(-4) == 0)
        #expect(PiecewiseLinear.clampScore(140) == 100)
    }
}

struct ReadinessV2InterpolationTests {
    @Test func sleepAbsoluteExactPoints() {
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: 4) == 10)
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: 5) == 40)
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: 6) == 70)
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: 7) == 90)
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: 7.5) == 100)
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: 9) == 100)
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: 11) == 100)
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: 3) == 10)
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: 0).isNaN)
        #expect(ReadinessEngineV2.scoreSleepDurationAbsolute(hours: .nan).isNaN)
    }

    @Test func sleepPersonalExactPoints() {
        #expect(ReadinessEngineV2.scoreSleepPersonalRatio(0.70) == 35)
        #expect(ReadinessEngineV2.scoreSleepPersonalRatio(0.80) == 60)
        #expect(ReadinessEngineV2.scoreSleepPersonalRatio(0.90) == 80)
        #expect(ReadinessEngineV2.scoreSleepPersonalRatio(1.00) == 100)
        #expect(ReadinessEngineV2.scoreSleepPersonalRatio(1.20) == 100)
        #expect(ReadinessEngineV2.scoreSleepPersonalRatio(0.50) == 35)
        let mid = ReadinessEngineV2.scoreSleepPersonalRatio(0.85)
        #expect(abs(mid - 70) < 0.0001)
    }

    @Test func hrvExactPoints() {
        #expect(ReadinessEngineV2.scoreHRVRatio(0.60) == 5)
        #expect(ReadinessEngineV2.scoreHRVRatio(0.70) == 25)
        #expect(ReadinessEngineV2.scoreHRVRatio(0.80) == 50)
        #expect(ReadinessEngineV2.scoreHRVRatio(0.90) == 75)
        #expect(ReadinessEngineV2.scoreHRVRatio(1.00) == 90)
        #expect(ReadinessEngineV2.scoreHRVRatio(1.10) == 100)
        #expect(ReadinessEngineV2.scoreHRVRatio(1.40) == 100)
        #expect(ReadinessEngineV2.scoreHRVRatio(-1).isNaN)
    }

    @Test func rhrExactPoints() {
        #expect(ReadinessEngineV2.scoreRHRRatio(0.96) == 100)
        #expect(ReadinessEngineV2.scoreRHRRatio(1.00) == 90)
        #expect(ReadinessEngineV2.scoreRHRRatio(1.04) == 75)
        #expect(ReadinessEngineV2.scoreRHRRatio(1.08) == 50)
        #expect(ReadinessEngineV2.scoreRHRRatio(1.12) == 25)
        #expect(ReadinessEngineV2.scoreRHRRatio(1.16) == 5)
        #expect(ReadinessEngineV2.scoreRHRRatio(0.90) == 100)
        #expect(ReadinessEngineV2.scoreRHRRatio(1.30) == 5)
        #expect(ReadinessEngineV2.scoreRHRRatio(0).isNaN)
    }

    @Test func loadExactPointsAndLowActivityBonus() {
        #expect(ReadinessEngineV2.scoreLoadRatio(1.20) == 100)
        #expect(ReadinessEngineV2.scoreLoadRatio(1.40) == 85)
        #expect(ReadinessEngineV2.scoreLoadRatio(1.70) == 65)
        #expect(ReadinessEngineV2.scoreLoadRatio(2.00) == 40)
        #expect(ReadinessEngineV2.scoreLoadRatio(0.50) == 100)
        #expect(ReadinessEngineV2.scoreLoadRatio(3.00) == 40)
    }
}

struct ReadinessV2WeightingTests {
    @Test func watchModeUsesAllFourWeights() {
        let result = ReadinessEngineV2.compute(Self.watchInputs())
        #expect(result.score != nil)
        #expect(result.score! >= 0 && result.score! <= 100)
        #expect(result.confidence == .high)
        #expect(abs(result.coverage - 1.0) < 0.0001)
        #expect(result.usesWatchHeartMetrics)
        let weights = Dictionary(uniqueKeysWithValues: result.factors.map { ($0.factorID, $0.effectiveWeight) })
        #expect(abs((weights[.sleep] ?? 0) - 0.35) < 0.0001)
        #expect(abs((weights[.hrv] ?? 0) - 0.30) < 0.0001)
        #expect(abs((weights[.restingHR] ?? 0) - 0.20) < 0.0001)
        #expect(abs((weights[.recentLoad] ?? 0) - 0.15) < 0.0001)
    }

    @Test func iPhoneModeUsesSleepAndLoadOnly() {
        var inputs = Self.watchInputs()
        inputs.containsWatchHeartSamples = false
        let result = ReadinessEngineV2.compute(inputs)
        #expect(result.usesIPhoneMode)
        #expect(abs(result.coverage - 1.0) < 0.0001)
        #expect(result.confidence == .high)
        let sleep = result.factors.first { $0.factorID == .sleep }
        let load = result.factors.first { $0.factorID == .recentLoad }
        let hrv = result.factors.first { $0.factorID == .hrv }
        #expect(abs((sleep?.effectiveWeight ?? 0) - 0.70) < 0.0001)
        #expect(abs((load?.effectiveWeight ?? 0) - 0.30) < 0.0001)
        #expect(hrv?.availability == .notWatchBacked)
        #expect(hrv?.effectiveWeight == 0)
    }

    @Test func missingFactorsRenormalize() {
        var inputs = Self.watchInputs()
        inputs.rhrCurrentBpm = nil
        inputs.rhrCurrentAsOf = nil
        inputs.acuteLoad = nil
        inputs.baselineLoad = nil
        inputs.acuteDayCount = 0
        inputs.baselineDayCount = 0
        let result = ReadinessEngineV2.compute(inputs)
        #expect(abs(result.coverage - 0.65) < 0.0001)
        let available = result.factors.filter { $0.availability.isAvailable }
        let sum = available.reduce(0) { $0 + $1.effectiveWeight }
        #expect(abs(sum - 1.0) < 0.0001)
        #expect(result.confidence == .medium)
    }

    @Test func emptyInputsHaveNoDefaultScore() {
        let result = ReadinessEngineV2.compute(.empty(now: Date(timeIntervalSince1970: 1_700_000_000)))
        #expect(result.score == nil)
        #expect(result.confidence == .unavailable)
        #expect(result.algorithmVersion == 2)
        #expect(result.coverage < 0.25)
    }

    static func watchInputs(now: Date = Date(timeIntervalSince1970: 1_700_000_000)) -> ReadinessV2Inputs {
        var inputs = ReadinessV2Inputs.empty(now: now, calendar: Calendar(identifier: .gregorian))
        inputs.sleepHours = 8
        inputs.sleepBaselineHours = 7.8
        inputs.sleepBaselineNightCount = 14
        inputs.hrvCurrentMs = 55
        inputs.hrvCurrentAsOf = now.addingTimeInterval(-8 * 3600)
        inputs.hrvBaselineMs = 50
        inputs.hrvBaselineDayCount = 28
        inputs.rhrCurrentBpm = 56
        inputs.rhrCurrentAsOf = now.addingTimeInterval(-8 * 3600)
        inputs.rhrBaselineBpm = 58
        inputs.rhrBaselineDayCount = 28
        inputs.acuteLoad = 8_000
        inputs.baselineLoad = 8_000
        inputs.acuteDayCount = 7
        inputs.baselineDayCount = 21
        inputs.containsWatchHeartSamples = true
        return inputs
    }
}

struct ReadinessV2ConfidenceTests {
    @Test func highMediumLowUnavailableBoundaries() {
        var high = ReadinessV2WeightingTests.watchInputs()
        #expect(ReadinessEngineV2.compute(high).confidence == .high)

        high.rhrCurrentBpm = nil
        high.rhrCurrentAsOf = nil
        #expect(abs(ReadinessEngineV2.compute(high).coverage - 0.80) < 0.0001)
        #expect(ReadinessEngineV2.compute(high).confidence == .high)

        var medium = high
        medium.acuteLoad = nil
        medium.baselineLoad = nil
        medium.acuteDayCount = 0
        #expect(abs(ReadinessEngineV2.compute(medium).coverage - 0.65) < 0.0001)
        #expect(ReadinessEngineV2.compute(medium).confidence == .medium)

        var low = ReadinessV2Inputs.empty(now: high.now, calendar: high.calendar)
        low.containsWatchHeartSamples = true
        low.sleepHours = 8
        #expect(abs(ReadinessEngineV2.compute(low).coverage - 0.35) < 0.0001)
        #expect(ReadinessEngineV2.compute(low).confidence == .low)

        let unavailable = ReadinessEngineV2.compute(.empty(now: high.now, calendar: high.calendar))
        #expect(unavailable.confidence == .unavailable)
        #expect(unavailable.score == nil)
    }

    @Test func staleHRVIsUnavailableNotLowScoring() {
        var inputs = ReadinessV2WeightingTests.watchInputs()
        inputs.hrvCurrentAsOf = inputs.now.addingTimeInterval(-40 * 3600)
        let result = ReadinessEngineV2.compute(inputs)
        let hrv = result.factors.first { $0.factorID == .hrv }
        #expect(hrv?.availability == .stale)
        #expect(hrv?.score == nil)
        #expect(result.coverage < 1)
    }

    @Test func staleRHRIsUnavailableNotLowScoring() {
        var inputs = ReadinessV2WeightingTests.watchInputs()
        inputs.rhrCurrentAsOf = inputs.now.addingTimeInterval(-50 * 3600)
        let rhr = ReadinessEngineV2.compute(inputs).factors.first { $0.factorID == .restingHR }
        #expect(rhr?.availability == .stale)
        #expect(rhr?.score == nil)
    }

    @Test func insufficientHRVBaseline() {
        var inputs = ReadinessV2WeightingTests.watchInputs()
        inputs.hrvBaselineDayCount = 6
        let hrv = ReadinessEngineV2.compute(inputs).factors.first { $0.factorID == .hrv }
        #expect(hrv?.availability == .insufficientBaseline)
    }

    @Test func missingSleepIsUnavailableNotZero() {
        var inputs = ReadinessV2WeightingTests.watchInputs()
        inputs.sleepHours = nil
        let result = ReadinessEngineV2.compute(inputs)
        let sleep = result.factors.first { $0.factorID == .sleep }
        #expect(sleep?.availability == .missing)
        #expect(sleep?.score == nil)
        #expect(result.score != 0 || result.confidence != .unavailable)
    }

    @Test func iPhoneOnlyCanBeHighConfidence() {
        var inputs = ReadinessV2Inputs.empty(now: Date(timeIntervalSince1970: 1_700_000_000))
        inputs.containsWatchHeartSamples = false
        inputs.sleepHours = 8
        inputs.sleepBaselineHours = 7.8
        inputs.sleepBaselineNightCount = 10
        inputs.acuteLoad = 7_000
        inputs.baselineLoad = 7_000
        inputs.acuteDayCount = 7
        inputs.baselineDayCount = 21
        let result = ReadinessEngineV2.compute(inputs)
        #expect(result.usesIPhoneMode)
        #expect(result.confidence == .high)
        #expect(result.score != nil)
        #expect(result.detailKey.contains("iphone"))
    }
}

struct SleepIntervalMathTests {
    @Test func overlappingIntervalsAreUnioned() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let a = (start, start.addingTimeInterval(4 * 3600))
        let b = (start.addingTimeInterval(2 * 3600), start.addingTimeInterval(5 * 3600))
        let duration = SleepIntervalMath.unionDuration([a, b])
        #expect(abs(duration - 5 * 3600) < 0.5)
    }

    @Test func inBedIsNotPassedToUnion() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let asleep = [(start, start.addingTimeInterval(7 * 3600))]
        #expect(SleepIntervalMath.unionDuration(asleep) == 7 * 3600)
    }

    @Test func multipleStagesAndSources() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let end = Date(timeIntervalSince1970: 1_700_010_000)
        let start = end.addingTimeInterval(-8 * 3600)
        let core = (start, start.addingTimeInterval(4 * 3600))
        let rem = (start.addingTimeInterval(3.5 * 3600), start.addingTimeInterval(6 * 3600))
        let deep = (start.addingTimeInterval(6 * 3600), end)
        let nights = SleepIntervalMath.nights(from: [core, rem, deep], now: end.addingTimeInterval(3600), calendar: calendar)
        #expect(nights.count == 1)
        #expect(abs(nights[0].asleepHours - 8) < 0.05)
    }

    @Test func daylightSavingBoundaryDoesNotDoubleCount() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 1))!
        let overlapA = (start, start.addingTimeInterval(4 * 3600))
        let overlapB = (start.addingTimeInterval(3600), start.addingTimeInterval(5 * 3600))
        let duration = SleepIntervalMath.unionDuration([overlapA, overlapB])
        #expect(abs(duration - 5 * 3600) < 1)
    }
}

struct ReadinessInputBuilderTests {
    @Test func dailyHRVMedianAndBaselineExcludeCurrentDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9))!
        var hrv: [DailyHRV] = []
        for offset in 0..<28 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            let value = offset == 0 ? 80.0 : 40.0
            hrv.append(DailyHRV(dayStart: day, ms: value, asOf: day.addingTimeInterval(8 * 3600)))
        }
        let inputs = ReadinessInputBuilder.make(
            now: now,
            calendar: calendar,
            bundle: ReadinessHistoryBundle(
                sleepNights: [],
                dailyHRV: hrv,
                dailyRHR: [],
                dailySteps: [],
                dailyExercise: [],
                containsWatchHeartSamples: true
            )
        )
        #expect(inputs.hrvCurrentMs == 80)
        #expect(inputs.hrvBaselineMs == 40)
        #expect(inputs.hrvBaselineDayCount == 27)
    }

    @Test func rhrBaselineExcludesCurrentDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9))!
        var samples: [DailyRestingHR] = []
        for offset in 0..<10 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            samples.append(DailyRestingHR(dayStart: day, bpm: offset == 0 ? 70 : 60, asOf: day.addingTimeInterval(8 * 3600)))
        }
        let inputs = ReadinessInputBuilder.make(
            now: now,
            calendar: calendar,
            bundle: ReadinessHistoryBundle(
                sleepNights: [],
                dailyHRV: [],
                dailyRHR: samples,
                dailySteps: [],
                dailyExercise: [],
                containsWatchHeartSamples: true
            )
        )
        #expect(inputs.rhrCurrentBpm == 70)
        #expect(inputs.rhrBaselineBpm == 60)
        #expect(inputs.rhrBaselineDayCount == 9)
    }

    @Test func completedDayLoadIgnoresToday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 20, hour: 18))!
        let today = calendar.startOfDay(for: now)
        var steps: [DailyStepCount] = []
        var exercise: [DailyExerciseMinutes] = []
        for offset in 0..<40 {
            let day = calendar.date(byAdding: .day, value: -offset, to: today)!
            steps.append(DailyStepCount(dayStart: day, steps: offset == 0 ? 50_000 : 8_000))
            exercise.append(DailyExerciseMinutes(dayStart: day, minutes: offset == 0 ? 200 : 30))
        }
        let inputs = ReadinessInputBuilder.make(
            now: now,
            calendar: calendar,
            bundle: ReadinessHistoryBundle(
                sleepNights: [],
                dailyHRV: [],
                dailyRHR: [],
                dailySteps: steps,
                dailyExercise: exercise,
                containsWatchHeartSamples: false
            )
        )
        let usual = ReadinessInputBuilder.dailyLoad(steps: 8_000, exerciseMinutes: 30)
        let todayLoad = ReadinessInputBuilder.dailyLoad(steps: 50_000, exerciseMinutes: 200)
        #expect(inputs.acuteDayCount == 7)
        #expect(inputs.baselineDayCount == 21)
        #expect(abs((inputs.acuteLoad ?? 0) - usual) < 0.5)
        #expect(abs((inputs.baselineLoad ?? 0) - usual) < 0.5)
        #expect((inputs.acuteLoad ?? 0) < todayLoad / 2)
    }
}

struct ReadinessV2BehaviorTests {
    @Test func identicalInputsAreDeterministic() {
        let inputs = ReadinessV2WeightingTests.watchInputs()
        let a = ReadinessEngineV2.compute(inputs)
        let b = ReadinessEngineV2.compute(inputs)
        #expect(a.score == b.score)
        #expect(a.calculationIdentity == b.calculationIdentity)
        #expect(a.coverage == b.coverage)
    }

    @Test func sleepAffectsWatchAndIPhone() {
        var watch = ReadinessV2WeightingTests.watchInputs()
        let rested = ReadinessEngineV2.compute(watch)
        watch.sleepHours = 4
        let short = ReadinessEngineV2.compute(watch)
        #expect((rested.score ?? 0) > (short.score ?? 0))

        var phone = watch
        phone.containsWatchHeartSamples = false
        phone.sleepHours = 8
        let phoneRested = ReadinessEngineV2.compute(phone)
        phone.sleepHours = 4
        let phoneShort = ReadinessEngineV2.compute(phone)
        #expect((phoneRested.score ?? 0) > (phoneShort.score ?? 0))
    }

    @Test func lowActivityDoesNotReduceLoadFactor() {
        var inputs = ReadinessV2WeightingTests.watchInputs()
        inputs.acuteLoad = 2_000
        inputs.baselineLoad = 8_000
        let load = ReadinessEngineV2.compute(inputs).factors.first { $0.factorID == .recentLoad }
        #expect(load?.score == 100)
        #expect(load?.direction == .positive)
    }

    @Test func missingDataIsExcludedNotNeutral() {
        let result = ReadinessEngineV2.compute(.empty(now: Date(timeIntervalSince1970: 1_700_000_000)))
        #expect(result.factors.allSatisfy { !$0.availability.isAvailable })
        #expect(result.factors.allSatisfy { $0.effectiveWeight == 0 })
        #expect(result.score == nil)
    }

    @Test func v1HistoryIsNotComparedToV2() {
        let mixed = [
            DailySnapshot(dayKey: "2026-04-01", steps: 1, exerciseMinutes: 1, readiness: 99, algorithmVersion: 1),
            DailySnapshot(dayKey: "2026-04-02", steps: 1, exerciseMinutes: 1, readiness: 10, algorithmVersion: 2),
        ]
        let comparable = ReadinessHistoryPolicy.readinessComparableSnapshots(mixed)
        #expect(comparable.count == 1)
        #expect(comparable.first?.algorithmVersion == 2)
        #expect(comparable.first?.readiness == 10)
    }

    @Test func mockWatchHighPassesThroughEngine() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 5, day: 1, hour: 10))!
        let result = MockReadinessData.result(scenario: .watchHighConfidence, now: now, calendar: calendar)
        #expect(result.score != nil)
        #expect(result.confidence == .high)
        #expect(result.usesWatchHeartMetrics)
        #expect((result.score ?? 0) >= 85)
    }

    @Test func mockIPhonePassesThroughEngine() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 5, day: 1, hour: 10))!
        let result = MockReadinessData.result(scenario: .iPhoneHighConfidence, now: now, calendar: calendar)
        #expect(result.usesIPhoneMode)
        #expect(result.score != nil)
        #expect(result.confidence == .high || result.confidence == .medium)
    }

    @Test func mockMissingHasNoScore() {
        let result = MockReadinessData.result(scenario: .missingData)
        #expect(result.score == nil)
        #expect(result.confidence == .unavailable)
    }
}

struct ReadinessV2PipelineIsolationTests {
    @Test func todaysActivityDoesNotChangeV2Score() async {
        let service = ConfigurableActivityDataService()
        let now = Date()
        service.readinessHistory = MockReadinessData.bundle(scenario: .watchHighConfidence, now: now)
        service.rings = RingProgress(
            move: 1, exercise: 1, stand: 1,
            activeEnergyKcal: 700, activeEnergyGoalKcal: 600,
            exerciseMinutes: 80, exerciseGoalMinutes: 30,
            standHours: 12, standGoalHours: 12
        )
        service.workoutsLast7 = 12
        service.seedTodaySteps(40_000)
        let first = await ActivityRefreshPipeline.refresh(using: service)
        service.seedTodaySteps(100)
        service.workoutsLast7 = 0
        service.rings = nil
        let second = await ActivityRefreshPipeline.refresh(using: service)
        #expect(first?.readiness.score == second?.readiness.score)
        #expect(first?.readiness.calculationIdentity == second?.readiness.calculationIdentity)
        #expect(first?.readiness.algorithmVersion == 2)
        #expect(first?.readiness.score != 72)
    }
}

struct ReadinessHistoryMigrationTests {
    @Test func unversionedJSONDecodesAsV1() throws {
        let json = """
        [{"dayKey":"2026-01-01","steps":8000,"exerciseMinutes":30,"readiness":72}]
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode([DailySnapshot].self, from: json)
        #expect(decoded[0].algorithmVersion == 1)
        #expect(decoded[0].readiness == 72)
        #expect(decoded[0].calculationIdentity == nil)
    }

    @Test func migrationIsIdempotent() {
        UserDefaults.standard.removeObject(forKey: "pulsetrack.history.v2.algorithmTagged")
        LocalHistoryStore.migrateIfNeeded()
        LocalHistoryStore.migrateIfNeeded()
        #expect(UserDefaults.standard.bool(forKey: "pulsetrack.history.v2.algorithmTagged"))
    }
}

struct ReadinessWidgetCompatibilityTests {
    @Test func phase1SnapshotWithoutV2FieldsStillDecodes() throws {
        struct Phase1: Encodable {
            var schemaVersion = 1
            var readiness = 81
            var headline = "Solid training mode"
            var moveProgress = 0.4
            var exerciseProgress = 0.6
            var standProgress = 0.8
            var todaySteps = 7500
            var dailyStepGoal = 10000
            var usesIPhoneMode = true
            var workoutsLast7 = 3
            var exerciseMinutesToday = 22.0
            var updatedAt: TimeInterval = 1_700_000_000
        }
        let data = try JSONEncoder().encode(Phase1())
        let decoded = try JSONDecoder().decode(PersistedWidgetSnapshot.self, from: data)
        #expect(decoded.readiness == 81)
        #expect(decoded.algorithmVersion == nil)
        #expect(decoded.displayedReadinessText == "81")
        #expect(decoded.displayedReadinessScore == 81)
    }

    @Test func v2UnavailableScoreShowsDashes() {
        var snapshot = PersistedWidgetSnapshot.empty
        snapshot.algorithmVersion = 2
        snapshot.hasReadinessScore = false
        snapshot.readinessScoreV2 = nil
        snapshot.readiness = 0
        #expect(snapshot.displayedReadinessText == "--")
        #expect(snapshot.displayedReadinessScore == nil)
    }
}

struct ReadinessLocalizationAndAccessibilityTests {
    @Test func v2KeysExistInEnglishAndArabic() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let en = try String(contentsOf: root.appendingPathComponent("PulseTrack/en.lproj/Localizable.strings"), encoding: .utf8)
        let ar = try String(contentsOf: root.appendingPathComponent("PulseTrack/ar.lproj/Localizable.strings"), encoding: .utf8)
        for key in [
            "readiness.v2.tier.high",
            "readiness.v2.confidence.high",
            "readiness.v2.a11y.score",
            "readiness.v2.why",
            "readiness.v2.watch_not_included",
        ] {
            #expect(en.contains("\"\(key)\""))
            #expect(ar.contains("\"\(key)\""))
        }
        #expect(ar.contains("جاهزية مرتفعة"))
        #expect(ar.contains("ثقة عالية بالبيانات"))
        #expect(ar.contains("نحتاج بيانات أكثر"))
        #expect(en.contains("High readiness"))
        #expect(en.contains("More data needed"))
    }
}
