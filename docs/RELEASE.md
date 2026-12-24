# Releasing the app

What a store build needs, and the one check that guards it. Nothing here is secret: the app
holds no provider keys.

## The check

```bash
dart run tool/release/preflight.dart        # reads env/prod.json
```

It exits 1 and lists every problem until:

- `env/prod.json` has `FLAVOR: prod`, an https `API_URL` ending in `/api`, an https
  `APP_LINK_BASE`, and https `PRIVACY_URL` and `TERMS_URL`, none on a placeholder host
  (`localhost`, `example.com`, `CHANGE-ME`, …);
- `APP_LINK_HOST` in `ios/Flutter/AppLinks.xcconfig` is the host of `APP_LINK_BASE`;
- the iOS entitlements and the privacy manifest are in place.

## Fill in once the domain exists

| Where | What |
|---|---|
| `env/prod.json` | `API_URL` (`https://api.<domain>/api`), `APP_LINK_BASE` (the same value the backend runs with), `PRIVACY_URL`, `TERMS_URL`, the Google client ids if Google sign-in ships, and `REVENUECAT_IOS_KEY` (RevenueCat's public App Store key, `appl_…`) once a pass or Pro is sold: without it the build sells nothing |
| `ios/Flutter/AppLinks.xcconfig` | `APP_LINK_HOST`: the host of `APP_LINK_BASE` |
| `pubspec.yaml` | `version:` only for a bigger step (1.1.0, 2.0.0): CI picks the next patch itself, and the build number |

The privacy and terms pages must be live before review: Settings → About links to them, and App
Store Connect asks for the same privacy URL.

## Apple Developer account

The bundle id is `app.lamma.lamma`, team `QD4C9C7B75`, automatic signing. The app asks for two
capabilities (`ios/Runner/Runner.entitlements`); enable both on the App ID:

- **Sign in with Apple**: without it the Apple button fails on a real device.
- **Associated Domains** (`applinks:<APP_LINK_HOST>`): an invite link opens the app instead of
  the browser. The backend serves the association file on the link host once it is given
  `APPLE_TEAM_ID` and `APPLE_BUNDLE_ID` (backend `docs/GO_LIVE.md`).

`ios/Runner/PrivacyInfo.xcprivacy` declares what the app collects (email, name, user id, photos,
audio, user and gameplay content, product interaction, crash data; nothing is used for
tracking). The privacy answers in App Store Connect must say the same; change both together.

## Build

```bash
dart run tool/release/preflight.dart
flutter build ipa --release --dart-define-from-file=env/prod.json \
  --obfuscate --split-debug-info=build/symbols
```

Keep `build/symbols` for the build you ship: it turns an obfuscated stack back into names.

## Store builds from CI

`.github/workflows/ci.yml` builds, signs and sends the app to both stores. Which branch was
pushed decides how far it goes:

| Push (or merged pull request) to | iOS | Android |
|---|---|---|
| `testing` | TestFlight, group `internal` | Google Play, internal testing |
| `main` | TestFlight, then App Store review; Apple releases the version as soon as it approves it | Google Play production review, with a full rollout after approval and publishing |

Day-to-day work goes to `testing`. `main` takes a pull request from `testing` when a release is
wanted: every push to it is a store release. Pull requests and other branches get the checks
only. A test build without a push:

```bash
gh workflow run ci --ref testing -f test_build=true     # or Actions → ci → Run workflow, "test_build" ticked
```

**The switch.** Pushes to `main` release only while the repository variable `RELEASE_FROM_MAIN`
is `true` (Settings → Secrets and variables → Actions → Variables, or
`gh variable set RELEASE_FROM_MAIN --body true`). Without it a push to `main` runs the checks.
Turn it on once `main` takes changes only through pull requests (Settings → Branches), so that
nothing reaches the stores by a stray push.

**The version** is the patch after the newest version Apple approved: 1.0.0 is live, so builds
are 1.0.1 until 1.0.1 is approved, then 1.0.2. Raise `version:` in `pubspec.yaml` only for a
bigger step (1.1.0, 2.0.0): CI takes it when it is higher. The `+build` part is not read. The
build number is above every build App Store Connect (or Google Play, for the version code)
holds, uploads by hand included, and at least the run's number, so a run on `testing` and one
on `main` at the same time never take the same one. Android gets the same version name.

**What's New** is a standard line in Arabic and English (`DEFAULT_NOTES` in
`tool/release/versions.mjs`). A release with its own text changes `release_notes/ar.txt` and
`release_notes/en.txt` in its pull request: a file counts when it changed since the tag of the
previous release, so old notes are never shown again. Google Play takes 500 characters a
language; the run stops on a longer one. The App Store gets the Arabic text for its `ar-SA`
page and the English one for any other; Google Play follows its store listing's languages the
same way.

**A second release before Apple answers.** Apple reviews one version at a time. A push to
`main` while the version is still waiting for review (or in review) withdraws that review and
sends the version again with the newer build. A version someone opened by hand in App Store
Connect is renumbered when it is lower, and stops the run when it is higher (raise `pubspec.yaml`
to it, or delete it there).

**Tags.** A release tags its commit `v<version>` (moved if the version is sent again). A tag
starts no run.

What happens, in order:

1. `check`, and `store-plan` on Linux: what the `testflight` environment lacks, in seconds; the
   version, build number and What's New (`tool/release/release_plan.mjs`,
   `tool/release/release_notes.mjs`).
2. `ios-build`, on macOS: the preflight above; the certificate into a keychain that lives for
   the run and the profile into Xcode's folder; `flutter build ipa` with the obfuscation options
   above.
3. `app-store`, on Linux: sends the ipa, waits for Apple's processing and adds the build to
   `internal`; for a release, `tool/release/app_store_submit.mjs` makes or updates the App
   Store version, attaches the build, writes What's New and submits it for review, released
   after approval. When only this job fails, run it again alone (`gh run rerun <run id>
   --failed`): the ipa is the run's artifact for seven days.
4. `google-play-config` checks the five Android secrets. On production runs it fails and names
   every missing secret. Test runs may skip Android when the entire environment is empty.
   The `google-play` job obtains a fresh version code, signs and archives the AAB, and uploads
   it with localized release notes. Production commits submit the changes for review.
5. `release-tag` requires successful submissions to both stores.

The archive is signed by hand: the job writes `ios/Flutter/Signing.xcconfig`, which
`Release.xcconfig` includes when it exists. The file is gitignored and never exists on a
developer's Mac, where signing stays automatic. It also sets `APS_ENVIRONMENT`, the build
setting `Runner.entitlements` reads as `aps-environment`, to `production`, the value the
distribution profile has; both xcconfigs default it to `development`.

The symbols of each iOS build are the run's artifact `symbols-<version>-<build>`: `build/symbols`
for an obfuscated Dart stack (`flutter symbolize`) and the dSYMs for a native crash. GitHub
keeps an artifact 90 days; download the one of a build that goes to the App Store and keep it.
The Android bundle is the artifact `aab-<version>-<code>` for seven days, for Huawei AppGallery,
which is still uploaded by hand (see "Android release").

### The `testflight` environment

Settings → Environments → `testflight`: everything Apple, for test builds and releases alike.
Nothing in it is in the repository.

| Kind | Name | Value |
|---|---|---|
| variable | `APPSTORE_ISSUER_ID` | The issuer of the App Store Connect API key (Users and Access → Integrations) |
| variable | `APPSTORE_API_KEY_ID` | That key's id. It needs the App Manager role: it reads the builds, uploads one, adds it to the group and submits a version for review |
| secret | `APPSTORE_API_PRIVATE_KEY` | The text of the key's `.p8`, BEGIN and END lines included. It is not the Sign in with Apple key the backend holds |
| secret | `BUILD_CERTIFICATE_BASE64` | The Apple Distribution certificate with its private key, exported as a `.p12`, in base64 on one line |
| secret | `P12_PASSWORD` | The password of that `.p12` |
| secret | `BUILD_PROVISION_PROFILE_BASE64` | The App Store profile of `app.lamma.lamma` made for that certificate, with Push Notifications, Sign in with Apple and Associated Domains, in base64 on one line |

```bash
gh variable set APPSTORE_ISSUER_ID --env testflight --body '<issuer id>'
gh variable set APPSTORE_API_KEY_ID --env testflight --body '<key id>'
gh secret set APPSTORE_API_PRIVATE_KEY --env testflight < AuthKey_<key id>.p8
base64 -i distribution.p12 | tr -d '\n' | gh secret set BUILD_CERTIFICATE_BASE64 --env testflight
gh secret set P12_PASSWORD --env testflight          # asks for the value
base64 -i profile.mobileprovision | tr -d '\n' | gh secret set BUILD_PROVISION_PROFILE_BASE64 --env testflight
```

The certificate and the profile in use end on 2027-12-14: after that the job fails at signing
until both secrets hold new ones. The profile names the certificate, so they are replaced
together.

### The `google-play` environment

1. In Google Cloud, select a project, enable the Google Play Android Developer API, and
   create a service account for this workflow. Generate its JSON key and keep it in the
   GitHub environment secret below. [Google Play API setup](https://developers.google.com/android-publisher/getting_started)
2. In Play Console → Users and permissions, invite the service account's email. Give it
   app-level access to `app.lamma.lammah` to view app information, release to testing tracks
   and release to production. Confirm the upload certificate in Play Console matches the
   keystore used for the last accepted AAB.
3. A repository admin opens Settings → Environments → `google-play` and adds these five
   environment secrets. [Repository environments](https://github.com/MahmoudAbuzeed/Lamma-flutter/settings/environments)

| Kind | Name | Value |
|---|---|---|
| secret | `PLAY_SERVICE_ACCOUNT_JSON` | The JSON key of a Google Cloud service account, invited in Play Console (Users and permissions) with the right to release `app.lamma.lammah` to testing and production |
| secret | `ANDROID_KEYSTORE_BASE64` | The upload keystore (`.jks`) Play Console knows for the app, in base64 on one line |
| secret | `ANDROID_KEYSTORE_PASSWORD` | Its password |
| secret | `ANDROID_KEY_ALIAS` | The alias of the upload key in it |
| secret | `ANDROID_KEY_PASSWORD` | That key's password |

```bash
gh secret set PLAY_SERVICE_ACCOUNT_JSON --env google-play < service-account.json
base64 -i upload.jks | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64 --env google-play
gh secret set ANDROID_KEYSTORE_PASSWORD --env google-play     # asks for the value
gh secret set ANDROID_KEY_ALIAS --env google-play
gh secret set ANDROID_KEY_PASSWORD --env google-play
```

Use a test build from `testing` to verify the service account and upload key on the internal
track. For production, check that the repository variable `RELEASE_FROM_MAIN` is `true`
and merge the release into `main`. Check the run's `google-play` summary and the version code
in Play Console → Publishing overview.

A production commit replaces any pending review and submits all ready changes for the app,
including changes made in Play Console. After a rejection, Google can require a manual
submission. In that case the workflow saves the release, fails the production job and
withholds the release tag. Use **Publishing overview → Send changes for review** for that
saved version. Rerunning the upload creates another build. With managed publishing enabled,
publish the approved changes in Play Console when ready. [Google Play edit commits](https://developers.google.com/android-publisher/api-ref/rest/v3/edits/commit)

### Rules for both environments

Limit each environment to the `main` and `testing` branches (its "Deployment branches and
tags"), so no other branch can read the keys.

Apple takes builds made with the iOS 26 SDK until April 2027 (its warning 90725 on every
upload says so): before then the Xcode pinned in `ci.yml` (`Xcode_26.5`) moves to 27.

The repository is public, so its Actions minutes are free. Only the iOS build runs on macOS
(about half an hour) and the wait for Apple's processing is on Linux: were the repository
private again, a macOS minute is billed as ten, and a job that "was not started" is then the
account's Actions budget or payment, under the owner's Billing & plans.

GitHub's macOS runners are sometimes short: an `ios-build` job that ends as cancelled after a
quarter of an hour in the queue, with the annotation "The job was not acquired by Runner of
type hosted", never ran. Run it again alone (`gh run rerun <run id> --failed`); the checks
before it are kept.

Anyone signed in to GitHub can download a public repository's artifacts and read its logs.
The ipa and aab artifacts are the signed builds themselves, kept seven days; the symbols say
nothing the source does not. No step prints or uploads a secret; keep it so when a job changes.

## What a shipped build reports

Uncaught errors are sent as `app_error` analytics events (type, message, first stack frames;
one per distinct error, at most 20 a session) through the same `/analytics/events` batches as
product events. The admin analytics summary counts them per day; the details are the `props` of
the `ClientEvent` rows named `app_error`.

## Android release for Google Play and Huawei AppGallery

The Google Play and Huawei AppGallery builds use `app.lamma.lammah` and share one Firebase registration, **Lamma Android**.
Android treats the previous package, `app.lamma.lamma`, as a separate installation. The Kotlin
namespace and the iOS bundle ID are still `app.lamma.lamma`.

### Remote registrations

| Use this value | Production setting |
|---|---|
| Android package | `app.lamma.lammah` |
| Firebase project | `lamma-1af5c` (project number `1076695723508`) |
| Firebase Android app | `Lamma Android` · `1:1076695723508:android:d24893c8c062c3c3569da1` |
| Google Cloud project owning the production OAuth clients | `847261472007` (from `GOOGLE_SERVER_CLIENT_ID` in `env/prod.json`) |
| Local release certificate SHA-1 | `BE:B0:6E:B2:6A:E7:43:3D:DF:F9:EC:BE:8F:7C:6C:4C:ED:20:C3:01` |
| Local release certificate SHA-256 | `A5:99:86:65:73:77:E8:28:46:EA:D0:76:30:77:CB:E6:C4:C1:A6:09:67:A8:57:AD:44:4E:7F:29:27:76:EF:5D` |

The local fingerprints come from `:app:signingReport`. For production OAuth and API key
restrictions, use the app signing certificate of the build each store delivers.

- [ ] **Google Play Console.** Confirm the listing uses `app.lamma.lammah`. Under App integrity,
  copy the SHA-1 of the **app signing key certificate**. The upload key authenticates the AAB
  submission. [Google client authentication](https://developers.google.com/android/guides/client-auth)
  State on 2026-12-14: the listing is public under `app.lamma.lammah`. Still open: the SHA-1 and
  SHA-256 of the app signing key certificate, which the Google Sign-In and invite link items
  below both wait for.

- [ ] **AppGallery Connect.** Confirm the Android app record uses `app.lamma.lammah`.
  If the old package is already bound to a record, create a record for the new package.
  Under App Signing → Method 2, the existing `sign.zip` can be reused when using the same
  release key. Record the SHA-1 of the AppGallery app signing certificate and store a copy of
  `sign.zip` outside `build/`, which Flutter can clean.
  [Huawei release FAQ](https://developer.huawei.com/consumer/en/doc/app/agc-help-releasefaq-0000001110342644/)
- [x] **Firebase registration and configuration.** Firebase project `lamma-1af5c` contains
  **Lamma Android** for `app.lamma.lammah`. The SDK configuration in `android/app/google-services.json`
  includes both Android packages. Gradle selects the client matching the release application ID.
  Its Firebase App ID matches the Android entries in `firebase.json` and `lib/firebase_options.dart`.
  Both app startup and background messaging use the generated Android resources.
- [x] **Firebase build verification.** `:app:processReleaseGoogleServices` passed. The signed
  production AAB was verified as `app.lamma.lammah`, version `1.0.0`, build `1`.
- [ ] **Firebase device verification.** Install a test release from each store. Select
  **Lamma Android** in Firebase, confirm an Analytics event from a device with analytics debug
  mode enabled, and confirm a controlled test crash reaches Crashlytics after relaunch.
- [ ] **Google Sign-In.** In Google Cloud project `847261472007`, open Google Auth Platform →
  Clients. Verify an Android OAuth client for `app.lamma.lammah` and each distinct store signing
  SHA-1. One client covers both stores if their certificates match. Register the debug SHA-1
  separately if development builds use Google Sign-In. The backend verifies ID tokens against
  the web OAuth client ID in `GOOGLE_SERVER_CLIENT_ID`. [Google client authentication](https://developers.google.com/android/guides/client-auth)
  State on 2026-12-14: the project (`lamma-516811`) holds two Android clients for
  `app.lamma.lammah`. **Lamma Android lammah (release key)** has the local release SHA-1 above.
  **Lamma Android lammah (debug key, Mahmoud's Mac)** has that machine's debug SHA-1,
  `18:91:3A:D0:BF:55:8F:D7:BA:51:43:2D:94:2D:30:35:CC:04:B0:FF`; another development machine
  needs a client with its own. Still open: a client with the SHA-1 of Play's app signing
  certificate when it is not the release key. Without it, Google Sign-In fails with a
  configuration error on a build installed from Google Play while the same APK installed by
  hand signs in. The backend logs a token it refuses with the reason and the clients it names
  (`Google ID token refused: … (aud …, azp …)`); a failure on the device reaches no backend log.
- [ ] **Invite links.** Check the hosted invite page and any Android download buttons for
  links targeting the old package or store listing. The Android manifest handles the
  `lamma://` scheme. If both apps are installed, test which app opens an invitation.
  State on 2026-12-14: no hosted page, redirect or message names a package. The landing page
  and the invite pages link to the `app.lamma.lammah` Play listing, and `assetlinks.json`
  lists `app.lamma.lammah` with the local release SHA-256; Play's app signing SHA-256 is added
  when known, and matters once the manifest gets a verified `https` filter for the link host.
  Still open: the test with both apps installed.
- [ ] **Google API restrictions.** If any production API key has an Android app restriction,
  allow the package with each distinct distribution SHA-1. Preserve entries used by live versions.

To refresh the SDK configuration for the registered app and verify the release package match,
run these commands from the project root.

```bash
npx -y firebase-tools@latest apps:sdkconfig ANDROID '1:1076695723508:android:d24893c8c062c3c3569da1' --project lamma-1af5c --out android/app/google-services.json
(cd android && ./gradlew :app:processReleaseGoogleServices)
```

### Other services used by the app

| Service | Action for this Android release |
|---|---|
| Lamma backend and LiveKit | Test login, joining a room, and a voice call against production. LiveKit uses a room token issued by the backend. The backend keeps no package allowlist: room tokens, push and sign-in codes carry no package (checked 2026-12-14). |
| Hosted checkout | Off in production (`payment_paymob`), and the app has no screen that opens it yet. The checkout returns to `<APP_LINK_BASE>/billing/return`, a backend page that says what happened and holds one button, `lamma://plans`; it names no package. When the app opens a checkout, open `checkoutUrl` in the browser (`LaunchMode.externalApplication`), not a web view, and read `subscription/me` again when the player comes back. Before it is turned on, complete a test checkout and check that it ends on that page. |
| Apple Sign-In and RevenueCat | These integrations are iOS-only in this app. Their registrations follow the existing iOS bundle ID. |
| Huawei push on devices without Google Play services | The app skips FCM on those devices. If push is required, enable Huawei Push Kit for the new app and implement HMS token handling in the client and delivery to those tokens on the backend. |

### Build and verify

With the release keystore configured in `android/key.properties`, run from the project root:

```bash
dart run tool/release/preflight.dart
flutter build appbundle --release --dart-define-from-file=env/prod.json
```

- [ ] For each store being released to, upload `build/app/outputs/bundle/release/app-release.aab`
  to its `app.lamma.lammah` listing and confirm the package name shown by the store.
- [ ] Install a test release from each store. On devices with Google Play services, verify that
  Google login reaches the backend and a test push arrives after notifications are enabled.
- [ ] On a Huawei device without Google Play services, verify startup, email or enabled
  phone sign-in, and invite handling. Confirm the Google button is hidden and the app skips
  FCM registration and its permission prompt.
