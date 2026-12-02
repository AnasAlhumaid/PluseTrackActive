# PulseTrack Android / Wear OS private pilot

This project now has **two independently installable apps**: `:phone` for Android
phones and `:wear` for Wear OS watches. It is a data-transport pilot, **not** a full
port of the iOS application or a complete Samsung Health replacement. No real-device
compatibility, overnight reliability, or battery claims have been validated yet.

## Three brands, explicit connection routes

| Brand / model family | Implemented route | Current scope and dependencies |
| --- | --- | --- |
| Samsung Watch7 and compatible Wear OS Galaxy Watches | Our watch app → Wear OS Data Layer → our Android app | Latest heart rate and optional daily step total, with original measurement times; separate metric permissions and activation. Manufacturer pairing app is still required. No Samsung Health history is read through this route. |
| Xiaomi **Wear OS models**, e.g. Watch 2 | Same Data Layer route | Same heart-rate/daily-steps pilot, subject to runtime Health Services capabilities; **not tested on Xiaomi hardware**. |
| Samsung / Xiaomi non-Wear-OS models / Amazfit | Selected vendor app → Health Connect → our Android app | Conditional read-only import: today's steps, latest heart rate, latest sleep-session window and latest exercise-session window within seven days, only when the vendor exports those records and the user grants access. |

The last route is **not a direct watch connection** and cannot fix upstream sync
delays. Mi Fitness/Zepp/Samsung Health must keep syncing the watch and sharing with
Health Connect. Models, regions and app versions differ. An empty result is shown as
unavailable, not as zero or a successful direct connection. No custom Zepp OS or
HyperOS watch application, vendor partnership, private API or reverse-engineered
Bluetooth protocol is included.

One explicit source is active at a time. The Health Connect import filters on the
selected app's exact data origin (`com.sec.android.app.shealth`,
`com.xiaomi.wearable`, or `com.huami.watch.hmwatchmanager`), not all records on the
phone. Other package variants need to be verified before adding them. Sources are
not mixed and daily totals are not added across watches. Missing records remain
missing. We do not calculate Readiness or relabel live pulse as resting heart rate.
Sleep and exercise durations are session windows, not time asleep/active exercise.

## Build

Requirements: Java 17+, Android SDK platforms 35 and 36, Gradle wrapper included.
Use Android Studio or set `sdk.dir` in ignored `local.properties`.

```sh
./gradlew :phone:assembleDebug :wear:assembleDebug
./gradlew :phone:testDebugUnitTest :phone:lintDebug :wear:lintDebug
```

Outputs:

- `phone/build/outputs/apk/debug/phone-debug.apk`
- `wear/build/outputs/apk/debug/wear-debug.apk`

The phone and watch **must have the same application ID and signing key** for Data
Layer. Both currently use the development ID `com.pulsetrack.companion` and the same
machine's default debug key. Do not independently rebuild them on machines with
different debug keys. Verify the ID and production signing ownership before Play
publication. The phone app does not declare the watch hardware feature. The APKs
are separate; installing the phone APK does not silently install the watch APK.
The debug phone APK now embeds the matching watch APK and offers an explicit
wireless-debugging installer, described below. Release builds do not include it.
No Firebase endpoint/property is needed for the Android route.

The existing optional **iPhone cloud pilot** is preserved separately. Its endpoint
remains unconfigured unless deliberately supplied; see `../companion-cloud/README.md`.
The watch UI offers Android consent even in builds without any cloud endpoint.
Android mode and cloud mode are mutually exclusive. No cloud deployment is performed
by building or running the Android pilot.

## First real-device acceptance: Watch7 + OnePlus 11

1. Keep Watch7 paired to OnePlus using Galaxy Wearable and its watch manager.
2. Install the debug phone APK on OnePlus. Its **Install PulseTrack on watch · test**
   button can install the bundled watch APK after the separate developer-access
   consent and pairing steps below. Alternatively use computer ADB. ADB discovery
   alone is not proof the watch is paired for health-data synchronization.
3. On the watch, open PulseTrack and approve **Share with Android**.
4. On the phone, select Samsung, read/check consent, find the paired watch, and
   choose it. The screen initially says it is waiting — no confirmed connection is
   shown until a matching watch snapshot is received.
5. On the watch, check the Android link. Grant foreground sensor access and use
   **Measure heart rate now**. Compare the exact measurement time and value on the
   phone. This verifies real transport, not a synthetic preview.
6. Enable automatic readings on the watch and grant background sensor access
   separately when requested. Choose **Allow all the time** under app sensor
   permissions; while-in-use permission only supports the manual measurement.
   No foreground workout is started just to keep the app alive. Health Services
   batches readings. Each batch containing a new accepted reading now queues one
   immediate local transfer with urgent Data Layer delivery, instead of waiting
   for periodic sync. WorkManager's 15-minute-or-later task remains a retry/fallback.
   Neither sampling nor delivery timing is fixed, including a three-minute window.
7. Close both UIs; check later that a new **measurement timestamp**, not merely a
   new connection/check timestamp, appears. Repeat after watch reboot.
8. Disconnect/reconnect the phone link and verify latest readings eventually arrive
   without creating duplicates. Transfers do not require a PulseTrack server;
   Google Play services may use its platform relay if the direct link is unavailable.
9. Disconnect in PulseTrack; verify cache deletion and rejected late packets. When
   watch is offline, also stop Android sharing on the watch. Confirm background
   collection stops and permission revocation is respected.
10. Measure overnight/24-hour battery cost and timing before broader tests.

### Daily steps in version 0.4

Update both phone and watch apps. Existing heart-rate activation is preserved.
On the linked watch, read the daily-step notice, tap **Enable daily steps**, and
grant **Physical activity** (`ACTIVITY_RECOGNITION`). This separately opts into
sharing steps and does not require granting heart-rate access. Denying it leaves
heart-rate activation intact. **Stop automatic collection** stops both metrics;
disconnect stops sharing and clears the selected source's cached readings.

The shared Health Services registration requests `STEPS_DAILY`, never step deltas.
Enabling one metric retains the other enabled/permitted metric. One transfer is
queued per accepted passive batch, including a batch containing only steps.
Registrations are restored after reboot and app update, subject to permissions.
Losing one permission retains/re-registers the other permitted metric.

Daily totals are replaced, never summed, including repeated/retried packets.
Each reading carries its original interval start/end and watch time-zone ID.
The phone shows the total only when it belongs to the current watch day, with
its measurement time and zone. At midnight an old total becomes unavailable
until a current-day reading arrives; no zero is invented. A genuine zero/reset
or a newer correction may replace a higher previous count. Delayed/older totals
cannot overwrite a newer observation. If the watch's time zone changes, the old
zone's cached total is hidden until an applicable new reading arrives. Daylight
saving changes do not assume a fixed 24-hour interval.

The displayed total is WHS's total from the watch, not a merged phone/vendor count.
Its interval can include activity before activation, but the watch only accepts
an observation made after the current sharing session started. A new session
clears the old cached totals. This still does not import historical step records,
sleep, workouts or HRV through the direct-watch route.

Acceptance on Watch7: enable steps once, walk, leave both apps, then verify a new
step total and its **measurement time** on the phone after a system batch arrives.
Also verify permission denial/revocation, watch reboot, app update and midnight.
Sampling/delivery intervals are not fixed; physical step collection remains a
device acceptance test, even when serialization/UI/unit tests pass.

Version 0.4 validation: both debug APKs, the phone release build, and both debug
lint checks passed. All 33 JVM tests passed, including day rollover, delayed
batches, time-zone changes and daylight saving. The Android 16 emulator suite
reported `OK (24 tests)` (23 executed; one opt-in ADB integration test skipped).
It covers independent heart/step timestamps, retries, corrections, new-day zero,
session replacement, invalid totals, Arabic/English yesterday-total hiding and
scroll retention during combined heart/step updates. The embedded watch APK is
byte-identical to the watch build and declares Physical activity permission;
the existing signing-identity check passed. Actual step-sensor delivery and
overnight battery behavior have not yet been tested on the physical watch.

If installing via ADB, use the explicit device serial so the watch and phone APKs
cannot be accidentally swapped:

```sh
adb devices -l
adb -s PHONE_SERIAL install -r phone/build/outputs/apk/debug/phone-debug.apk
adb -s WATCH_SERIAL install -r wear/build/outputs/apk/debug/wear-debug.apk
```

Wireless pairing/debugging uses the address/code shown on Watch7, not the phone.
Disable wireless debugging after testing. No physical watch was connected during
development; installation and sensor validation remain a user/device step.

## Debug-only install directly from the Android phone

The phone APK (version `0.4-daily-steps`, code 6) embeds the matching
watch debug APK (version `0.4-daily-steps`, code 4) as `assets/pulsetrack-watch.apk`. Gradle builds `:wear`
before packaging `:phone`; no copied/downloaded/user-selected APK is accepted.
No Firebase or published Play listing is needed for this private test flow.

Version 0.3.2 keeps the dashboard's ScrollView and reading views in place during
automatic and manual refresh. Unchanged snapshots do not redraw the dashboard;
new readings update the existing labels. Instrumented regression tests cover
scroll retention with unchanged data, new readings and manual refresh in both
English and Arabic.

Version 0.3.3 requires updating both apps. The watch sends automatic-enabled,
disabled and permission-lost status without waiting for the periodic task. It
also displays monitoring state persistently, explains the separate background
permission, and can finish the requested activation after returning from the
permission settings. New accepted passive batches queue one local transfer each;
invalid, duplicate, out-of-order or pre-session readings do not trigger a transfer.
The cloud route keeps its existing periodic upload behavior. This does not start
continuous sensing or force Health Services to produce a measurement every few
minutes. Background delivery still needs validation on the physical Watch7.

1. On the phone select Samsung or a Xiaomi Wear OS model and tap **Install
   PulseTrack on watch · test**. Amazfit/HyperOS are not Wear OS install targets.
2. Read the separate developer-access warning. Only proceed for your own watch on
   trusted Wi-Fi. Both devices must be on the same network, with the watch awake.
3. On Watch7 enable Developer options via About watch → Software information →
   repeatedly tap Software version. Open Developer options → Wireless debugging →
   Pair new device. Enter its private IPv4 address, **pairing port** and six-digit
   code on the phone, consent, then pair. Keep the code popup open until success.
4. Close that popup on the watch. From the main Wireless debugging screen enter
   its **connection port** — not the port beside the pairing code. The app keeps
   the address fixed to the paired host and checks the device reports the watch
   hardware feature. It refuses to install on a phone.
5. Confirm the displayed watch model/address, then install. Transfer percentage is
   not declared installation success. Success requires the package manager's
   success response and a read-back of the exact installed package/version.
6. Afterward turn off Wireless debugging **on the watch**, and forget
   `PulseTrack pilot installer` in the watch's paired-debugging-device list.
7. Open the installed watch app, separately approve Android health sharing and
   sensor permissions, then use the normal phone data-link flow. Developer pairing
   is not health-data consent or a confirmed Data Layer link.

The broad developer privilege is real: the restricted app UI does not reduce the
underlying ADB authorization granted by the watch. This is strictly a **private
debug tool**, not a consumer distribution or production security design. Use Play
distribution for public release. Do not leave wireless debugging enabled.

Implementation restrictions:

- Only literal RFC1918 IPv4 addresses and numeric ports/code are accepted; no DNS,
  URLs, public or loopback targets. No command contains user-entered text.
- TLS-only ADB is required, with library-provided SPAKE2 code pairing. A bounded
  byte relay imposes connect/read/lifetime and transfer-size limits on upstream
  sockets without altering the TLS protocol. No legacy plain ADB fallback.
- Before transfer the bundled archive must match the phone app's package and
  signing certificate and declare the watch hardware feature. Only fixed watch
  feature/model checks, a fixed-size streaming `install -r`, and package/version
  verification are exposed. No arbitrary shell, APK browser, uninstall, downgrade,
  permission grants, factory reset or root commands are implemented.
- The PIN and developer private key are not stored on disk. The cryptographic
  identity lives only for the app process; restarting the process requires pairing
  again. The watch may retain its authorization until the user forgets it there.
- Pairing is bounded to 35 seconds; a checked connection has a 180-second maximum
  lifetime and 60-second network idle timeout. Leaving the screen or cancelling
  closes sockets. An interrupted package-manager commit might still finish: check
  the watch before retrying; no false success or automatic uninstall is reported.
- The screen is non-exported and screenshot-protected. The installer activity,
  network permission, bundled APK, ADB/TLS dependencies and notices use `src/debug`
  / `debugImplementation`; they are excluded from release builds. The normal
  Android data route does not acquire developer privilege.
- The ADB dependency is pinned to `libadb-android-bc:3.2.0`, upstream tag commit
  `05edcc2858f540309b8fc065006aa531850daaf3`, plus Bouncy Castle 1.84. The Java-only
  TLS/SPAKE2 route does not add native 16-KB-page-size libraries or hidden API bypass.
  Gradle verification metadata records dependency hashes. Open-source notices and
  license texts are bundled and accessible on the installer screen.
- **Upstream is not security-audited** and uses development-purpose TLS certificate
  trust, not public-Web PKI. Use only trusted Wi-Fi and the fresh code from your
  own watch. Lint reports upstream certificate-trust warnings; no global TLS
  provider or other app connection trust policy is changed. A production security
  review is required before any broader use.

This does not install the watch APK automatically on phone-app installation and
does not confirm a successful Watch7 install until tested on the real watch.

## Health Connect setup and automatic import

Select a brand, explicitly consent, then choose Health Connect. Grant any of the four
read permissions needed. Export compatible types to Health Connect **in the vendor
app**; PulseTrack does not grant or modify those app permissions. If no permitted
records exist for the selected origin, the dashboard explains this instead of claiming
the watch is connected. The phone does not request health write permissions.

Foreground open/refresh reads a small summary. Optional background reads require
`FEATURE_READ_HEALTH_DATA_IN_BACKGROUND` and the separate user grant. Only then is
a 15-minute WorkManager job registered. Unsupported/denied background access is
shown explicitly, not described as automatic. The OS can delay work and the vendor
can delay writing data. Xiaomi non-Wear-OS and Amazfit hardware have not been tested.

## Privacy / local transport

- No Firebase SDK, PulseTrack backend, analytics, ads or health-payload logging is
  added to the phone app. This pilot does not require upgrading Firebase billing.
- Health summaries and current pairing state use app-private storage with cloud
  backup and device transfer excluded. Watch mode retains only its latest reading.
- Wear OS Data Layer is Google Play services infrastructure, not a guarantee that
  all traffic remains exclusively on local Bluetooth. Its platform policies apply.
- Consent is required on both phone and watch for direct readings. Data Layer also
  enforces the matching package/signing identity. A random per-link session and the
  selected watch node are checked when receiving data; late old-link packets and
  out-of-order readings cannot restore a disconnected or newer session.
- Changing the source deletes the old local cache. Disconnect removes local phone
  readings and attempts to stop watch sharing; the offline-watch caveat is displayed.
  Revocation of Health Connect permissions is managed in system settings.
- No iOS HealthKit data or original vendor/Health Connect records are deleted.
- The English/Arabic in-app privacy screen is also the Health Connect permissions
  rationale. Update the public privacy policy and Play health-data declarations,
  complete vendor/device testing, and audit production signing before distribution.

## Tests

```sh
./gradlew :phone:testDebugUnitTest
# Only storage/UI tests on an emulator; deliberately skipped on physical devices.
./gradlew :phone:connectedDebugAndroidTest
```

Unit tests cover brands/origins, session and node isolation, rejected malformed and
stale/future readings, and retry ordering. Instrumented tests use clearly synthetic
data only to test real Android storage and serialization. UI tests cover Arabic and
English, the unavailable-data state and the absence of a Wear OS button for Amazfit.
They do not pretend to validate a real Samsung/Xiaomi/Amazfit sensor or vendor export.

Validation on 2026-10-29: both debug APKs built, both lint tasks passed (dependency
update/style warnings remain), 8 JVM unit tests passed, and 7 Android storage/UI tests
passed on an Android 16 emulator. Arabic RTL and English layouts were visually
reviewed. Both APKs have the same verified debug signing certificate. No physical
phone/watch sensor path or actual vendor Health Connect export was tested.

Installer update validation on 2026-10-29: 19 JVM tests passed (protocol, private-IP
and command restrictions, relay cancellation/size/TLS checks), and 13 Android 16
storage/UI/archive tests passed. The optional live-pairing test is skipped in the
normal suite. Separately, that test was run against a temporary Android 16 phone
emulator with a real fresh Wireless debugging code: TLS/SPAKE2 pairing and the ADB
connection succeeded, then the installer correctly refused the non-watch hardware
before sending an APK. Both debug and unsigned release builds and lint completed;
release manifest/assets were checked to exclude the installer and bundled APK.
Actual Watch7 APK transfer/installation remains **not physically tested**.

Watch-check fix: a deterministic probe of libadb 3.2.0 reproduced a buffered-read
race: its InputStream returns EOF after peer-close even though bytes remain in the
underlying stream buffer. A long feature list could therefore falsely fail the
watch check. This is a verified library-path defect, not proof that it was the
only cause on the user's uninspected Watch7. Version 0.3.1 uses a small explicit
`cmd package has-feature android.hardware.type.watch` query over shell v2, drains
the library buffer directly, and reads framed stdout/stderr/exit status instead of
inferring command completion from socket EOF. Only a successful `true` response
can approve installation. An explicit `false` still refuses phones; incomplete or
failed queries are reported as unverified, never treated as permission to install.
Model/version queries use the same framing. Streaming install reads a bounded,
newline-terminated status and still separately verifies the installed version.
Seven new response/framing/buffer-race regression tests passed (26 JVM tests total),
and the real TLS emulator test passed again after this change. Physical Watch7
validation remains pending.

References: [Data Layer](https://developer.android.com/training/wearables/data/overview),
[Health Services passive monitoring](https://developer.android.com/health-and-fitness/health-services/monitor-background),
[Health Connect](https://developer.android.com/health-and-fitness/health-connect),
[Samsung Health SDK source dependency](https://developer.samsung.com/health/data/guide/introduction.html),
[Zepp OS architecture](https://docs.zepp.com/docs/guides/architecture/arc/).
