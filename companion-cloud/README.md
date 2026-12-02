# PulseTrack Wear OS companion pilot

**Android update (2026-10-29):** the Android-phone pilot now has a separate route
that does not use this backend or require Firebase billing. See
[`wear-companion/README.md`](../wear-companion/README.md). The cloud protocol below
is preserved for the earlier iPhone experiment; it has not been deployed.

This is a **heart-rate transport experiment**, not full Samsung Health integration.
It adds an Arabic/English iPhone setup screen, a standalone Wear OS app, and Firebase
HTTPS endpoints. The watch uploads its own sensor readings over Wi-Fi/LTE. No Android
phone application is required for ongoing cloud uploads. A separate Android pilot
now exists as described above. Samsung can still require
Android for initial watch setup, store access, and watch management.

## Implemented journey

1. On iPhone, open the watch toolbar button or About → Connect another watch.
2. Read the pilot scope, install instructions, and cloud consent. An unconfigured build
   says the pilot is being prepared; no code or fake Play Store link is generated.
3. Consent and generate a ten-character code, valid for ten minutes.
4. Install/open PulseTrack Companion **on a Wear OS watch** and enter that code.
5. Grant foreground heart-rate permission. “Measure now” proves the first reading.
6. Optionally enable background sensor access and automatic passive collection.
   The watch batches uploads using network-constrained WorkManager jobs. Intervals
   are controlled by the OS, not guaranteed real-time. Reboot restores registration.
7. iPhone shows the latest reading and its measurement time. Foreground refresh and
   the existing iOS background-refresh task fetch the latest available snapshot.
8. Disconnect on iPhone deletes the server session/reading and revokes watch uploads.

The iPhone cannot silently install an APK on an unpaired Galaxy Watch. The public
flow needs a published Wear OS Play Store listing: the user installs from the watch,
or chooses the watch through Google Play's web device picker when available. The
private pilot uses ADB. Google documents [web installation to a watch](https://support.google.com/googleplay/answer/7314788).

## What this does not do

- Import Samsung Health's historical sleep, workouts, resting HR, or HRV.
- Treat live heart rate as resting HR or use it to change Readiness, HealthKit or widgets.
- Support Xiaomi/Redmi, Tizen, or other non-Wear-OS watches through this watch APK.
- Automatically pair Galaxy Watch7 to iOS at the operating-system level.
- Guarantee background timing, internet availability, or battery consumption without
  physical Watch7 testing. Background sensor permission may require system settings.

## Configure Firebase (not deployed by creating these files)

Use a **dedicated pilot Firebase project** with Firestore Native mode and billing
enabled for Cloud Functions. The pilot targets `me-central2` (Dammam), matching the
user's selected Firestore location. Both second-generation functions, including the
daily cleanup scheduler, target that region. Confirm the `(default)` Firestore
database has actually been created there before deploying.
Google Cloud applies [Dammam-specific regional access and billing requirements](https://cloud.google.com/docs/dammam-region-access),
including CNTXT purchasing for KSA-based billing accounts. Selecting Dammam in the
database wizard does not by itself confirm permission to deploy Functions or Scheduler.
If access is denied, resolve the account requirements; do not silently move health
processing to another region.
This is a deliberate transfer of opt-in watch health readings to Google Cloud.
Do not enable public Firestore read/write rules.

From `companion-cloud/functions`:

```sh
npm ci --ignore-scripts
npm test
```

Using a locally installed Firebase CLI and an authenticated developer account, deploy
from `companion-cloud` only after reviewing the target and the optional-cloud privacy
policy updates:

```sh
firebase deploy --project YOUR_DEDICATED_PROJECT_ID --only functions:wearable-companion,firestore:rules
```

This deploys `companion` and `purgeExpiredCompanions`. Verify the daily cleanup
scheduler is enabled. Session access expires after 30 days. Cleanup deletes expired
sessions, unredeemed codes, and hashed hourly rate-limit records on its next run.
Immediate disconnect deletes the entire session, including its latest reading.
Configure Firebase budget alerts and operational monitoring before expanding beyond
private testers. This pilot's public enrollment endpoints have a Firestore-backed
30/hour/IP throttle and max-instance limits; public launch should add stronger
enrollment/account protection. Do not log tokens or health payloads.

Set `APIBaseURL` in `PulseTrack/CompanionConfiguration.plist` to the deployed HTTPS
function base URL, for example `https://me-central2-PROJECT.cloudfunctions.net/companion`.
No Firebase admin/service-account key belongs in either client. Leave `WearStoreURL`
empty until a real Wear OS listing exists; when published use its HTTPS Google Play URL.
The setup entry is hidden in unconfigured Release builds and visible in Debug.

Project-specific `.firebaserc` and `GoogleService-Info.plist` files are kept local.
If needed, copy `.firebaserc.example` to `.firebaserc` and replace the placeholder
with your dedicated project's ID. No deployment has been performed.
Adding `GoogleService-Info.plist` alone does not create the Firestore database, enable
billing, or deploy the HTTPS endpoint. This implementation uses authenticated HTTPS
from iOS and does not require embedding Firebase SDKs in the iPhone app.

## Build and install the watch pilot

Open `wear-companion` in Android Studio or use Gradle 8.14.3 with Java 17 and Android
SDK 35. Set the local Android SDK location in an ignored `local.properties` if needed.
The standard Gradle 8.14.3 wrapper is included. Then:

```sh
./gradlew :wear:assembleDebug -PcompanionApiUrl=https://me-central2-PROJECT.cloudfunctions.net/companion
```

Alternatively set `apiBaseUrl` in ignored `wear/companion.properties`. An empty endpoint
builds but cannot pair or upload. Never distribute that build as a working connection.
The development application ID is `com.pulsetrack.companion`; confirm ownership/naming
before reserving a public Play listing.

On Watch7 enable Developer options → ADB debugging → Wireless debugging. Use the
pairing address/code shown **on the watch**, not the OnePlus phone's ADB address:

```sh
adb pair WATCH_IP:PAIRING_PORT
adb connect WATCH_IP:DEBUG_PORT
adb devices -l
adb -s WATCH_IP:DEBUG_PORT install wear/build/outputs/apk/debug/wear-debug.apk
```

Disable wireless debugging after installation/testing. Open the app on the watch and
pair using the code displayed in PulseTrack on iPhone. Grant sensor access on the watch.
No sensor permissions are requested on the OnePlus phone.

## Protocol

| Method/path | Caller | Result |
| --- | --- | --- |
| `POST /sessions` | iPhone, after consent | Read token, session ID, one-time pairing code |
| `POST /pair` | Watch, code + device model | Write-only token; consumes code transactionally |
| `POST /sessions/:id/samples` | Watch bearer token | Validate and accept up to 120 heart-rate samples |
| `GET /sessions/:id` | iPhone bearer token | Paired status + latest reading, never credentials |
| `DELETE /sessions/:id` | iPhone bearer token | Delete reading/session and invalidate watch token |

Tokens are random 256-bit values, hashed on the server, stored in iOS Keychain and
encrypted with Android Keystore on the watch. Code redemption is a Firestore
transaction. Credentials are bound to a session and read/write roles are distinct.
Only the latest sample is retained server-side; delayed/offline batches never replace
a newer reading with an older one. Device model and original measurement time remain
attached. Requests use HTTPS and authenticated endpoints; Firestore is server-only.

Example upload body (synthetic data, not a sensor reading):

```json
{"samples":[{"id":"example-1","metric":"heartRate","value":72,"unit":"bpm","measuredAt":"2026-10-19T12:00:00Z"}]}
```

## Acceptance test on real devices

- Pair once; see the correct Watch7 device name on iPhone.
- Measure a real pulse; see matching value and original time on iPhone.
- Disconnect watch internet, collect readings, reconnect, verify eventual upload.
- Enable background sensor access; close the watch app and verify passive data.
- Disable/disallow background permission; confirm no claim that collection continues.
- Reboot watch and verify monitoring restores only with an existing valid opt-in.
- Revoke on iPhone; confirm watch receives unauthorized and stops sending.
- Verify no live pulse appears as resting HR/HRV or changes the Readiness score.
- Measure battery use and upload latency during a full day before widening the pilot.

## Local end-to-end server test

Use Java 21+ for the installed Firebase CLI / Firestore emulator (the Android build
can use Java 17 or later). This runs only against the explicit demo emulator project:

```sh
firebase emulators:exec --project demo-pulsetrack-companion --only firestore,functions 'node --test functions/test/emulator.test.js'
```

It exercises actual HTTP Functions + Firestore transactions: concurrent single-use
pairing, separate read/write permissions, cross-session isolation, upload validation,
out-of-order delivery, immediate deletion, and rejection of further watch uploads.
The normal `npm test` skips the emulator test when that environment is not active.

Sources: [Wear OS networking](https://developer.android.com/training/wearables/data/network-communication),
[passive monitoring](https://developer.android.com/health-and-fitness/health-services/monitor-background),
[Samsung sensor vs Samsung Health data](https://developer.samsung.com/health/sensor/faq.html),
[Wear OS distribution](https://developer.android.com/training/wearables/packaging).
