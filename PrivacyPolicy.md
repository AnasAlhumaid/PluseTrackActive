# Privacy Policy for PulseTrack

**Last Updated:** October 19, 2026

PulseTrack ("we," "our," or "us") respects your privacy. This Privacy Policy explains how the PulseTrack iOS app handles data.

PulseTrack is **offline-first** for Apple Health data, which is processed on your device and is not uploaded by PulseTrack. An optional, experimental Wear OS companion connection uses a PulseTrack-operated service on Google Firebase to transfer watch measurements to your linked iPhone, only after explicit consent. Availability depends on the pilot service being enabled.

## 1. Information We Access

PulseTrack requests **read-only** access to specific health and fitness data through Apple's HealthKit API so it can show a Daily Readiness Score, charts, and widgets on your device. The data we request includes:

*   Active Energy Burned
*   Apple Exercise Time
*   Apple Stand Time
*   Step Count
*   Walking + Running Distance
*   Resting Heart Rate
*   Heart Rate Variability (HRV)
*   Sleep Analysis
*   Workouts
*   Activity summaries

## 2. How We Use Your Information

HealthKit data is processed **on your device** to:

*   Calculate your Daily Readiness Score.
*   Generate 7-day trends, insights, and charts in the app.
*   Show activity progress on the dashboard and Home Screen / Lock Screen widgets.

**PulseTrack does not write data to Apple Health.** Access is read-only.

Apple may separately sync Health data with iCloud or other Apple services according to your Apple ID and Health settings. PulseTrack does not control that Apple behavior.

## 3. Data Storage (Offline-First)

*   **Apple Health stays local:** The Apple Health dashboard does not require a PulseTrack server or account.
*   **Optional companion session:** If you enable the Wear OS pilot, we store a random session identifier, hashed access credentials, the watch model, and the latest heart-rate measurement with its original time on Google Firebase. No name or email is required. These readings are not used for advertising, and the pilot does not change your Readiness score or Apple Health data.
*   **Consent and access:** You approve cloud transfer on iPhone and on the watch before linking with a one-time code. The watch receives upload-only access and the linked iPhone receives read/delete access. Credentials are stored in iOS Keychain and Android Keystore. HTTPS protects data in transit.
*   **Companion retention and deletion:** Only the latest reading is retained in the cloud. Sessions expire after 30 days and expired records are removed by a daily cleanup job. Disconnecting in PulseTrack deletes the session and latest reading immediately and revokes uploads. The watch temporarily queues up to 120 readings for offline transfer, discarding readings more than six days old when preparing uploads. Forgetting the local watch connection removes its queued readings and credentials; use the iPhone disconnect option to delete cloud data.
*   **Service operation:** Firebase processes connection information needed to operate the service. We store hashed, short-lived hourly IP rate-limit identifiers to limit enrollment abuse. We do not log health payloads or access tokens. Google Cloud service logs may contain request metadata under the service's configured retention.
*   **On-device summaries:** PulseTrack saves brief daily summaries (for example total steps, exercise minutes, and readiness) in on-device `UserDefaults` for week-over-week comparisons (up to 28 days).
*   **App Group:** The same summaries needed by widgets are stored in the PulseTrack App Group (`group.AnasAlhumaid.PulseTrack`) on the device so widgets can display the last snapshot.
*   **Deleting the app:** Removing PulseTrack deletes its app-local summaries and App Group snapshot, but does not itself delete an optional cloud session. Disconnect before uninstalling, or the session will expire on its normal schedule. iOS may retain Keychain credentials after uninstalling.

## 4. Third-Party Sharing and Tracking

*   **No data selling:** We do not sell, rent, or trade your personal or health data.
*   **No analytics or ads:** PulseTrack does not include third-party analytics SDKs, advertising frameworks, or tracking software.
*   **Optional cloud processing:** Google Firebase / Google Cloud processes opted-in companion measurements to provide the watch-to-iPhone connection. This does not upload your Apple Health data. See [Firebase privacy information](https://firebase.google.com/support/privacy).

## 5. Apple HealthKit Integration

PulseTrack’s use of HealthKit data follows the App Store Review Guidelines. We do not use or disclose HealthKit data to third parties for advertising, marketing, or data mining.

You can change or revoke PulseTrack’s Health access in the **Settings** app: **Health** → **Data Access & Devices** → **PulseTrack**.

## 6. Children's Privacy

The optional cloud companion pilot is not intended for children under 13. We do not knowingly collect their personal information through this service. Contact us to request removal if a child has enabled it.

## 7. Changes to This Privacy Policy

We may update this policy. The "Last Updated" date will change when we do. Because we do not collect your contact information, we cannot notify you directly; please review this policy periodically.

## 8. Contact Us

Questions about this policy or how PulseTrack handles data:

**anas.h.alhumaid@gmail.com**
