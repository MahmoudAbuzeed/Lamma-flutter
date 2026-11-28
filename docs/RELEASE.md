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
| `pubspec.yaml` | `version:` (the store's version and build number) |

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

## What a shipped build reports

Uncaught errors are sent as `app_error` analytics events (type, message, first stack frames;
one per distinct error, at most 20 a session) through the same `/analytics/events` batches as
product events. The admin analytics summary counts them per day; the details are the `props` of
the `ClientEvent` rows named `app_error`.

## Not part of this release

- **Push notifications**: the backend can send them, but the app registers no device token yet
  (it needs a Firebase project and the `aps-environment` entitlement).
- **Android**: `android/` builds in CI, with debug signing and no app-link intent filter.
