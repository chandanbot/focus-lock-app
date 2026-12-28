# Focus Lock

Flutter focus timer with an Android-native app restriction prototype.

## Implemented in the development branch
- Dark Flutter dashboard and focus timer controls.
- Reads launchable apps from Android PackageManager.
- Lets the user select installed apps by package name.
- Android AccessibilityService watches foreground-window state and window-list changes.
- A full-screen Focus Lock accessibility overlay appears over selected apps during an active session.
- The overlay provides a **Back to home** action.
- Native session expiry and selected packages are stored in Android SharedPreferences, so the blocking deadline survives the Flutter screen/process being closed.
- When the Flutter app is reopened, it restores the remaining timer and selected-app list from the native session.
- On timer completion, Flutter also clears the native session state.
- The blocking service refreshes its expiry callback while a selected app remains in the foreground.
- Expired sessions clear their saved deadline and selected-package list.
- The service does not erase a saved focus session merely because Android interrupts the accessibility service.

## Android setup still required
1. Install Flutter SDK and Android Studio on a development computer.
2. Generate/complete the local Flutter Android wrapper files with Flutter tooling if they are not present.
3. Run `flutter pub get` and build/run on a physical Android phone.
4. In Android Settings > Accessibility, the user must explicitly enable **Focus Lock app blocking**.
5. Test that a selected app is covered by the blocker, an unselected app remains usable, and the overlay disappears when the timer expires or the session is stopped.
6. Test behavior on supported Android versions and device manufacturers.

## Important limitations
- This is an early Android prototype and has not yet been built or device-tested. The app-blocking code is implemented but must not be treated as verified until it passes physical-device testing.
- Android Accessibility permission is powerful and must be clearly disclosed to users. The app uses it only to detect foreground app changes and display the blocking overlay; it does not read screen text or collect accessibility content.
- Users can disable the service from Android Settings. This is not an unbreakable parental-control or kiosk lock.
- Android package visibility behavior must be tested across supported OS versions and reviewed before Play Store distribution.
- iOS is not implemented. It requires Apple's Screen Time APIs and appropriate entitlements/approval.

## Run
After Flutter and Android tooling are installed, run:
```sh
flutter pub get
flutter run
```
