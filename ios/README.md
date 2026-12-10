# iOS setup

The iOS bundle identifier is `com.blueenergy.blue_energy` and the minimum iOS
version is 15.0. Open `Runner.xcworkspace` on a Mac after running `flutter pub
get` and `pod install`.

## Firebase Cloud Messaging

1. Register an iOS app with bundle identifier `com.blueenergy.blue_energy` in
   Firebase project `blu-energy-f8838`.
2. Download its `GoogleService-Info.plist` and add it to the Runner target in
   `Runner.xcworkspace`.
3. In Firebase Project Settings > Cloud Messaging, upload the Apple Push
   Notification authentication key (`.p8`) and enter its Key ID and Apple Team
   ID. Keep the private `.p8` key out of the app repository.
4. In Xcode, choose the Apple Developer team for Runner and ensure its App ID
   has Push Notifications enabled. The project includes the push entitlement
   and remote notification/background fetch modes.
5. Test push delivery on a physical iPhone after granting notification
   permission. iOS Simulator does not provide a valid APNs device registration
   for this setup.

## Other native permissions

The camera usage description is present for bottle QR scanning. The app does not
request device location; its OpenStreetMap screens use configured map data.
