# Downloadable Quran library

This feature adds an independent download library to the existing Quran edition screen.
The existing Arabic Quran, bundled translations and tafsir remain available offline.
No optional corpus is added to Flutter assets or native installation packages.

## Publisher candidates

The weekly candidate workflow downloads only explicit QuranEnc publisher editions.
It rejects missing or invalid exports, wrong verse counts, altered strings, unexpected
SQLite tables, oversized packages and untrusted publisher redirects. Its artifacts
are unsigned and not publishable until the responsible reviewer approves the original
source, rights, attribution, transcript information, edition version and content.
The original publisher archives and terms snapshot are retained as review evidence.
Candidate coverage is not a claim that every translation on GitHub may be redistributed.
Danish, Badini additions and other providers still require edition-specific source review.

## First-time release setup (repository administrator)

1. On a trusted machine, generate an Ed25519 signing key:
   `openssl genpkey -algorithm ED25519 -out quran-library-signing.pem`
2. Keep the private key in secure backup storage, never commit it. Create GitHub
   environment `quran-library-release`, restrict it to the `main` branch, require
   human approval (where available), and create environment secret
   `QURAN_LIBRARY_SIGNING_KEY` containing the PEM. Do not put this key in an app build.
3. Obtain the raw public key for the app:
   `openssl pkey -in quran-library-signing.pem -pubout -outform DER | tail -c 32 | base64`
4. Build the app with public, non-secret Dart defines:
   `--dart-define=QURAN_LIBRARY_URL=https://raw.githubusercontent.com/Arabvpsnet/Salahaldin/quran-library-public/`
   and `--dart-define=QURAN_LIBRARY_PUBLIC_KEY=<base64 raw 32-byte public key>`.
   Use the same key on Android and iOS. Without these values the new network feature
   is disabled; the bundled Quran remains unchanged. A future key rotation requires
   an explicit migration and new trusted client key.
5. Run the Quran candidate workflow on main. Inspect the successful run's
   `unsigned-quran-candidates` artifact and the source evidence. Review all active
   edition IDs, then run `Publish reviewed Quran download packages` on main with
   that run ID and the approved edition IDs. The publisher job checks that previous
   versions are not rolled back or silently replaced, preserves older immutable files,
   and publishes only signed data to `quran-library-public` (never to app assets).
6. After publishing, test Android and iOS with the configured origin/key. The library
   verifies Ed25519 signatures, hashes, sizes and all canonical verse identities.
   Failed or corrupt updates cannot replace a validated local file.

## User behavior

- Existing library: download icon opens the optional edition library.
- Search by language/publisher/title, download an edition, read offline or delete it.
- Optional auto-update checks installed editions when the library opens. It is off
  until enabled by the user. No new editions download automatically.
- The client uses only the configured HTTPS host; redirects, unexpected origins,
  unsigned catalogs, bad hashes, incomplete data, and version rollbacks are refused.
- The release branch contains no application or signing key. Publisher evidence and
  approval records stay with the reviewed artifacts; retain a durable copy externally
  in accordance with QuranEnc terms. Preserve notes and credits and do not display
  inappropriate advertisements beside Quran text.

The automatic weekly workflow prepares candidates; it does not autonomously publish
unreviewed religious texts. The public signed feed is not active until first publication.
