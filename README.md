# Focus Lock

A Flutter-based focus timer and app restriction app.

## Current progress
- Flutter app structure and dark dashboard UI
- Focus duration presets (15, 25, 45, 60 minutes)
- Start, pause, resume and end session controls
- Saved app-selection preferences and completed-session count
- App selection screen (demo data only at this stage)

## Platform roadmap
- Android: native installed-app discovery and foreground-app restriction service, using permissions explicitly granted by the user.
- iOS: Screen Time APIs (FamilyControls, ManagedSettings and DeviceActivity), subject to Apple's entitlement and authorization requirements.

## Important
This first milestone is a UI prototype. It does not yet block other apps. Native enforcement, reliable timer persistence across process/device restarts, and permission flows are separate implementation and testing steps.

## Run
Install Flutter SDK and Android Studio, then run `flutter pub get` and `flutter run`.
