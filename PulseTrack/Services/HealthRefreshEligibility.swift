//
//  HealthRefreshEligibility.swift
//  PulseTrack
//

import Foundation

/// Whether PulseTrack may run a HealthKit *read* refresh.
///
/// PulseTrack never requests write access (`toShare: []`).
/// `HKAuthorizationStatus.sharingAuthorized` only describes **share/write**
/// permission. For read-only types Apple intentionally does **not** disclose
/// whether the user granted access, so `.sharingAuthorized` is always wrong
/// as a gate for this app and would block background refresh, observers, and
/// scene-active updates after a successful read-only prompt.
enum HealthRefreshEligibility {
    static func canRefresh(
        isHealthDataAvailable: Bool,
        hasCompletedAuthorizationRequest: Bool
    ) -> Bool {
        isHealthDataAvailable && hasCompletedAuthorizationRequest
    }
}

protocol HealthAuthorizationStateStoring: AnyObject {
    var hasCompletedAuthorizationRequest: Bool { get set }
}

/// Persists that the HealthKit authorization sheet has been presented and
/// completed (granted, denied, or mixed). Individual read types are still
/// unknown by design.
final class UserDefaultsHealthAuthorizationStateStore: HealthAuthorizationStateStoring {
    static let shared = UserDefaultsHealthAuthorizationStateStore()
    static let key = "pulsetrack.didCompleteHealthAuthRequest"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var hasCompletedAuthorizationRequest: Bool {
        get { defaults.bool(forKey: Self.key) }
        set { defaults.set(newValue, forKey: Self.key) }
    }
}

/// Completes a `BGAppRefreshTask` exactly once across success, failure, and expiration.
final class BackgroundTaskCompletionGate: @unchecked Sendable {
    private let lock = NSLock()
    private var didComplete = false
    private let onComplete: @Sendable (Bool) -> Void

    var hasCompleted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return didComplete
    }

    init(onComplete: @escaping @Sendable (Bool) -> Void) {
        self.onComplete = onComplete
    }

    func finish(success: Bool) {
        lock.lock()
        let alreadyDone = didComplete
        if !alreadyDone {
            didComplete = true
        }
        lock.unlock()
        guard !alreadyDone else { return }
        onComplete(success)
    }
}
