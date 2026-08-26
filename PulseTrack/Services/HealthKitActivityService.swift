//
//  HealthKitActivityService.swift
//  PulseTrack
//

import Foundation
import HealthKit

final class HealthKitActivityService: ActivityDataServicing {
    private let store = HKHealthStore()

    var isLiveHealthKit: Bool { true }

    var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    func authorizationStatus(for type: HKObjectType) -> HKAuthorizationStatus {
        store.authorizationStatus(for: type)
    }

    func requestAuthorization() async throws {
        guard isHealthDataAvailable else {
            throw ActivityServiceError.healthKitNotAvailable
        }

        let readTypes: Set<HKObjectType> = [
            HKObjectType.activitySummaryType(),
            HKObjectType.workoutType(),
            HKQuantityType.quantityType(forIdentifier: .appleExerciseTime)!,
            HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned)!,
            HKQuantityType.quantityType(forIdentifier: .appleStandTime)!,
            HKQuantityType.quantityType(forIdentifier: .stepCount)!,
            HKQuantityType.quantityType(forIdentifier: .restingHeartRate)!,
            HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!,
            HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!,
            HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning)!,
        ]

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            store.requestAuthorization(toShare: [], read: readTypes) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                if !success {
                    // success == false is a request failure, not proof the user denied
                    // individual read types (Apple does not disclose per-type reads).
                    continuation.resume(throwing: ActivityServiceError.authorizationRequestFailed)
                    return
                }
                continuation.resume()
            }
        }
    }

    func fetchTodayRings() async throws -> RingProgress? {
        let calendar = Calendar.current
        let today = Date()
        var day = calendar.dateComponents([.calendar, .year, .month, .day], from: today)
        day.calendar = calendar
        let predicate = HKQuery.predicateForActivitySummary(with: day)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKActivitySummaryQuery(predicate: predicate) { _, summaries, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let summary = summaries?.first else {
                    continuation.resume(returning: nil)
                    return
                }

                let moveGoal = summary.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie())
                let move = summary.activeEnergyBurned.doubleValue(for: .kilocalorie())
                let exerciseGoal = summary.appleExerciseTimeGoal.doubleValue(for: .minute())
                let exercise = summary.appleExerciseTime.doubleValue(for: .minute())
                let standGoal = summary.appleStandHoursGoal.doubleValue(for: .count())
                let stand = summary.appleStandHours.doubleValue(for: .count())

                let ring = RingProgress(
                    move: moveGoal > 0 ? min(move / moveGoal, 1) : 0,
                    exercise: exerciseGoal > 0 ? min(exercise / exerciseGoal, 1) : 0,
                    stand: standGoal > 0 ? min(stand / standGoal, 1) : 0,
                    activeEnergyKcal: move,
                    activeEnergyGoalKcal: moveGoal,
                    exerciseMinutes: exercise,
                    exerciseGoalMinutes: exerciseGoal,
                    standHours: stand,
                    standGoalHours: standGoal
                )
                continuation.resume(returning: ring)
            }
            self.store.execute(query)
        }
    }

    func fetchExerciseMinutesLast7Days() async throws -> [DailyExerciseMinutes] {
        let exerciseType = HKQuantityType.quantityType(forIdentifier: .appleExerciseTime)!
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: Date())
        guard let start = calendar.date(byAdding: .day, value: -6, to: end) else {
            return []
        }

        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)

        return try await withCheckedThrowingContinuation { continuation in
            var interval = DateComponents()
            interval.day = 1

            let query = HKStatisticsCollectionQuery(
                quantityType: exerciseType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: start,
                intervalComponents: interval
            )

            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let collection else {
                    continuation.resume(returning: [])
                    return
                }

                var days: [DailyExerciseMinutes] = []
                collection.enumerateStatistics(from: start, to: Date()) { stats, _ in
                    let minutes = stats.sumQuantity()?.doubleValue(for: .minute()) ?? 0
                    days.append(DailyExerciseMinutes(dayStart: stats.startDate, minutes: minutes))
                }
                continuation.resume(returning: days.sorted { $0.dayStart < $1.dayStart })
            }
            self.store.execute(query)
        }
    }

    func fetchRecoverySignals() async throws -> RecoverySignals {
        let restingType = HKQuantityType.quantityType(forIdentifier: .restingHeartRate)!
        let hrvType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!

        let bpmUnit = HKUnit.count().unitDivided(by: .minute())
        let msUnit = HKUnit.secondUnit(with: .milli)

        let latestResting = try await latestQuantitySample(type: restingType, unit: bpmUnit)
        let baselineResting = try await medianQuantityLastDays(type: restingType, unit: bpmUnit, days: 14)

        let latestHRV = try await latestQuantitySample(type: hrvType, unit: msUnit)
        let baselineHRV = try await medianQuantityLastDays(type: hrvType, unit: msUnit, days: 14)

        let watchHeartData = try await appleWatchContributedHeartDataLast7Days(
            restingType: restingType,
            hrvType: hrvType
        )

        let availability: HeartRateDataAvailability
        if latestResting == nil && latestHRV == nil {
            availability = .none
        } else if watchHeartData {
            availability = .watchBacked
        } else {
            availability = .unreliable
        }

        return RecoverySignals(
            restingHRBPM: latestResting,
            restingHRBaseline: baselineResting,
            hrvSDNNms: latestHRV,
            hrvBaseline: baselineHRV,
            heartRateAvailability: availability
        )
    }

    func workoutCountLast7Days() async throws -> Int {
        let workoutType = HKObjectType.workoutType()
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -7, to: end) else {
            return 0
        }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: workoutType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: samples?.count ?? 0)
            }
            self.store.execute(query)
        }
    }

    func fetchStepCountsLast7Days() async throws -> [DailyStepCount] {
        let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount)!
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: Date())
        guard let start = calendar.date(byAdding: .day, value: -6, to: end) else {
            return []
        }

        // Include step samples that overlap each day; strictStartDate can drop batches and disagree with Health / chart totals.
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: [])

        return try await withCheckedThrowingContinuation { continuation in
            var interval = DateComponents()
            interval.day = 1

            let query = HKStatisticsCollectionQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: start,
                intervalComponents: interval
            )

            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let collection else {
                    continuation.resume(returning: [])
                    return
                }

                var days: [DailyStepCount] = []
                collection.enumerateStatistics(from: start, to: Date()) { stats, _ in
                    let steps = stats.sumQuantity()?.doubleValue(for: HKUnit.count()) ?? 0
                    days.append(DailyStepCount(dayStart: stats.startDate, steps: steps))
                }
                continuation.resume(returning: days.sorted { $0.dayStart < $1.dayStart })
            }
            self.store.execute(query)
        }
    }

    func fetchRestingHRHistoryLast7Days() async throws -> [DailyRestingHR] {
        let hrType = HKQuantityType.quantityType(forIdentifier: .restingHeartRate)!
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: Date())
        guard let start = calendar.date(byAdding: .day, value: -6, to: end) else {
            return []
        }

        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)

        return try await withCheckedThrowingContinuation { continuation in
            var interval = DateComponents()
            interval.day = 1

            let query = HKStatisticsCollectionQuery(
                quantityType: hrType,
                quantitySamplePredicate: predicate,
                options: .discreteAverage,
                anchorDate: start,
                intervalComponents: interval
            )

            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let collection else {
                    continuation.resume(returning: [])
                    return
                }

                var days: [DailyRestingHR] = []
                collection.enumerateStatistics(from: start, to: Date()) { stats, _ in
                    if let avg = stats.averageQuantity() {
                        let bpm = avg.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
                        days.append(DailyRestingHR(dayStart: stats.startDate, bpm: bpm))
                    }
                }
                continuation.resume(returning: days.sorted { $0.dayStart < $1.dayStart })
            }
            self.store.execute(query)
        }
    }

    func fetchHRVHistoryLast7Days() async throws -> [DailyHRV] {
        let hrvType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!
        let msUnit = HKUnit.secondUnit(with: .milli)
        let days = try await dailyAverageSeries(type: hrvType, unit: msUnit) { DailyHRV(dayStart: $0, ms: $1) }
        return days.sorted { $0.dayStart < $1.dayStart }
    }

    func fetchLastNightSleep() async throws -> SleepSummary? {
        let nights = try await fetchSleepNights(lookbackDays: 16)
        guard let current = SleepIntervalMath.currentNight(in: nights, now: Date()) else {
            return nil
        }
        let hours = current.asleepHours
        let note: String
        switch hours {
        case 7.5...: note = L10n.string("sleep.solid")
        case 6..<7.5: note = L10n.string("sleep.adequate")
        case 5..<6: note = L10n.string("sleep.below_optimal")
        default: note = L10n.string("sleep.very_short")
        }
        return SleepSummary(hours: hours, qualityNote: note, start: current.start, end: current.end)
    }

    func fetchWorkoutBreakdownLast7Days() async throws -> [WorkoutTypeCount] {
        let workoutType = HKObjectType.workoutType()
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -7, to: end) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: workoutType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let workouts = samples as? [HKWorkout], !workouts.isEmpty else {
                    continuation.resume(returning: [])
                    return
                }
                var counts: [String: Int] = [:]
                for w in workouts {
                    let name = Self.workoutName(w.workoutActivityType)
                    counts[name, default: 0] += 1
                }
                let sorted = counts.map { WorkoutTypeCount(name: $0.key, count: $0.value) }
                    .sorted { $0.count > $1.count }
                continuation.resume(returning: sorted)
            }
            self.store.execute(query)
        }
    }

    func fetchTodayWalkingDistanceKm() async throws -> Double? {
        let distType = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning)!
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: distType, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, stats, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let meters = stats?.sumQuantity()?.doubleValue(for: .meter()) ?? 0
                let km = meters / 1000
                continuation.resume(returning: km > 0.05 ? km : nil)
            }
            self.store.execute(query)
        }
    }

    func appleWatchContributedStepsToday() async throws -> Bool {
        let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount)!
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: [])

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: stepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let quantitySamples = samples as? [HKQuantitySample], !quantitySamples.isEmpty else {
                    continuation.resume(returning: false)
                    return
                }
                let watch = quantitySamples.contains { Self.isAppleWatchAttributedStepSample($0) }
                continuation.resume(returning: watch)
            }
            self.store.execute(query)
        }
    }

    func fetchReadinessHistoryInputs() async throws -> ReadinessHistoryBundle {
        async let nights = fetchSleepNights(lookbackDays: 16)
        async let hrv = fetchWatchHRVSamples(days: 29)
        async let dailyHRVTask = fetchWatchDailyHRVMedians(days: 29)
        async let rhr = fetchWatchDailyRHRMedians(days: 29)
        async let steps = fetchDailySteps(days: 29)
        async let exercise = fetchDailyExercise(days: 29)
        let (sleepNights, hrvSamples, dailyHRV, dailyRHR, dailySteps, dailyExercise) = try await (nights, hrv, dailyHRVTask, rhr, steps, exercise)
        return ReadinessHistoryBundle(
            sleepNights: sleepNights,
            hrvSamples: hrvSamples,
            dailyHRV: dailyHRV,
            dailyRHR: dailyRHR,
            dailySteps: dailySteps,
            dailyExercise: dailyExercise,
            containsWatchHeartSamples: !hrvSamples.isEmpty || !dailyRHR.isEmpty
        )
    }

    private func fetchDailySteps(days: Int) async throws -> [DailyStepCount] {
        let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount)!
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: Date())
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: end) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: [])

        return try await withCheckedThrowingContinuation { continuation in
            var interval = DateComponents()
            interval.day = 1
            let query = HKStatisticsCollectionQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: start,
                intervalComponents: interval
            )
            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let collection else {
                    continuation.resume(returning: [])
                    return
                }
                var daysOut: [DailyStepCount] = []
                collection.enumerateStatistics(from: start, to: Date()) { stats, _ in
                    let steps = stats.sumQuantity()?.doubleValue(for: HKUnit.count()) ?? 0
                    daysOut.append(DailyStepCount(dayStart: stats.startDate, steps: steps))
                }
                continuation.resume(returning: daysOut.sorted { $0.dayStart < $1.dayStart })
            }
            self.store.execute(query)
        }
    }

    private func fetchDailyExercise(days: Int) async throws -> [DailyExerciseMinutes] {
        let exerciseType = HKQuantityType.quantityType(forIdentifier: .appleExerciseTime)!
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: Date())
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: end) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)

        return try await withCheckedThrowingContinuation { continuation in
            var interval = DateComponents()
            interval.day = 1
            let query = HKStatisticsCollectionQuery(
                quantityType: exerciseType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: start,
                intervalComponents: interval
            )
            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let collection else {
                    continuation.resume(returning: [])
                    return
                }
                var daysOut: [DailyExerciseMinutes] = []
                collection.enumerateStatistics(from: start, to: Date()) { stats, _ in
                    let minutes = stats.sumQuantity()?.doubleValue(for: .minute()) ?? 0
                    daysOut.append(DailyExerciseMinutes(dayStart: stats.startDate, minutes: minutes))
                }
                continuation.resume(returning: daysOut.sorted { $0.dayStart < $1.dayStart })
            }
            self.store.execute(query)
        }
    }

    private func fetchWatchHRVSamples(days: Int) async throws -> [HRVSample] {
        let type = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!
        let unit = HKUnit.secondUnit(with: .milli)
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: end)) else {
            return []
        }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let quantities = samples as? [HKQuantitySample] else {
                    continuation.resume(returning: [])
                    return
                }
                let values = quantities.compactMap { sample -> HRVSample? in
                    guard Self.isAppleWatchAttributedSample(sample) else { return nil }
                    let ms = sample.quantity.doubleValue(for: unit)
                    guard ms.isFinite, ReadinessV2Thresholds.hrvValidRange.contains(ms) else { return nil }
                    return HRVSample(date: sample.endDate, ms: ms)
                }
                continuation.resume(returning: values)
            }
            self.store.execute(query)
        }
    }

    private func fetchWatchDailyHRVMedians(days: Int) async throws -> [DailyHRV] {
        let type = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!
        let unit = HKUnit.secondUnit(with: .milli)
        let grouped = try await watchDailyMedians(type: type, unit: unit, days: days, validRange: ReadinessV2Thresholds.hrvValidRange)
        return grouped.map { DailyHRV(dayStart: $0.dayStart, ms: $0.value, asOf: $0.asOf) }
    }

    private func fetchWatchDailyRHRMedians(days: Int) async throws -> [DailyRestingHR] {
        let type = HKQuantityType.quantityType(forIdentifier: .restingHeartRate)!
        let unit = HKUnit.count().unitDivided(by: .minute())
        let grouped = try await watchDailyMedians(type: type, unit: unit, days: days, validRange: ReadinessV2Thresholds.rhrValidRange)
        return grouped.map { DailyRestingHR(dayStart: $0.dayStart, bpm: $0.value, asOf: $0.asOf) }
    }

    private func watchDailyMedians(
        type: HKQuantityType,
        unit: HKUnit,
        days: Int,
        validRange: ClosedRange<Double>
    ) async throws -> [(dayStart: Date, value: Double, asOf: Date)] {
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: end)) else {
            return []
        }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let quantities = samples as? [HKQuantitySample] else {
                    continuation.resume(returning: [])
                    return
                }
                var buckets: [Date: [(value: Double, asOf: Date)]] = [:]
                for sample in quantities {
                    guard Self.isAppleWatchAttributedSample(sample) else { continue }
                    let value = sample.quantity.doubleValue(for: unit)
                    guard value.isFinite, validRange.contains(value) else { continue }
                    let day = calendar.startOfDay(for: sample.endDate)
                    buckets[day, default: []].append((value, sample.endDate))
                }
                let daysOut = buckets.keys.sorted().compactMap { day -> (Date, Double, Date)? in
                    guard let entries = buckets[day], let median = StatsMath.median(entries.map(\.value)) else {
                        return nil
                    }
                    let asOf = entries.map(\.asOf).max() ?? day
                    return (day, median, asOf)
                }
                continuation.resume(returning: daysOut)
            }
            self.store.execute(query)
        }
    }

    private func fetchSleepNights(lookbackDays: Int) async throws -> [SleepNight] {
        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -lookbackDays, to: end) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: sleepType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let cats = samples as? [HKCategorySample] else {
                    continuation.resume(returning: [])
                    return
                }
                let asleepIntervals = cats.compactMap { sample -> (start: Date, end: Date)? in
                    guard Self.isAsleep(sample.value) else { return nil }
                    return (sample.startDate, sample.endDate)
                }
                continuation.resume(returning: SleepIntervalMath.nights(from: asleepIntervals, now: end, calendar: calendar))
            }
            self.store.execute(query)
        }
    }

    private func dailyAverageSeries<T>(
        type: HKQuantityType,
        unit: HKUnit,
        map: @escaping (Date, Double) -> T
    ) async throws -> [T] {
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: Date())
        guard let start = calendar.date(byAdding: .day, value: -6, to: end) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)

        return try await withCheckedThrowingContinuation { continuation in
            var interval = DateComponents()
            interval.day = 1
            let query = HKStatisticsCollectionQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .discreteAverage,
                anchorDate: start,
                intervalComponents: interval
            )
            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let collection else {
                    continuation.resume(returning: [])
                    return
                }
                var items: [T] = []
                collection.enumerateStatistics(from: start, to: Date()) { stats, _ in
                    if let avg = stats.averageQuantity() {
                        items.append(map(stats.startDate, avg.doubleValue(for: unit)))
                    }
                }
                continuation.resume(returning: items)
            }
            self.store.execute(query)
        }
    }

    private static func isAsleep(_ value: Int) -> Bool {
        let asleep: Set<Int> = [
            HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
            HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
            HKCategoryValueSleepAnalysis.asleepREM.rawValue,
        ]
        return asleep.contains(value)
    }

    private static func workoutName(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: return L10n.string("workout.run")
        case .walking: return L10n.string("workout.walk")
        case .cycling: return L10n.string("workout.cycle")
        case .swimming: return L10n.string("workout.swim")
        case .yoga: return L10n.string("workout.yoga")
        case .functionalStrengthTraining, .traditionalStrengthTraining: return L10n.string("workout.strength")
        case .highIntensityIntervalTraining: return L10n.string("workout.hiit")
        default: return L10n.string("workout.other")
        }
    }

    /// Best-effort: Watch samples often include “Watch” in source name or device model.
    private static func isAppleWatchAttributedSample(_ sample: HKQuantitySample) -> Bool {
        isAppleWatchAttributedStepSample(sample)
    }

    private func appleWatchContributedHeartDataLast7Days(
        restingType: HKQuantityType,
        hrvType: HKQuantityType
    ) async throws -> Bool {
        let calendar = Calendar.current
        guard let start = calendar.date(byAdding: .day, value: -7, to: Date()) else {
            return false
        }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)

        let restingFromWatch = try await hasWatchSample(type: restingType, predicate: predicate)
        if restingFromWatch { return true }
        return try await hasWatchSample(type: hrvType, predicate: predicate)
    }

    private func hasWatchSample(type: HKQuantityType, predicate: NSPredicate) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let quantities = samples as? [HKQuantitySample] else {
                    continuation.resume(returning: false)
                    return
                }
                let fromWatch = quantities.contains { Self.isAppleWatchAttributedSample($0) }
                continuation.resume(returning: fromWatch)
            }
            self.store.execute(query)
        }
    }

    /// Best-effort: Watch samples often include “Watch” in source name or device model.
    private static func isAppleWatchAttributedStepSample(_ sample: HKQuantitySample) -> Bool {
        let sourceName = sample.sourceRevision.source.name
        if sourceName.localizedCaseInsensitiveContains("watch") {
            return true
        }
        if let model = sample.device?.model, model.localizedCaseInsensitiveContains("watch") {
            return true
        }
        let bundleID = sample.sourceRevision.source.bundleIdentifier
        if bundleID.localizedCaseInsensitiveContains("watch") {
            return true
        }
        return false
    }

    // MARK: - Private

    private func latestQuantitySample(type: HKQuantityType, unit: HKUnit) async throws -> Double? {
        try await withCheckedThrowingContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: [sort]) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let sample = samples?.first as? HKQuantitySample else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: sample.quantity.doubleValue(for: unit))
            }
            self.store.execute(query)
        }
    }

    private func medianQuantityLastDays(type: HKQuantityType, unit: HKUnit, days: Int) async throws -> Double? {
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -days, to: end) else {
            return nil
        }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let quantities = samples as? [HKQuantitySample], !quantities.isEmpty else {
                    continuation.resume(returning: nil)
                    return
                }
                let values = quantities.map { $0.quantity.doubleValue(for: unit) }.sorted()
                let mid = values.count / 2
                let median: Double
                if values.count % 2 == 0 {
                    median = (values[mid - 1] + values[mid]) / 2
                } else {
                    median = values[mid]
                }
                continuation.resume(returning: median)
            }
            self.store.execute(query)
        }
    }
}

enum ActivityServiceError: LocalizedError, Equatable {
    case healthKitNotAvailable
    case authorizationRequestFailed

    var errorDescription: String? {
        switch self {
        case .healthKitNotAvailable:
            return L10n.string("error.health_unavailable")
        case .authorizationRequestFailed:
            return L10n.string("error.authorization_failed")
        }
    }
}
