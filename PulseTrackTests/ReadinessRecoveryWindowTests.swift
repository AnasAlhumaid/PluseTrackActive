//
//  ReadinessRecoveryWindowTests.swift
//  PulseTrackTests
//
//  Source-window HRV, completed-day RHR, baseline exclusion, and identity.
//

import Foundation
import Testing
@testable import PulseTrack

private func gmtCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    calendar.locale = Locale(identifier: "en_US_POSIX")
    return calendar
}

private func calendar(timeZone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: timeZone)!
    calendar.locale = Locale(identifier: "en_US_POSIX")
    return calendar
}

private struct RecoveryHistoryBuilder {
    var calendar: Calendar
    var now: Date
    var nights: [SleepNight] = []
    var samples: [HRVSample] = []
    var rhr: [DailyRestingHR] = []
    var steps: [DailyStepCount] = []
    var exercise: [DailyExerciseMinutes] = []

    func date(_ year: Int, _ month: Int, _ day: Int, hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    mutating func addMainSleep(wake: Date, hours: Double = 8, endHour: Int = 7) {
        let day = calendar.startOfDay(for: wake)
        let end = calendar.date(byAdding: .hour, value: endHour, to: day)!
        nights.append(SleepNight(start: end.addingTimeInterval(-hours * 3600), end: end, asleepHours: hours))
    }

    mutating func addMorningHRV(on wake: Date, ms: Double, hour: Int = 6, minute: Int = 30) {
        let day = calendar.startOfDay(for: wake)
        samples.append(HRVSample(date: calendar.date(byAdding: .minute, value: hour * 60 + minute, to: day)!, ms: ms))
    }

    mutating func addRHR(on day: Date, bpm: Double, hour: Int = 7) {
        let start = calendar.startOfDay(for: day)
        rhr.append(
            DailyRestingHR(
                dayStart: start,
                bpm: bpm,
                asOf: calendar.date(byAdding: .hour, value: hour, to: start)!
            )
        )
    }

    func inputs() -> ReadinessV2Inputs {
        ReadinessInputBuilder.make(now: now, calendar: calendar, bundle: bundle)
    }

    func result() -> ReadinessV2Result {
        ReadinessEngineV2.compute(inputs())
    }

    var bundle: ReadinessHistoryBundle {
        ReadinessHistoryBundle(
            sleepNights: nights,
            hrvSamples: samples,
            dailyHRV: [],
            dailyRHR: rhr,
            dailySteps: steps,
            dailyExercise: exercise,
            containsWatchHeartSamples: true
        )
    }
}

struct ReadinessRecoveryWindowSelectionTests {
    @Test func overnightHRVIsIncludedInSleepAssociatedWindow() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 10))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        builder.addMainSleep(wake: now)
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 3, minute: 15), ms: 42))
        let window = ReadinessRecoveryWindow.current(sleep: builder.nights[0], now: now, calendar: calendar)!
        #expect(window.usesSleep)
        #expect(window.contains(builder.date(2026, 4, 10, hour: 3, minute: 15)))
        #expect(builder.inputs().hrvCurrentMs == 42)
    }

    @Test func hrvShortlyAfterWakingIsIncludedWhenInsideGrace() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 10))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        builder.addMainSleep(wake: now)
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 8, minute: 45), ms: 61))
        #expect(builder.inputs().hrvCurrentMs == 61)
    }

    @Test func afternoonAndEveningHRVAreExcludedFromMorningReadiness() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 21))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        builder.addMainSleep(wake: now)
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 3, minute: 0), ms: 40))
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 8, minute: 0), ms: 60))
        let withoutLate = builder.inputs()
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 15, minute: 0), ms: 220))
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 20, minute: 0), ms: 250))
        let withLate = builder.inputs()
        #expect(withoutLate.hrvCurrentMs == 50)
        #expect(withLate.hrvCurrentMs == 50)
        #expect(withLate.hrvCurrentMs != 220)
    }

    @Test func missingSampleInWindowMarksHRVUnavailable() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 16))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        builder.addMainSleep(wake: now)
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 15, minute: 0), ms: 180))
        let inputs = builder.inputs()
        #expect(inputs.hrvCurrentMs == nil)
        let hrv = ReadinessEngineV2.compute(inputs).factors.first { $0.factorID == .hrv }
        #expect(hrv?.availability == .missing)
    }

    @Test func fallbackMorningWindowStopsAtLocalNoonWhenSleepIsMissing() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 18))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 8, minute: 0), ms: 47))
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 13, minute: 0), ms: 190))
        let window = ReadinessRecoveryWindow.current(sleep: nil, now: now, calendar: calendar)!
        #expect(!window.usesSleep)
        #expect(window.end == builder.date(2026, 4, 10, hour: 12))
        #expect(builder.inputs().hrvCurrentMs == 47)
    }
}

struct ReadinessHRVSourceDayExclusionTests {
    @Test func currentHRVFromTodayExcludesTodayFromBaseline() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 10))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        for offset in 0..<10 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addMainSleep(wake: day)
            builder.addMorningHRV(on: day, ms: offset == 0 ? 80 : 40)
        }
        let inputs = builder.inputs()
        #expect(calendar.isDate(inputs.hrvSourceDay ?? .distantPast, inSameDayAs: now))
        #expect(inputs.hrvCurrentMs == 80)
        #expect(inputs.hrvBaselineMs == 40)
        #expect(inputs.hrvBaselineDayCount == 9)
    }

    @Test func currentHRVFromYesterdayExcludesYesterdayEvenIfItWouldOtherwiseBeInBaseline() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 16))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        for offset in 1..<10 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addMainSleep(wake: day)
            builder.addMorningHRV(on: day, ms: offset == 1 ? 80 : 40)
        }
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 15, minute: 0), ms: 240))
        let inputs = builder.inputs()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        #expect(calendar.isDate(inputs.hrvSourceDay ?? .distantPast, inSameDayAs: yesterday))
        #expect(inputs.hrvCurrentMs == 80)
        #expect(inputs.hrvBaselineMs == 40)
        #expect(inputs.hrvBaselineDayCount == 8)
        #expect(!calendar.isDate(inputs.hrvSourceDay ?? .distantPast, inSameDayAs: now))
    }

    @Test func exactlySevenValidBaselineDaysAfterExclusionKeepsHRVAvailable() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 10))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        for offset in 0...7 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addMainSleep(wake: day)
            builder.addMorningHRV(on: day, ms: offset == 0 ? 55 : 50)
        }
        let inputs = builder.inputs()
        #expect(inputs.hrvBaselineDayCount == 7)
        let hrv = ReadinessEngineV2.compute(inputs).factors.first { $0.factorID == .hrv }
        #expect(hrv?.availability == .available)
    }

    @Test func onlySixValidBaselineDaysAfterExclusionMarksHRVUnavailable() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 10))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        for offset in 0...6 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addMainSleep(wake: day)
            builder.addMorningHRV(on: day, ms: offset == 0 ? 55 : 50)
        }
        let inputs = builder.inputs()
        #expect(inputs.hrvBaselineDayCount == 6)
        let hrv = ReadinessEngineV2.compute(inputs).factors.first { $0.factorID == .hrv }
        #expect(hrv?.availability == .insufficientBaseline)
        #expect(hrv?.score == nil)
    }
}

struct ReadinessRHRSourceDayExclusionTests {
    @Test func latestCompletedDayIsCurrentAndTodayIsIgnored() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 16))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        for offset in 0..<10 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addRHR(on: day, bpm: offset == 0 ? 90 : offset == 1 ? 55 : 60)
        }
        let inputs = builder.inputs()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        #expect(inputs.rhrCurrentBpm == 55)
        #expect(calendar.isDate(inputs.rhrSourceDay ?? .distantPast, inSameDayAs: yesterday))
        #expect(inputs.rhrBaselineBpm == 60)
        #expect(inputs.rhrBaselineDayCount == 8)
        #expect(now.timeIntervalSince(inputs.rhrCurrentAsOf ?? .distantPast) < ReadinessV2Thresholds.rhrFreshness)
    }

    @Test func yesterdaySourceDayWouldOtherwiseBeIncludedInBaseline() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        for offset in 1...8 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addRHR(on: day, bpm: offset == 1 ? 72 : 60)
        }
        let inputs = builder.inputs()
        #expect(inputs.rhrCurrentBpm == 72)
        #expect(inputs.rhrBaselineBpm == 60)
        #expect(inputs.rhrBaselineDayCount == 7)
        let rhr = ReadinessEngineV2.compute(inputs).factors.first { $0.factorID == .restingHR }
        #expect(rhr?.availability == .available)
    }

    @Test func exactlySevenRHRBaselineDaysRemainAvailable() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        for offset in 1...8 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addRHR(on: day, bpm: 58)
        }
        let inputs = builder.inputs()
        #expect(inputs.rhrBaselineDayCount == 7)
        #expect(ReadinessEngineV2.compute(inputs).factors.first { $0.factorID == .restingHR }?.availability == .available)
    }

    @Test func sixRHRBaselineDaysAfterExclusionAreInsufficient() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 9))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        for offset in 1...7 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addRHR(on: day, bpm: 58)
        }
        let inputs = builder.inputs()
        #expect(inputs.rhrBaselineDayCount == 6)
        let rhr = ReadinessEngineV2.compute(inputs).factors.first { $0.factorID == .restingHR }
        #expect(rhr?.availability == .insufficientBaseline)
    }
}

struct ReadinessLateSyncAndIdentityTests {
    @Test func lateSyncedOvernightSampleMayUpdateCalculation() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 10))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        builder.addMainSleep(wake: now)
        for offset in 1...8 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addMainSleep(wake: day)
            builder.addMorningHRV(on: day, ms: 50)
        }
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 8, minute: 0), ms: 60))
        let first = builder.result()
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 3, minute: 10), ms: 20))
        let second = builder.result()
        #expect(first.factors.first { $0.factorID == .hrv }?.currentValue == 60)
        #expect(second.factors.first { $0.factorID == .hrv }?.currentValue == 40)
        #expect(first.calculationIdentity != second.calculationIdentity)
        #expect(first.score != second.score)
    }

    @Test func afternoonSampleDoesNotChangeScoreOrIdentity() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 16))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        builder.addMainSleep(wake: now)
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 6, minute: 30), ms: 55))
        for offset in 1...8 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now))!
            builder.addMainSleep(wake: day)
            builder.addMorningHRV(on: day, ms: 50)
        }
        let first = builder.result()
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 15, minute: 30), ms: 240))
        let second = builder.result()
        #expect(first.calculationIdentity == second.calculationIdentity)
        #expect(first.score == second.score)
        #expect(first.factors.first { $0.factorID == .hrv }?.currentValue == 55)
    }

    @Test func identityIgnoresTodayActivityAndRefreshTimeAlone() {
        let calendar = gmtCalendar()
        let morning = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 10))!
        let afternoon = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 16))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: morning)
        builder.addMainSleep(wake: morning)
        builder.addMorningHRV(on: morning, ms: 55)
        for offset in 1...8 {
            let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: morning))!
            builder.addMainSleep(wake: day)
            builder.addMorningHRV(on: day, ms: 50)
            builder.addRHR(on: day, bpm: 58)
            builder.steps.append(DailyStepCount(dayStart: day, steps: 8_000))
            builder.exercise.append(DailyExerciseMinutes(dayStart: day, minutes: 30))
        }
        let first = builder.result()
        builder.now = afternoon
        builder.steps.append(DailyStepCount(dayStart: calendar.startOfDay(for: afternoon), steps: 40_000))
        builder.exercise.append(DailyExerciseMinutes(dayStart: calendar.startOfDay(for: afternoon), minutes: 180))
        let second = ReadinessEngineV2.compute(builder.inputs())
        #expect(first.calculationIdentity == second.calculationIdentity)
        #expect(first.score == second.score)

        var changedSleep = builder.inputs()
        changedSleep.sleepStart = changedSleep.sleepStart?.addingTimeInterval(-1800)
        #expect(ReadinessEngineV2.calculationIdentity(inputs: changedSleep, evaluationDate: changedSleep.evaluationDate) != first.calculationIdentity)
    }

    @Test func identicalSelectedInputsProduceTheSameIdentity() {
        let inputs = ReadinessV2WeightingTests.watchInputs()
        let a = ReadinessEngineV2.compute(inputs)
        let b = ReadinessEngineV2.compute(inputs)
        #expect(a.calculationIdentity == b.calculationIdentity)
        #expect(a.score == b.score)
    }
}

struct ReadinessUnusualSleepAndDSTTests {
    @Test func splitSleepUsesLongestMainNightAndFailsClosedOnTheShorterBout() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 12))!
        let early = (builderDate: calendar.date(from: DateComponents(year: 2026, month: 4, day: 9, hour: 21))!,
                     end: calendar.date(from: DateComponents(year: 2026, month: 4, day: 9, hour: 22, minute: 30))!)
        let mainStart = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 2))!
        let mainEnd = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 7))!
        let nights = SleepIntervalMath.nights(
            from: [(early.builderDate, early.end), (mainStart, mainEnd)],
            now: now,
            calendar: calendar
        )
        #expect(nights.count == 2)
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now, nights: nights)
        builder.samples.append(HRVSample(date: calendar.date(from: DateComponents(year: 2026, month: 4, day: 9, hour: 21, minute: 30))!, ms: 200))
        builder.samples.append(HRVSample(date: calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 4))!, ms: 48))
        let inputs = builder.inputs()
        #expect(inputs.sleepHours == 5)
        #expect(inputs.hrvCurrentMs == 48)
    }

    @Test func unusualLongSleepFallsBackToNoonWindow() {
        let calendar = gmtCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 16))!
        let start = calendar.date(from: DateComponents(year: 2026, month: 4, day: 9, hour: 17))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 7))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        builder.nights.append(SleepNight(start: start, end: end, asleepHours: 14))
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 8, minute: 0), ms: 44))
        builder.samples.append(HRVSample(date: builder.date(2026, 4, 10, hour: 15, minute: 0), ms: 210))
        let window = ReadinessRecoveryWindow.current(sleep: builder.nights[0], now: now, calendar: calendar)!
        #expect(!window.usesSleep)
        #expect(window.end == builder.date(2026, 4, 10, hour: 12))
        #expect(builder.inputs().hrvCurrentMs == 44)
    }

    @Test func dstSpringForwardLocalNoonIsHour12NotPlusTwelveHours() {
        let calendar = calendar(timeZone: "America/Los_Angeles")
        let day = calendar.date(from: DateComponents(year: 2026, month: 3, day: 8))!
        let noon = ReadinessRecoveryWindow.localNoon(on: day, calendar: calendar)!
        let plusTwelve = calendar.date(byAdding: .hour, value: 12, to: calendar.startOfDay(for: day))!
        #expect(calendar.component(.hour, from: noon) == 12)
        #expect(plusTwelve != noon)
        #expect(calendar.component(.hour, from: plusTwelve) == 13)
    }

    @Test func dstSleepWindowMembershipIsDeterministic() {
        let calendar = calendar(timeZone: "America/Los_Angeles")
        let now = calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 16))!
        var builder = RecoveryHistoryBuilder(calendar: calendar, now: now)
        builder.addMainSleep(wake: now)
        builder.samples.append(HRVSample(date: calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 3, minute: 30))!, ms: 41))
        builder.samples.append(HRVSample(date: calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 13, minute: 0))!, ms: 190))
        let window = ReadinessRecoveryWindow.current(sleep: builder.nights[0], now: now, calendar: calendar)!
        #expect(window.contains(builder.samples[0].date))
        #expect(!window.contains(builder.samples[1].date))
        #expect(builder.inputs().hrvCurrentMs == 41)
        #expect(calendar.isDate(builder.inputs().hrvSourceDay ?? .distantPast, inSameDayAs: now))
    }

    @Test func timezoneBoundaryChangesSourceDayDeterministically() {
        let utc = gmtCalendar()
        let nyc = calendar(timeZone: "America/New_York")
        let sleepEndUTC = utc.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 2))!
        let start = sleepEndUTC.addingTimeInterval(-8 * 3600)
        let sleep = SleepNight(start: start, end: sleepEndUTC, asleepHours: 8)
        let nowUTC = utc.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: 12))!
        let utcWindow = ReadinessRecoveryWindow.current(sleep: sleep, now: nowUTC, calendar: utc)!
        let nycWindow = ReadinessRecoveryWindow.current(sleep: sleep, now: nowUTC, calendar: nyc)!
        #expect(utc.isDate(utcWindow.sourceDay, inSameDayAs: utc.date(from: DateComponents(year: 2026, month: 4, day: 10))!))
        #expect(nyc.isDate(nycWindow.sourceDay, inSameDayAs: nyc.date(from: DateComponents(year: 2026, month: 4, day: 9))!))
        #expect(utcWindow.sourceDay != nycWindow.sourceDay)
    }
}
