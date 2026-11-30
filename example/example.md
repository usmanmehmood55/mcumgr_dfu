# A complete firmware update

Install the packages and download the transport first, as the
[README](https://pub.dev/packages/mcumgr_dfu#install) shows. The code below is
[quick_start.dart](https://github.com/usmanmehmood55/mcumgr_dfu/blob/main/example/lib/quick_start.dart).
The same folder has a
[full app](https://github.com/usmanmehmood55/mcumgr_dfu/tree/main/example), which
also runs as a [web demo](https://usmanmehmood55.github.io/mcumgr_dfu/).

## Imports

```dart
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter/services.dart' show rootBundle;
import 'package:mcumgr_dfu/mcumgr_dfu.dart';
import 'package:universal_ble/universal_ble.dart';

import 'universal_ble_smp_transport.dart';
```

## 1. Find the device

Scan for a device that advertises the SMP service. This takes the first one, so
show a list instead if there could be several.

```dart
Future<BleDevice> findDevice() async {
  final filter = ScanFilter(withServices: [UniversalBleSmpTransport.service]);
  // In a browser the user picks the device, so call this from a button press.
  if (kIsWeb) return UniversalBle.requestDevice(scanFilter: filter);

  await UniversalBle.requestPermissions();
  final firstFound = UniversalBle.scanStream.first;
  await UniversalBle.startScan(scanFilter: filter);
  try {
    return await firstFound.timeout(const Duration(seconds: 15));
  } finally {
    await UniversalBle.stopScan();
  }
}
```

## 2. Connect

Every connection needs a new transport and a new client, with a higher
generation than the last.

```dart
int _generation = 0;

Future<McuMgrClient> connect(String deviceId) async {
  await UniversalBle.connect(deviceId, timeout: const Duration(seconds: 15));
  final transport = UniversalBleSmpTransport(deviceId, ++_generation);
  final client = McuMgrClient(transport);
  try {
    await client.open();
    return client;
  } catch (_) {
    await disconnect(client);
    rethrow;
  }
}

Future<void> disconnect(McuMgrClient client) async {
  final transport = client.transport as UniversalBleSmpTransport;
  // The link may already be gone, so ignore errors here.
  await client.close().catchError((_) {});
  await transport.disconnect().catchError((_) {});
  await transport.dispose();
}
```

## 3. Upload

This sends the image to slot 1 while the old firmware keeps running. The hash it
returns identifies the new image in the next steps.

```dart
Future<Uint8List> upload(
  McuMgrClient client,
  Uint8List signedImage,
  void Function(double progress) onProgress,
) async {
  await client.upload(
    signedImage,
    onProgress: onProgress, // 0.0 to 1.0
    cancelled: () => false, // return true to stop the upload
  );
  final images = await client.images();
  final uploaded = images.firstWhere((image) => image['slot'] == 1);
  return uploaded['hash'] as Uint8List;
}
```

## 4. Test boot

Without `test()`, the reset would start the old image again.

```dart
Future<void> testAndReset(McuMgrClient client, Uint8List hash) async {
  await client.test(hash); // boot this image once
  await client.reset();
}
```

## 5. Reconnect

The reset drops the link. Keep trying, because swapping the images can take a
minute or two.

```dart
Future<McuMgrClient> reconnect(String deviceId) async {
  final deadline = DateTime.now().add(const Duration(minutes: 2));
  while (true) {
    await Future<void>.delayed(const Duration(seconds: 3));
    try {
      return await connect(deviceId);
    } catch (_) {
      if (DateTime.now().isAfter(deadline)) rethrow;
    }
  }
}
```

## 6. Confirm

Only confirm if the new image is the one running, and only after checking that
the device works. Otherwise MCUboot goes back to the old image on the next reset.

```dart
Future<bool> confirm(
  McuMgrClient client,
  Uint8List hash,
  Future<bool> Function() deviceWorks,
) async {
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
}
```

## Put it together

```dart
Future<bool> updateFirmware(
  String deviceId,
  Uint8List signedImage, {
  required void Function(double progress) onProgress,
  required Future<bool> Function() deviceWorks,
}) async {
  var client = await connect(deviceId);
  final Uint8List hash;
  try {
    hash = await upload(client, signedImage, onProgress);
    await testAndReset(client, hash);
  } finally {
    await disconnect(client);
  }

  client = await reconnect(deviceId);
  try {
    return await confirm(client, hash, deviceWorks);
  } finally {
    await disconnect(client);
  }
}
```

Call it from a button. Here the image is an asset of the app, listed under
`flutter: assets:` in `pubspec.yaml`. To let the user choose a file, use
[file_picker](https://pub.dev/packages/file_picker).

```dart
Future<void> onUpdatePressed() async {
  final file = await rootBundle.load('assets/zephyr.signed.bin');
  final device = await findDevice();
  final kept = await updateFirmware(
    device.deviceId,
    Uint8List.sublistView(file),
    onProgress: (progress) => print('${(progress * 100).round()}%'),
    deviceWorks: () async {
      // Check your device here: read a characteristic, look at a sensor value.
      return true;
    },
  );
  print(kept ? 'Updated' : 'Back on the old firmware');
}
```
