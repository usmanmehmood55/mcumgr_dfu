# Setting up your Flutter app

Bluetooth needs a few lines per platform. Add them for the platforms you build
for, then stop the app and run it again. A hot reload doesn't pick them up.

## Android

In `android/app/src/main/AndroidManifest.xml`, inside `<manifest>` and above
`<application>`:

```xml
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" android:maxSdkVersion="28" />
```

Only Android 11 and older need the location permission to scan.

## iOS

In `ios/Runner/Info.plist`, inside the outer `<dict>`:

```xml
<key>NSBluetoothAlwaysUsageDescription</key>
<string>Bluetooth is used to update the firmware on nearby devices.</string>
```

Say what your app does, because the user sees this text. The iOS Simulator has no
Bluetooth. Test on a real iPhone.

## macOS

Add the same two lines to `macos/Runner/Info.plist`. Then add this to **both**
`macos/Runner/DebugProfile.entitlements` and `macos/Runner/Release.entitlements`:

```xml
<key>com.apple.security.device.bluetooth</key>
<true/>
```

## Web

There are no files to change.

- Use a browser with Web Bluetooth, such as Chrome on desktop or Android.
- Serve the page over HTTPS, or from `localhost`.
- Call `findDevice()` straight from a button press. The browser shows its own
  list, and the user picks the device there.

## Asking the user

Outside the browser, `findDevice()` calls `UniversalBle.requestPermissions()`,
which asks the user for Bluetooth access. If they refuse, they have to allow it in
the system settings.

## Windows and Linux

This package is plain Dart, and `universal_ble` supports both, but the example
hasn't been tried there.
