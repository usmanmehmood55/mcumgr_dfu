# MCUmgr DFU

Update the firmware of a Zephyr device over Bluetooth LE, from a Flutter app.
`mcumgr_dfu` is a Dart client for MCUmgr, for devices that use the MCUboot
bootloader.

<p>
  <img src="https://raw.githubusercontent.com/usmanmehmood55/mcumgr_dfu/main/doc/screenshots/upload.png" width="32%" alt="Uploading 1.0.1: 75 percent at 20.6 KB/s">
  <img src="https://raw.githubusercontent.com/usmanmehmood55/mcumgr_dfu/main/doc/screenshots/confirm.png" width="32%" alt="Keep 1.0.1? The running image matches the uploaded one">
  <img src="https://raw.githubusercontent.com/usmanmehmood55/mcumgr_dfu/main/doc/screenshots/slots.png" width="32%" alt="Slot 0 runs 1.0.1, confirmed; slot 1 holds 1.0.0">
</p>

This is the [example app](example). You can try it in Chrome as a
[web demo](https://usmanmehmood55.github.io/mcumgr_dfu/).

The example app uses [universal_ble](https://pub.dev/packages/universal_ble) as
the SMP transport layer. I use the same library for development and testing.

## How an update works

1. Upload the signed image to slot 1 while the current firmware runs.
2. Mark the image for a test boot and reset. MCUboot swaps the slots and boots the new image.
3. Reconnect and verify that the new image is running and the device works.
4. Confirm the image to keep it. An unconfirmed test image rolls back on the next reset.

## Before you start

- [Set up your firmware](doc/firmware.md): the configuration to copy, and which
  file to send.
- [Set up your app](doc/app_setup.md): the Bluetooth permissions to paste for each
  platform.

## Install

```sh
flutter pub add mcumgr_dfu universal_ble
```

Then download the transport, the file that connects the two packages, into your
`lib` folder:

```sh
curl -o lib/universal_ble_smp_transport.dart https://raw.githubusercontent.com/usmanmehmood55/mcumgr_dfu/main/example/lib/universal_ble_smp_transport.dart
```

Or [copy it by hand](example/lib/universal_ble_smp_transport.dart). You can also
[use another Bluetooth library](doc/custom_transport.md).

## Update from Flutter

These snippets show the DFU calls in order. The complete walkthrough includes
the imports, Bluetooth helpers, cleanup, and a button handler you can use in
your app. [Complete walkthrough](example/example.md) · [Dart source](example/lib/quick_start.dart)

### Select the device and connect

Scan for the SMP service and let the user pick the intended device if several
are nearby. On native platforms, request Bluetooth permissions before scanning.
On the web, open the browser's device chooser directly from a button press.

After `UniversalBle.connect(deviceId)`, create a `UniversalBleSmpTransport` for
that connection and pass it to `McuMgrClient(transport)`. Call
`await client.open()` before sending SMP commands.

### Upload and test boot

Pass the bytes of the signed MCUboot `.bin` for that board. To bundle the file
with a Flutter app, list it under `flutter.assets` in `pubspec.yaml`, load it
with `rootBundle.load()`, and pass the bytes using `Uint8List.sublistView()`.
To let the user choose the file, use [file_picker](https://pub.dev/packages/file_picker).

The upload helper returns the hash reported for slot 1. Keep that hash across
the reboot so you can verify which image actually starts.

```dart
await client.upload(
  signedImage,
  onProgress: onProgress, // 0.0 to 1.0
  cancelled: () => false, // return true to stop the upload
);
final images = await client.images();
final uploaded = images.firstWhere((image) => image['slot'] == 1);
return uploaded['hash'] as Uint8List;
```

Pass the returned `hash` to `test()` to mark the image for one boot, then
reset the device.

```dart
await client.test(hash); // boot this image once
await client.reset();
```

### Reconnect, verify, and confirm

The reset drops the BLE link. Close and dispose of the old session, then retry
connecting to the same device while MCUboot swaps the slots. The complete
example retries every three seconds for up to about two minutes. Open a fresh
client and transport with a higher connection generation. Chrome may ask the
user to pick the device again.

Read the active slot and compare its hash with the one from the upload.
Provide a `deviceWorks` callback that checks something specific to your device,
such as a characteristic read or a sensor value. The confirmation helper
returns whether the new image was kept.

```dart
final images = await client.images();
final running = images.firstWhere((image) => image['active'] == true);
final isNewImage = listEquals(running['hash'] as Uint8List, hash);
if (!isNewImage) return false; // MCUboot went back to the old image

if (!await deviceWorks()) {
  await client.reset(); // not confirmed, so the old image comes back
  return false;
}
await client.confirm(hash); // keep the new image
return true;
```

## What your app still has to do

- Pick the right device, and send it an image made for it.
- Check that the device works, in `deviceWorks`.
- Upload again if the link drops. The device continues where it stopped, if it
  kept the data.
- [Handle errors](doc/troubleshooting.md), and slow uploads.

## More

[Example app](example) · [Hardware tests](hil/README.md)

Made by Usman Mehmood · [usman-embedded.com](https://usman-embedded.com) ·
[usmanmehmood55@gmail.com](mailto:usmanmehmood55@gmail.com)
