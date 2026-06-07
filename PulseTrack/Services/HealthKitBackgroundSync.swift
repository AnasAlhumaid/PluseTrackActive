//
//  HealthKitBackgroundSync.swift
//  PulseTrack
//

import Foundation
import HealthKit

/// Wakes the app when HealthKit activity data changes so the widget can stay current.
final class HealthKitBackgroundSync {
    static let shared = HealthKitBackgroundSync()

    private let store = HKHealthStore()
    private var observerQueries: [HKObserverQuery] = []
    private var onChange: (() async -> Void)?
    private var started = false

    private init() {}

    func start(onChange: @escaping () async -> Void) {
        guard HKHealthStore.isHealthDataAvailable(), !started else { return }
        started = true
        self.onChange = onChange

        let types: [(HKSampleType, HKUpdateFrequency)] = [
            (HKQuantityType.quantityType(forIdentifier: .stepCount)!, .hourly),
            (HKQuantityType.quantityType(forIdentifier: .appleExerciseTime)!, .hourly),
            (HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned)!, .hourly),
            (HKObjectType.workoutType(), .immediate),
        ]

        for (type, frequency) in types {
            store.enableBackgroundDelivery(for: type, frequency: frequency) { _, _ in }

            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completionHandler, _ in
                guard let self else {
                    completionHandler()
                    return
                }
                Task {
                    await self.onChange?()
                    completionHandler()
                }
            }
            observerQueries.append(query)
            store.execute(query)
        }
    }
}
