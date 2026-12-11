# Salahaldin — release readiness and security gates

Updated 2026-12-11 (review; not a new release). This is an **integration release candidate**, not authorization to publish.

## Consolidation status (2026-12-04)

- `main` contains all three applications. PR #43 (19 proposals, nine security/privacy fixes, Symfony and Laravel 13.44.1 updates, licensed Quran editions) passed all seven workflows at e021edb and is consolidated with #63 and the remaining safe Dependabot updates on `integration/consolidation-2026-12`.
- Deferred on purpose: Capacitor 9 (#69–#72). It requires Node 24, AGP 9.2.1, Gradle 9.5.1 and raises Android minSdk from 24 to 26, which drops Android 7 TV boxes. Decide the supported mosque TV hardware first.
- The mobile app still defaults to the upstream `https://salatime.net` API and the upstream Firebase project `salatime-e3ed1`. Production builds must pass `--dart-define=SALATIME_API_URL=...` and use a project-owned Firebase configuration (see item 2).
- No vetted mosque schedule exists in `server/storage/app/prayer/schedules/`, so the TV falls back to estimated astronomical times.

## Review findings (2026-12-11)

- Main includes the mosque calendar import, opt-in My mosque and mosque-midnight fixes (#75, #76, #83).
- Open #85 (dependency consolidation) and #86 (privacy) had passing integration, security, Laravel, Android and iOS workflows on their inspected heads. They remain unmerged; rebase and rerun checks before accepting. Review overlapping updates (#79, #81, #82, #104) rather than merging competing lockfiles blindly.
- Composer audit failed on the newer #111 head (run 48488528459, job 148953367128). The JSON report was redirected into an artifact; inspect the advisory before updating the affected dependency. #104 also failed security and Laravel checks; do not merge on green integration checks alone.
- The current patch prints the Composer report without suppressing failures and adds mobile calendar date/timezone validation. Its tests and device behavior remain to be verified.

## Earlier verified automated checks (2026-11-21)

- GitHub Actions workflow run 44915110212: TV npm, backend npm, Composer, and repository secret audits all passed on the preceding integration commit.
- Workflow run 44915108313: Flutter analysis/tests, TV typecheck/tests/build, and API syntax/contract checks passed.
- Workflow run 44915108413: Flutter Android debug QA APK passed; **not** a signed production build.
- Security Advisory Scout queried OSV versions for Laravel 13.43.0, Symfony HTTP Foundation 8.1.11, firebase/php-jwt 7.2.2, Guzzle 7.16.5, Stripe PHP 20.3.2, Vite 8.3.8, Axios 1.21.1, Capacitor core 8.6.2 and others; none returned known advisories. This does **not** certify absence of vulnerabilities.
- Recitation cache hardening on this branch requires an MP3 header for cached files, bounds cached sizes, and rejects non-standard HTTPS ports; new tests cover port rejection.

## Required before production launch

1. **Branch consolidation:** merge the consolidation PR after all CI checks pass on its final head, then delete branches whose work it contains.
2. **Signing and identity:** confirm final Android TV and mobile package IDs, Google Play listing ownership, production signing keystore, and release versionCode/versionName. The identifiers were changed in PR #74 to `dk.salahaldin.tv` and `dk.salahaldin.app`; see Identity below. Verify store ownership and signing before distribution; do not change identifiers again blindly.
3. **Native builds:** verify signed Android app bundles, Android TV APK, and iOS build/entitlements on actual devices. Debug APK success does not prove release signing or store acceptance.
4. **Native behavior:** test notifications/exact alarms, audio in background, TV boot recovery, network failure and offline Quran playback, time-zone and DST rollover, high-latitude Ramadan timetables, accessibility and RTL.
5. **Server deployment:** verify production PHP 8.4/required extensions, Laravel 13 migration, HTTPS-only origins/cookies, APP_DEBUG=false, secret environment variables, database backup/rollback, queue and scheduler supervision.
6. **Quran/media rights:** independently verify licensing, attribution and redistribution permissions for all text, translations, tafsir, fonts, images and audio; avoid shipping materials without affirmative rights.
7. **Data quality:** configure the official mosque prayer/iqama timetable and verify the time source and manual overrides. Design preview times are samples, not real mosque times.
8. **Privacy/security:** production login and OIDC redirect setup, secure storage, backup recovery, data deletion and incident reporting are required before accepting accounts.

Only mark release-ready when each item is verified and signed off.
## Identity (2026-12-04)

- Android/iOS app ID: `dk.salahaldin.app` (iOS widget `dk.salahaldin.app.SalaTimeWidget`, App Group `group.dk.salahaldin.app`). Android TV: `dk.salahaldin.tv`. Java/Kotlin namespaces and internal method-channel names are unchanged.
- App Store ID is unset until the listing exists: pass `--dart-define=SALAHALDIN_APP_STORE_ID=<id>` and set `appStoreID` in `SalaTimePlatformBridge.swift`. Until then iOS update checks find nothing and the review button opens nothing.
- Firebase analytics stay off because `firebase_options.dart` still belongs to the upstream project. Create a Salahaldin Firebase project, run `flutterfire configure`, then change the package check in `firebase_analytics_bootstrap.dart`.
- Before the first release: register both IDs and the App Group in Apple Developer and Google Play, and update Google/Apple sign-in client IDs on the server (`server/.env.example`).
