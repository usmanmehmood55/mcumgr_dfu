# Goals

`mcumgr_dfu` updates firmware over the air, and nothing else. It should do that
flawlessly on every platform, and every claim should be backed by tests on real
hardware.

This file is the shared plan for people and coding agents. Change it when a
decision changes, and tick off work as it lands.

## Scope

In scope: anything that makes an update safer, clearer or possible on more
devices.

Out of scope: the rest of MCUmgr. That includes the file system, settings, shell
and statistics groups, task and memory statistics, date and time, and core dumps.
Other packages, such as `mcumgr_dart` and `mcumgr_flutter`, cover more of it. Apps
can still send any command through `request()`.

Proof comes before features. A feature isn't done on a platform until it has
passed there on hardware.

## What flawless means

Every platform passes this list for every release:

1. A full update, and the image survives another reset.
2. Rollback when the image is not confirmed.
3. Corrupt, wrong-key and oversized images are refused, and the old firmware keeps
   running.
4. An upload interrupted at 10%, 50% and 99% resumes.
5. The link drops during `test()`, `reset()` and `confirm()`.
6. Power is cut during the upload and during the swap.
7. The app is killed mid-upload and reopened. On phones, the screen locks or the
   app goes to the background.
8. Bluetooth is turned off and on again.
9. Small and large MTU, with and without SMP reassembly.
10. Ten full updates in a row without a failure.

After any failure the board still boots a working image, and the app knows which
one.

## Evidence so far

The earlier nRF52840 DK results are from 2026-11-30 (`hil/results`). Windows
results were added on 2026-12-01.

| Platform | Full update | Rollback | Corrupt image | Interrupted upload |
| --- | --- | --- | --- | --- |
| macOS | Passed once, resuming an upload. A full one failed when the link dropped | No | No | Unplanned link losses only |
| Android | Passed once (OnePlus 6, Android 13) | No | No | No |
| Chrome on macOS | Passed once, after picking the device again | No | No | No |
| iOS | Manual runs only | No | No | No |
| Chrome on Windows | Tested over Web Bluetooth. Case results unrecorded | Unrecorded | Unrecorded | Unrecorded |
| Native Windows | Passed on nRF52 DK (nRF52832), including persistence after reset | Passed | Passed | Passed at 36,664 bytes (about 26%) |
| Linux | No | No | No | No |

- The four cases passed on both boards over a DK relay. That tests the client and
  the firmware, but no phone's or computer's own Bluetooth.
- The earlier nRF52840 DK results predate the change to `lib/` in 0.1.0-dev.4.
  The relay uses provisioned hardware and private firmware.
- Native Windows passed all six stock-fixture HIL cases on 2026-12-01, including
  fragmented SMP echo and recovery from an injected fragment-write failure.
  COM4 logs corroborated all six expected reboots and MCUboot's corrupt-image
  rejection.
- Chrome on Windows was reported as tested. The case breakdown and run logs
  are unrecorded here.

## Bench hardware

As of 2026-11-30:

- Boards: nRF52840 DKs, an nRF52 DK (nRF52832) and an nRF54L DK.
- Computers: a Mac and a Windows laptop with Bluetooth LE. No Linux machine yet.
- Phones and tablets: an iPhone, a OnePlus 6 (Android 13) and an Android 10
  tablet.

Hardware tests have used the nRF52840 DKs, nRF52 DK, nRF54L15 DK, Mac,
Windows laptop, iPhone and OnePlus 6.

## Plan

### 1. One portable test suite

- [x] Run the six existing macOS HIL cases against the public `test_firmware`
      fixture.
- [ ] Share one Dart suite across Android, iOS, macOS, Windows, Linux and Chrome.
- [ ] Cover the ten points above.

### 2. An automated bench

- [ ] Reset and power the board, and read its serial log, through the DK's debug
      probe. Points 5 and 6 then need no hands.
- [ ] Keep the one click Chrome needs to pick a device.

### 3. Published results

- [ ] Generate a table per run: platform, OS, device, package version, date and
      pass count.
- [ ] Commit the summaries.
- [ ] Show the table in the README once the maintainer decides the testing is enough.
      Until then the README promises nothing about platforms or reliability.

### 4. Platforms, in this order

- [ ] macOS and Android
- [ ] iOS
- [ ] Chrome
- [x] Run the six stock-fixture HIL cases on native Windows.
- [x] Test Chrome Web Bluetooth on Windows.
- [ ] Linux, once there is a machine for it

### 5. More hardware

- [x] Build `test_firmware` for the nRF52 DK, nRF52840 DK and nRF54L15 DK.
      The example bundles signed 1.0.0, 1.0.1 and 1.0.2 images for each.
- [x] Verify the nRF52 DK (nRF52832) on hardware with the stock macOS suite.
      The fixture with SMP reassembly uses 47,816 bytes of its 64 KiB RAM in
      the nRF Connect SDK 3.4.2 build.
- [x] Verify the nRF54L15 DK on hardware with the stock macOS suite.
- [ ] The Android 10 tablet. Android 11 and older ask for location permission to scan,
      so it covers a path the OnePlus 6 can't.
- [ ] More phones.

### 6. Features that serve the goal

- [ ] MCUboot image parsing in the package. It reads the version and hash, so an app
      can refuse a wrong file, skip an image that is already running and spot a
      downgrade. Move it from `example/lib/mcuboot_image.dart`.
- [ ] Paired devices. With Bluetooth security on, Zephyr requires authenticated
      pairing by default. Needs a `test_firmware` build with security, and tests for
      a first pairing, a paired update, and a bond lost on either side.
- [ ] `updateFirmware()` in the package. It reconnects, resumes, checks the hash and
      waits for the app to confirm. Today every app rebuilds this.
      `example/lib/quick_start.dart` and `example/lib/dfu_controller.dart` are the
      starting points.
- [ ] Bootloader info, and a flow that follows the mode. Overwrite-only can't roll
      back, and direct-XIP needs a build for the slot it uploads to.
- [ ] Refused resets. Report them clearly, and make `force` opt-in.
- [ ] An update that is already pending. Offer to resume, reset or erase.
- [ ] Erase slot 1.
- [ ] Slot info, to refuse an oversized image before uploading.
- [ ] The upgrade-only flag.
- [ ] Device info, to check for the right device.
- [ ] Typed images instead of maps.
- [ ] SMP v2, for clearer errors.
- [ ] Several images, once there is a board to test them on. Slot info reports which
      image number to upload to.

### 7. Later, if someone needs them

- [ ] nRF Connect's `dfu_application.zip`, mainly for several images.
- [ ] Single-slot devices, which reboot into a firmware loader with
      `reset(boot_mode: 1)`, update there and come back. They have no rollback. The
      nRF52832 or nRF54L DK could be the test board.
- [ ] Erase storage, for settings the new firmware can't read. Opt-in, because it
      destroys user data. It is a Zephyr-specific command.

## Decided against

- Overlapping upload requests. Chrome rejects overlapping GATT writes, and the link
  is the limit on macOS.
- Serial and UDP transports, for now.
- Confirming without a test boot. It makes an image permanent before it has run.
- Echo. Listing images checks the connection and says more.
