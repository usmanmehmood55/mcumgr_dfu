# MCUmgr DFU hardware tests

The Flutter runner tests the public `mcumgr_dfu` API through
`universal_ble` against a physical DK. It is an opt-in bench tool.

On Windows, generate the local runner from the `hil` directory with
`flutter create --platforms=windows --empty .`. Run the same
`integration_test/ota_test.dart` with `flutter test -d windows` and the
Dart defines in `run_macos.sh`. Capture the application UART separately
for reset evidence. The `example` directory uses the same generation command.

## Stock Zephyr fixtures

Build and flash the baseline using the [fixture instructions](../test_firmware/README.md).
Use one advertising board per fixture name. The runner selects the matching BLE
advertisement and checks the active baseline's MCUboot hash before uploading.
Use the application UART for independent reset evidence. On this bench, the
nRF52 DK and nRF52840 DK consoles are on VCOM 0, and the nRF54L15 DK console
is on VCOM 1.

From the repository root, for example:

```sh
board=nrf52840
images=/tmp/mcumgr-stock-dfu
python3 test_firmware/image_manifest.py "$board" "$images/mcumgr-demo-1.0.1.signed.bin" > "$images/candidate.json"
python3 test_firmware/image_manifest.py "$board" "$images/mcumgr-demo-1.0.0.signed.bin" > "$images/baseline.json"
baseline=$(python3 -c 'import json, sys; print(json.load(sys.stdin)["image"]["image_hash"])' < "$images/baseline.json")
hil/run_macos.sh "$board" - "$images/candidate.json" "$baseline" /dev/cu.usbmodemSERIAL /tmp/mcumgr-report
```

The same command accepts `nrf52832` or `nrf54l15` with that board's build output
and UART. The interrupted-upload case checks that the first acknowledgement
after reconnect matches the offset where the upload stopped. The suite leaves
1.0.1 installed and confirmed. To test 1.0.2 as a
second update, generate a manifest for it, use the 1.0.1 image hash as the
baseline, and pass `success` as the final argument with a fresh report directory.

## Provisioned nRF52840 DK setup

Prepare one correctly provisioned nRF52840 DK per side with the confirmed
baseline. Build a signed, patch-bumped candidate with the firmware repository’s
`tests/hil/fixtures/build_ota_candidate.py` tool. Capture the baseline MCUboot
image hash with the firmware repository's `tests/hil/support/ota_image.py`
helper or a trusted image-state read. Close any other BLE and UART clients.

You need macOS with Xcode, Flutter, Bluetooth permission for the runner, and
Python with `pyserial`. The workspace dependency override uses the sibling
`universal_ble` checkout. Run one side at a time.

```sh
./run_macos.sh left FACTORY_ID /path/to/candidate.json BASELINE_HASH \
  /dev/cu.usbmodemSERIAL /path/to/left-report
```

If needed, set `HIL_PYTHON` to a Python binary that has `pyserial`. Grant
Bluetooth access when macOS prompts. The optional final argument selects
`corrupt`, `interrupted`, `fragmented_echo`, `fragment_failure`, `rollback`, or
`success`, and `transport` runs both fragmentation cases together. When a full
run succeeds, the candidate stays installed and confirmed, so restore the
baseline before repeating it.

The rollback and success scenarios can reconnect during the first 15 minutes of
an upload. Recovery stops after three consecutive link losses without new
acknowledged bytes. Each reconnect verifies the DUT identity and the confirmed
baseline, then retries the same signed image. The first acknowledgement shows
whether the DUT kept the upload or restarted it.

Keep the logs and `result.json`. The runner matches each requested reset to a
remote BLE disconnect and to a boot epoch from the independent UART log. The
event log contains image hashes, versions, confirmation flags, and acknowledged
offsets. A transport timeout during corruption does not prove that the image was
rejected.

## DK relay comparison

If the host BLE link fails, flash the OTA peer firmware to one nRF52840 DK and
run the Dart client against the other. The peer exchanges raw SMP frames over its own
BLE link. A passing relay run verifies the Dart update lifecycle and the DUT's
boot behavior. It doesn't test the macOS Bluetooth link.

```sh
./run_relay.sh FIRMWARE_ROOT PEER_UART DUT_SIDE DUT_ID PEER_ID \
  CANDIDATE_JSON BASELINE_HASH DUT_UART REPORT_DIR
```

Using SMP requests sized to a single write, the relay runner checks corrupt-image
refusal, interrupted upload recovery, test activation, rollback, probation,
confirmation, and persistence. Set `HIL_RELAY_CASE=corrupt` to run just the
corruption case, or `HIL_RELAY_CASE=valid` for interruption, rollback, and
confirmation.

## Chrome Web Bluetooth

`chrome/` is a Flutter web harness for the update lifecycle over Web Bluetooth.
It supports the three stock fixtures and provisioned nRF52840 DKs.
From `hil/`, build it and serve it with the candidate:

```sh
(cd chrome && flutter build web --release --no-web-resources-cdn)
python3 tool/serve_harness.py 8767 /path/to/report/events.jsonl /path/to/candidate.json
```

For a stock fixture, open
`http://127.0.0.1:8767/?case=probe,upload,rollback,success&side=nrf52840&baseline=BASELINE_HASH`
in Chrome and click **Start / pick device**. Use the board's selector and baseline
MCUboot hash from the stock fixture setup above. For a provisioned nRF52840 DK,
pass `side=left&factory=FACTORY_ID` or `side=right&factory=FACTORY_ID`. Run
`case=reconnect` separately to test automatic reconnect after three minutes
of idle time. That case fails if Chrome needs another chooser selection.

The events file uses the same schema as the macOS runner. To corroborate
reboots, capture the application UART to `uart.log` in the report directory
and run `python3 collect_evidence.py REPORT_DIR BOARD 0` after the browser logs
`done` with `status: pass`. `probe` uploads 32 KB for each combination of
`write` sizes and `pipeline` depths, then cancels with the active image intact.

Writes default to 180 bytes. Chrome rejects overlapping GATT writes, so keep
`pipeline=1` outside probes. When Chrome cannot reconnect after a reboot or link
loss, the page logs `pick_required`. Click the button again to re-select the DK.
