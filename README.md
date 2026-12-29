# ARK : XENO — Native iOS companion

This repository contains a SwiftUI iOS companion app. GitHub Actions can compile an unsigned iOS Simulator build and separately run an unsigned generic iOS device compile check.

## Included in the current companion app
- Local server-profile builder using AES-GCM encryption and a random 256-bit key stored in this device's iOS Keychain.
- Import and validate encrypted profiles on the same device that created them.
- Materials planning checklist with JSON export (no in-game spawning or duplication).
- FOV, crosshair and circular time-of-day previews (companion-only).
- Adjustable menu-preview scale, opener size and background dim.
- Manual creature notebook; no live game scanning.

## GitHub Actions builds
- **ARK XENO iOS Build** (`.github/workflows/ios-build.yml`) builds and packages an unsigned iOS Simulator app.
- **ARK XENO iOS Device Compile Check** (`.github/workflows/ios-device-validation.yml`) checks whether the project compiles for a generic iOS device target without code signing.

Open the repository's **Actions** tab and run the workflow you want with **Run workflow**. The simulator workflow uploads `ARK-XENO-Simulator`; the device compile-check workflow uploads `ARK-XENO-Unsigned-iOS-Device-App`.

**Important:** An unsigned device app ZIP is not an installable IPA. Neither workflow signs an app or installs it on an iPhone. A physical-device Ad Hoc IPA requires an authorized Apple Distribution certificate, a matching Ad Hoc provisioning profile that includes the target iPhone UDID, and a correctly configured signing/export process. A free Personal Team development build also requires Xcode on macOS and an Apple Development identity/profile. These workflows do not bypass Apple's signing requirements.

## Credential safety
Never commit or upload `.p12`, `.mobileprovision`, private keys, certificate passwords, server passwords, or other secrets to the repository or workflow logs. Only use signing material you are authorized to use and whose origin you can verify.

## Encrypted profile limitation
The app creates a random device-only key and stores it in iOS Keychain with `WhenUnlockedThisDeviceOnly` accessibility. An encrypted profile is only decryptable on the device/installation holding that key. Reinstalling the app or moving the profile to another phone may make it unrecoverable. The trigger JSON is a selector, not a credential package.

## Current limitations
The app currently does **not** connect to ARK multiplayer servers, launch or control the ARK game, or implement live game integration. The materials and visual tools are companion previews only. The deployment target is iOS 16.0; compatibility with iOS 26/27 still needs real-device testing.
