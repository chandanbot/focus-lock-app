# Focus Lock

Flutter focus timer with an Android-native app restriction prototype.

## Implemented in the development branch
- Dark Flutter dashboard and focus timer controls.
- Reads launchable apps from Android PackageManager.
- Lets the user select installed apps by package name.
- Android AccessibilityService detects when a selected app opens.
- A full-screen Focus Lock overlay appears over selected apps during an active session.
- Native session expiry is stored in Android SharedPreferences, so the blocking deadline survives the Flutter screen/process being closed.
- The overlay automatically disappears when the session expires or is stopped.

## Android setup still required
1. Install Flutter SDK and Android Studio on a development computer.
2. Generate/complete the local Flutter Android wrapper files with Flutter tooling if they are not present.
3. Run `flutter pub get` and build/run on a physical Android phone.
4. In Android Settings > Accessibility, the user must explicitly enable **Focus Lock app blocking**.
5. Test behavior on supported Android versions and device manufacturers.

## Important limitations
- This is an early Android prototype and has not yet been built or device-tested.
- Android Accessibility permission is powerful and must be clearly disclosed to users. The app uses it only to detect foreground app changes and display the blocking overlay; it does not read screen text or collect accessibility content.
- Users can disable the service from Android Settings. This is not an unbreakable parental-control or kiosk lock.
- App visibility rules and Google Play's policy for broad package visibility (`QUERY_ALL_PACKAGES`) must be reviewed before Play Store distribution.
- iOS is not implemented. It requires Apple's Screen Time APIs and appropriate entitlements/approval.

## Run
After Flutter and Android tooling are installed, run:
```sh
flutter pub get
flutter run
```
