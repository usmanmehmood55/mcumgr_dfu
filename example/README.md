# mcumgr_dfu example

This Flutter app updates the firmware on a Zephyr device over Bluetooth LE, using
`mcumgr_dfu` with [universal_ble](https://pub.dev/packages/universal_ble). It
runs on Android, iOS, macOS and Chrome, and works with any device that has the
MCUmgr SMP service, such as Zephyr's `smp_svr` sample. The UI is Material 3
Expressive.

```bash
flutter run -d chrome
```

## The flow

1. Scan and tap a device to connect. In Chrome, pick it in the browser's
   chooser, which lists only devices that advertise the SMP service.
2. Choose a bundled MCUmgr demo image (1.0.0, 1.0.1, or 1.0.2 for the
   nRF52 DK, nRF52840 DK or nRF54L15 DK) or browse for a signed MCUboot `.bin`,
   then send it to slot 1. On a Mac or in Chrome you can also drop the file on
   the window. If slot 1 already holds that image, you can skip the upload.
3. Start the test boot. The app marks the new image for a test boot, resets the
   device and reconnects.
4. If the device is running the image you uploaded, confirm it to keep it. The
   button stays off while the hashes differ. To watch MCUboot go back to the
   previous image, use **Reset without confirming**.

After every connection the app reads the image slots and opens the step the
device is at. A device that is already in a test boot goes straight to Confirm,
where you choose the image to compare it with.

Turn on **SMP reassembly**, under **Upload options**, only if the firmware
enables it (`CONFIG_MCUMGR_TRANSPORT_BT_REASSEMBLY`). Uploads then send larger
requests split over several writes, which is faster.

If the link drops, the app keeps the step and the chosen image. Reconnect and
upload the same image again, and the device resumes from where it stopped.

## Bundled demo firmware

The [Zephyr fixtures](../test_firmware/README.md) provide three signed images
per board. The chooser shows the matching images when it recognizes the board's
advertised name. To refresh the bundle after building one board, copy its signed
outputs and add the chip to each asset name:

```sh
chip=nrf52840   # or nrf52832, nrf54l15
for version in 1.0.0 1.0.1 1.0.2; do
  cp "/tmp/mcumgr-stock-dfu/mcumgr-demo-$version.signed.bin" \
    "assets/firmware/mcumgr-demo-$chip-$version.signed.bin"
done
```

The images' licenses are in [LICENSES.txt](assets/firmware/LICENSES.txt).

## The code

- [lib/quick_start.dart](lib/quick_start.dart) is a minimal, complete update.
  The package README and [example.md](example.md) show it.
- [lib/universal_ble_smp_transport.dart](lib/universal_ble_smp_transport.dart)
  is the `SmpTransport`. Copy it into your own app.
- [lib/mcuboot_image.dart](lib/mcuboot_image.dart) reads the version and hash
  from a signed image. The app uses them to refuse a wrong file before sending it
  and to compare the running hash with the uploaded one.
- [lib/dfu_controller.dart](lib/dfu_controller.dart) runs the update: scanning,
  connecting, each SMP step, and reconnecting after a reset. It works out the
  current step from the device's slots.
- [lib/mac_menu.dart](lib/mac_menu.dart) is the macOS menu bar and its shortcuts.
- [lib/leave_guard.dart](lib/leave_guard.dart) makes the browser ask before a
  tab closes during an upload or a restart.
- [lib/screens/](lib/screens) and [lib/widgets/](lib/widgets) are the UI.
- [icon/](icon) has the app icon's source. Its cloud is from
  [Phosphor Icons](https://phosphoricons.com) (MIT).
- [assets/fonts/](assets/fonts) has Roboto and Roboto Mono (Apache 2.0), cut down
  to Latin characters, for the web.

## What a real app adds

The example trusts whatever device you tap and any valid MCUboot image. A real
app should check the device's identity, and that the image is meant for it,
before updating. The example won't confirm an image unless the hash matches, but
a real app should also check that the device works first. It would also
reconnect and resume on its own after a dropped link.

While it uploads or waits for a reset, the example keeps the screen awake. On
iOS it also declares the `bluetooth-central` background mode. On Android, an app
needs a foreground service to upload in the background.

In Chrome, reconnecting after the reset may fail until you pick the device in
the chooser again. The app offers that when it happens.
