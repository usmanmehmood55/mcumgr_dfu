## 0.1.0-dev.9

- Bundle signed demo images for the nRF52832, nRF52840 and nRF54L15 DKs.
- Example: show bundled firmware choices as radio options, keep SMP reassembly
  visible before upload, and highlight the running image and active slot.
- Run the stock-fixture hardware suite on native Windows and document Windows
  testing.

The library API and behavior are unchanged from 0.1.0-dev.8.

## 0.1.0-dev.8

- Rewrite the README around a complete update in short blocks, and move the
  details to `doc/`: firmware, app setup, troubleshooting and other Bluetooth
  libraries.
- Example: add `quick_start.dart`, a minimal, complete update.

The library is unchanged from 0.1.0-dev.7.

## 0.1.0-dev.7

- Example: shorter transitions that can be interrupted and follow the reading
  direction, and a pulse when the firmware is confirmed.
- Example: in Chrome, show when the browser's chooser is open, and report its
  failures. The menu icon follows the platform.

The library is unchanged from 0.1.0-dev.6.

## 0.1.0-dev.6

- Example: lay out wide windows as one group, keep the slots panel current during
  uploads and restarts, and ask before closing a browser tab that is working.
  Accept dropped `.bin` files on macOS and in Chrome, and offer to skip the upload
  when slot 1 already holds the chosen image.
- Example: in Chrome, list only devices that advertise the SMP service.
- Link a [web demo](https://usmanmehmood55.github.io/mcumgr_dfu/) of the example
  from the README.

The library is unchanged from 0.1.0-dev.5.

## 0.1.0-dev.5

- Add a Flutter example app for Android, iOS, macOS and Chrome, with a
  `universal_ble` `SmpTransport` to copy. It connects, uploads, test-boots and
  resets by hand, and confirms an image only if its hash matches the upload.
- Bundle signed demo images for the nRF52840 DK with the example. The repository
  has the Zephyr firmware they are built from, in `test_firmware`.

The library is unchanged from 0.1.0-dev.4.

## 0.1.0-dev.4

- Every failure other than a device rejection throws
  `McuMgrError`, and its `kind` names that one failure: for example
  `disconnected`, `responseTimeout`, `uploadHashMismatch`, `uploadStalled` or
  `testNotApplied`. Each kind has a `description`, and
  `retryAfterReconnect` says whether reconnecting and repeating may succeed.
  `detail` adds what varies (such as the stalled offset) and `cause` carries the
  transport's own error. They replace the `StateError`, `TimeoutException`,
  `FormatException` and `UnsupportedError` thrown before. A transport write
  error becomes `writeFailed`, or `disconnected` when the link dropped. Misuse
  (opening twice, overlapping requests) still throws `StateError`, and
  `SmpCbor` still throws `FormatException`.
- `test()` verifies the device reports the image as pending, and
  `confirm()` that it reports it as confirmed. They throw `testNotApplied` and
  `confirmNotApplied` otherwise. They use the image list MCUboot returns, or
  read it back when a peer omits it.
- `SmpCommandError.code` is an `int` (-1 when the device sent no
  number) and `group` an `int?`. `v1Result` decodes SMP v1 codes into the new
  `SmpV1Result` enum, and `retryable` is true for `busy` and `timeout`.
- Add `webBluetoothWriteSize` (180), the write size measured to work over Web
  Bluetooth, which cannot report the MTU.

## 0.1.0-dev.3

- Limit upload request fragmentation on small-write transports to reduce SMP
  command timeouts on slower links.
- `upload()` now defaults `allowFragmentation` to `false`, as the
  README describes. Pass `true` for targets that support SMP reassembly.
- Device rejections throw the public `SmpCommandError` (with
  `code` and `group`) instead of a `StateError`.
- `reset()` no longer reports success when the link drops before the whole
  reset command was written.
- `SmpCbor.encode` encodes integers of 2^32 and above instead of corrupting them.
- Malformed image-state and response maps raise `FormatException`.
- Images shorter than 32 bytes can be uploaded.
- Use `package:lints` instead of `flutter_lints`.
- `upload()` accepts `requestTimeout` (default 15 s) and `firstRequestTimeout`
  (default 60 s). A request at offset 0 can wait for the device to erase the
  secondary slot; an nRF52840 took about 10 s.

## 0.1.0-dev.2

- Add maintainer contact details to the README.

## 0.1.0-dev.1

- Add a transport-independent Dart SMP client.
- Support image-state commands, signed image uploads with acknowledged progress,
  test boot, reset, and confirmation.
