# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

The design language is Material 3 Expressive on every target the app builds for (Android, iOS, macOS and Chrome). The user chose this; it is not adapted per OS.

## Users

Dart, Flutter and firmware developers evaluating `mcumgr_dfu` against their own Zephyr board. They run the example while reading its source, to see that the package can update their device and how to wire it into their own app.

## Product Purpose

The example app for the `mcumgr_dfu` package. It walks one developer through one firmware update of one device over Bluetooth LE: connect, read the image slots, upload a signed MCUboot image, mark it for a test boot, reset, reconnect and confirm. Success is the device reconnecting while it runs the uploaded image, and the developer confirming it.

## Positioning

It shows the real MCUboot cycle with nothing hidden: every SMP step is a step the developer takes and sees, including the test boot that rolls back unless confirmed. The transport file is meant to be copied into the developer's own app.

## Operating Context

- Developers sit at a desk with a development kit on USB, usually with a serial console and the source open beside the app.
- They build the signed image themselves (for example Zephyr's `smp_svr` sample) and choose the `.bin` file from disk.
- Uploads take from about 30 seconds (Android) to several minutes (Chrome and macOS at about 2 KB/s), and the first request can wait about 10 seconds while the device erases the slot.
- The device drops the link on every reset. In Chrome, reconnecting after a reset may need the device picked again.

## Capabilities and Constraints

- One device and one update at a time. No device history, remembered files or diagnostics.
- SMP reassembly is a per-device firmware option the developer must know; the app cannot detect it.
- Upload progress only advances when the device acknowledges bytes. Uploading the same image again after a dropped link resumes.
- Errors arrive as `McuMgrError` (with a kind and whether reconnecting may help) or `SmpCommandError` (the device rejected a command).
- The app must stay readable as example code: one transport file and a small amount of UI code.

## Product Principles

- Each MCUboot step is visible and taken on purpose; nothing is confirmed automatically.
- Show the device's actual state (slots, hashes, flags) rather than the app's assumptions.
- Errors say what happened and what to do next.
- Keep the code something a developer can read in one sitting.
