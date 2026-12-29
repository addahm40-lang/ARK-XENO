# ARK : XENO — Native iOS companion starter

This repository contains a SwiftUI iOS companion app and a GitHub Actions workflow that builds an **unsigned iOS Simulator app** on a GitHub-hosted macOS runner.

## Included
- Server profile builder using AES-GCM encryption and a random 256-bit key stored in this device's iOS Keychain.
- Import and validate encrypted profiles on the same device that created them.
- Materials planning checklist with JSON export (no spawning or duplication).
- FOV, crosshair and circular time-of-day previews (companion-only).
- Adjustable menu-preview scale, opener-size and background-dim controls.
- Manual creature notebook called Spyglass Notes; no live game scanning.
- GitHub Actions workflow for an unsigned iOS Simulator build.

## Build in GitHub Actions
1. Create a **public** GitHub repository named `ark-xeno` (or another name).
2. Upload the contents of this folder to the repository root.
3. Open **Actions** and enable workflows if GitHub asks.
4. Run **ARK XENO iOS build** using **Run workflow**, or push a commit to `main`.
5. Download the `ARK-XENO-iOS-Simulator-Debug` artifact from a successful run.

The workflow uses `macos-15`, XcodeGen and Xcode. It is intended to verify that the SwiftUI source compiles for the iOS Simulator. It does **not** produce an installable iPhone IPA.

## Signing and installation are separate
An iPhone-installable Ad Hoc IPA requires a valid Apple Distribution certificate, a matching Ad Hoc provisioning profile that includes the target iPhone UDID, and a properly configured signing/export process. The third-party certificate/profile previously mentioned by the user have not been verified; do not upload them to GitHub or use them until their origin and authorization are confirmed. Never commit `.p12`, `.mobileprovision`, passwords, private keys, or server credentials.

A free Personal Team development build also needs Xcode on macOS and an Apple Development identity/profile. This repository does not bypass Apple's signing requirements.

## Security note on encrypted profiles
The app generates a random device-only key and stores it in iOS Keychain with `WhenUnlockedThisDeviceOnly` accessibility. An encrypted profile can only be decrypted on the same installation/device key. Reinstalling the app or moving the profile to another phone may make it unrecoverable. Keep server details separately in a secure place. The app does not connect to ARK or launch the game.

## Compatibility
The deployment target is iOS 16.0, so the app is intended to run on iOS 26 and later as well, subject to testing. It has not yet been built or tested by Xcode in this environment.
