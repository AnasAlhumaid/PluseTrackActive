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
    private let startLock = NSLock()

    private init() {}

    func start(onChange: @escaping () async -> Void) {
        startLock.lock()
        let alreadyStarted = started
        if !alreadyStarted {
            started = true
        }
        startLock.unlock()

        self.onChange = onChange
        guard HKHealthStore.isHealthDataAvailable(), !alreadyStarted else { return }

        let types: [(HKSampleType, HKUpdateFrequency)] = [
            (HKQuantityType.quantityType(forIdentifier: .stepCount)!, .hourly),
            (HKQuantityType.quantityType(forIdentifier: .appleExerciseTime)!, .hourly),
            (HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned)!, .hourly),
            (HKObjectType.workoutType(), .immediate),
        ]

        for (type, frequency) in types {
            store.enableBackgroundDelivery(for: type, frequency: frequency) { _, _ in
                // Background delivery can fail (profile, permission, simulator).
                // Observer queries below still update while the app is running.
            }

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
