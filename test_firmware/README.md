# Stock Zephyr BLE DFU fixture

This is a standalone Zephyr application for three Nordic development kits. Its
[C entry point](src/main.c) starts BLE advertising with the
[advertising code](src/bluetooth.c) from Zephyr's Apache-2.0 `smp_svr` sample.
The standard SMP handlers and MCUboot come from the SDK. The example app can use
this fixture directly because it only needs the standard MCUmgr SMP service.

Each board has three signed images (1.0.0, 1.0.1 and 1.0.2). All three
versions of a board advertise with the same name so the app can reconnect after
reboot.

| Board | Zephyr target | BLE name | HIL selector |
| --- | --- | --- | --- |
| nRF52 DK (nRF52832) | `nrf52dk/nrf52832` | MCUmgr nRF52832 | `nrf52832` |
| nRF52840 DK | `nrf52840dk/nrf52840` | MCUmgr nRF52840 | `nrf52840` |
| nRF54L15 DK | `nrf54l15dk/nrf54l15/cpuapp` | MCUmgr nRF54L15 | `nrf54l15` |

## Build

Activate a Zephyr toolchain and run the helper from its west workspace
(tested with Nordic nRF Connect SDK 3.4.2).

```sh
/path/to/mcumgr_dfu/test_firmware/build.sh /tmp/mcumgr-stock-dfu nrf52840dk/nrf52840
```

Use a separate output directory per target. Omitting the target builds for the
nRF52840 DK. Use a dedicated DK. Flash the baseline sysbuild, which installs MCUboot and
the 1.0.0 application. If several DKs are attached, specify the fixture probe
serial with `--dev-id`.

```sh
west flash -d /tmp/mcumgr-stock-dfu/baseline --dev-id YOUR_FIXTURE_PROBE_SERIAL
```

Each sysbuild merges MCUboot and the signed application into `merged.hex`. For
each build, the helper copies a versioned combined HEX and a signed BLE update
binary into the output directory.

| Build directory | Combined HEX for a probe | Signed binary for BLE |
| --- | --- | --- |
| `baseline/` | `mcumgr-demo-1.0.0.hex` | `mcumgr-demo-1.0.0.signed.bin` |
| `candidate/` | `mcumgr-demo-1.0.1.hex` | `mcumgr-demo-1.0.1.signed.bin` |
| `swap/` | `mcumgr-demo-1.0.2.hex` | `mcumgr-demo-1.0.2.signed.bin` |

MCUboot uses two physical slots, so the third build lets you replace the
inactive image and swap again. Keep this firmware on the bench, because it uses
the SDK's sample signing key and exposes unauthenticated BLE management
commands.

## Serial output

Open the DK's application UART at 115200 baud in an ANSI-capable terminal.
Application logs use green for info, yellow for warnings, and red for errors.
Each boot logs `Starting MCUmgr demo (version: …)` with the version the image
was signed with. Zephyr's MCUmgr callbacks log when an upload starts, completes,
or stops. They don't change how updates work.

## Verify in the MCUmgr DFU example

1. Connect to the board’s BLE name and check that 1.0.0 is active.
2. Select the signed 1.0.1 binary and upload it. The fixture supports SMP
   reassembly, so you can also test with **SMP reassembly** on.
3. Test boot and reconnect. Check that 1.0.1 is active and unconfirmed.
4. Choose **Reset without confirming** and check that it rolls back to 1.0.0.
5. Upload and test boot 1.0.1 again, then confirm it. Reset once more and
   check that 1.0.1 is still active and confirmed.
6. Upload 1.0.2. Check that 1.0.1 is still active and that 1.0.2 is in the
   inactive slot. Test boot 1.0.2 and reset without confirming. MCUboot should
   return to 1.0.1. To test persistence, upload and test boot 1.0.2 again,
   confirm it, and check that it stays active after another reset.

The example includes all nine images and shows the three matching versions
when it recognizes the connected fixture. See the [HIL guide](../hil/README.md)
for automated macOS verification.
