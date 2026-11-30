# iPhone deployment

## Build flow

The `iphone-deploy` branch is a deployment snapshot of `dev`. Pushes to this branch, or a manual workflow dispatch, run `.github/workflows/ios-build.yml`.

The workflow:
1. Installs Godot 4.7.2 and its export templates on a GitHub-hosted macOS/Xcode 27 runner.
2. Imports the project and exports the Godot iOS Xcode project.
3. Builds the iPhoneOS Debug target without Apple code signing.
4. Packages the resulting app as `SilverhartSaga-unsigned.ipa` and uploads it as a GitHub Actions artifact.

## Installing with AltStore

This CI artifact is intentionally unsigned. Download the IPA from the successful workflow run's **Artifacts** section, then use AltStore/AltServer to sideload it with the Apple ID configured in AltStore. The signing/provisioning step is performed for your device during sideloading; no Apple certificates, private keys, or passwords are stored in GitHub.

A free Apple Personal Team has the usual short provisioning lifetime and app refresh requirements. A paid Apple Developer membership is not required for this initial personal-device test.

## Current iOS export settings

- Godot 4.7.2 stable, standard GDScript.
- Export preset name: `iOS`.
- Bundle identifier: `com.scottenoc.silverhartsaga` (change if it conflicts with another app installed on the device).
- App Store Team ID: syntactically valid placeholder for the unsigned CI export only. It is not an Apple signing identity.
- Mobile renderer: Godot Mobile.
- ETC2/ASTC texture variants enabled for iOS imports.

This pipeline proves export and device-SDK compilation; it does not yet prove the game is playable or performant on the iPhone. Touch controls, safe-area layout, and real-device visual/performance testing remain separate tasks.
