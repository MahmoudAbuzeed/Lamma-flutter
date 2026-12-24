# Handoff for the repository admin and release agent

Automate internal TestFlight distribution for **Lammaa** in the mobile repository `MahmoudAbuzeed/Lamma-flutter`. The iOS bundle ID is `app.lamma.lamma`, the Apple Developer Team ID is `QD4C9C7B75`, and the existing TestFlight group is `internal` (lowercase). The mobile contributor lacks GitHub environment-settings access. The repository admin owns the account setup below. The release agent owns the workflow change.

## 1. Repository admin — configure GitHub

Open **Settings → Environments** in the mobile repository. Select **New environment**, enter `testflight`, and choose **Configure environment**. If it already exists, open it. Under **Environment variables**, click **Add environment variable** for each row. [Open this repository’s environments](https://github.com/MahmoudAbuzeed/Lamma-flutter/settings/environments) · [GitHub environment guide](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)

| Variable name | Exact value |
| --- | --- |
| `APPSTORE_ISSUER_ID` | `374cb9e9-2fca-4a77-9af5-a6c3e05b909b` |
| `APPSTORE_API_KEY_ID` | `N7R5TWDG2W` |

Under **Environment secrets**, click **Add environment secret** for each row. Have the Apple account or signing-key owner enter these values directly in GitHub. Share only the names and setup status with the agent.

| Secret name | Value to enter |
| --- | --- |
| `APPSTORE_API_PRIVATE_KEY` | Full multiline text of the App Store Connect API key `AuthKey_N7R5TWDG2W.p8`, including its BEGIN and END lines. The backend’s Sign in with Apple key serves a separate purpose. |
| `BUILD_CERTIFICATE_BASE64` | Base64 of the exported Apple Distribution certificate **and its private key**, together in a password-protected `.p12`. |
| `P12_PASSWORD` | The password chosen when exporting that `.p12`. |
| `BUILD_PROVISION_PROFILE_BASE64` | Base64 of the App Store Connect distribution `.mobileprovision` for `app.lamma.lamma`. It must match the certificate and support Push Notifications, Sign in with Apple, and Associated Domains. |

In **App Store Connect → Users and Access → Integrations → App Store Connect API**, confirm that the listed key ID belongs to this issuer and has permission to upload builds and manage the internal group. The upload action documents the **App Manager** role. The private key is downloadable once. If the owner no longer has it, coordinate a replacement and update the key ID and secret together. [TestFlight upload action](https://github.com/Apple-Actions/upload-testflight-build)

### If Keychain shows only Apple Development

The GitHub job described here needs an **Apple Distribution** identity for team `QD4C9C7B75`. A previous TestFlight upload can succeed with Xcode cloud signing even when the Mac has only a development identity. [Apple cloud-managed certificates](https://developer.apple.com/help/account/certificates/cloud-managed-certificates)

1. Ask the person who signed the previous release whether they have the distribution identity. On their Mac, open **Keychain Access → login → My Certificates**, expand **Apple Distribution** for the team, and confirm the private key appears beneath it. If present, export that identity as a password-protected `.p12` and use the App Store Connect profile that includes that certificate.
2. If nobody has an exportable identity, an Apple Developer **Account Holder or Admin** can create one on their Mac. In **Xcode → Settings → Accounts** (called **Apple Accounts** in some versions), select the team, open **Manage Certificates**, click **+**, and choose **Apple Distribution**. Then export the new identity from Keychain Access as above. Downloading a public `.cer` alone cannot restore its private key. [Apple certificate roles](https://developer.apple.com/help/account/certificates/certificates-overview/)
3. For a new certificate, open **Apple Developer → Certificates, Identifiers & Profiles → Profiles → + → App Store Connect**. Select the iOS App ID `app.lamma.lamma`, select the new distribution certificate, name the profile, generate it, and download the `.mobileprovision`. [Apple provisioning guide](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/)

To copy each binary file as a single-line secret, run one command at a time with the actual path and paste into its corresponding GitHub field before running the next command. [GitHub iOS signing guide](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications)

```bash
base64 -i "/path/to/distribution.p12" | tr -d '\n' | pbcopy
base64 -i "/path/to/Lamma.mobileprovision" | tr -d '\n' | pbcopy
```

## 2. Release agent — add the TestFlight job

1. Extend the existing CI workflow with a macOS deployment job that declares `needs: check` and `environment: testflight`. Run it on trusted `v*` release tags, or on manual dispatch from `main` when an explicit upload input is selected. Keep credentials scoped to this job. The current iOS check builds an unsigned simulator app. [Existing CI workflow](../.github/workflows/ci.yml)
2. Reuse the repo’s pinned Xcode and Flutter setup, CocoaPods configuration, code generation, and localization steps. Decode the certificate and profile under `RUNNER_TEMP`, import the identity into a temporary keychain, and install the profile for the selected Xcode version. Configure archive and App Store Connect export signing for the specified team, identity, bundle ID, and profile. Clean up temporary signing files and the keychain when the job finishes.
3. Run `dart run tool/release/preflight.dart`. Build a signed device IPA using `flutter build ipa --release --dart-define-from-file=env/prod.json`, the matching export options, and the obfuscation and symbol options in the release guide. Supply a fresh build number above the latest TestFlight build for this version, including earlier manual uploads. Retain the symbols against that version and build number. [Project release guide](RELEASE.md) · [Flutter iOS release guide](https://docs.flutter.dev/deployment/ios)
4. Resolve the actual IPA file under `build/ios/ipa/` and pass its path as `app-path` to `Apple-Actions/upload-testflight-build`. Pin a reviewed revision supporting group assignment. Map the action’s `issuer-id` to `vars.APPSTORE_ISSUER_ID`, `api-key-id` to `vars.APPSTORE_API_KEY_ID`, and `api-private-key` to `secrets.APPSTORE_API_PRIVATE_KEY`. Set `wait-for-processing` to `'true'` and `groups` to `internal` so the workflow explicitly delivers to the existing group. [Action inputs](https://github.com/Apple-Actions/upload-testflight-build/blob/main/action.yml)

## 3. Verify the first delivery

Run the manual upload from `main`. In **App Store Connect → Lammaa → TestFlight → Internal Testing → internal → Builds**, confirm the exact version and build number are available to test. Resolve any export-compliance prompt using the app owner’s declaration. Have one existing tester install that build. Return the GitHub Actions run link, version, build number, and tester confirmation to the mobile team. [Apple internal testing guide](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers)
