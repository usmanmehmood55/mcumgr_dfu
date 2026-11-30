# Troubleshooting

## Finding and connecting

| What you see | Likely cause |
| --- | --- |
| `findDevice()` times out | The board isn't advertising, or not with the SMP service UUID. See [firmware.md](firmware.md) |
| Bluetooth is "unsupported" on macOS | The entitlement is missing from one of the two files. See [app_setup.md](app_setup.md) |
| It connects, but `open()` fails | The firmware has no SMP service (`CONFIG_MCUMGR_TRANSPORT_BT`), or it requires pairing |
| The browser's device list doesn't open | `findDevice()` wasn't called from a button press, or the page isn't on HTTPS |

## Uploading

| What you see | Likely cause |
| --- | --- |
| Nothing happens for about 10 seconds | The device is erasing slot 1. `upload()` waits up to 60 seconds for that |
| `reassemblyRequired` | The link carries too little per write. Raise the MTU, or enable reassembly and pass `allowFragmentation: true` |
| Timeouts with `allowFragmentation: true` | The firmware doesn't reassemble. Turn it off |
| `SmpCommandError` with `noMemory` | The SMP buffer is smaller than the packets. Raise `CONFIG_MCUMGR_TRANSPORT_NETBUF_SIZE` |
| `SmpCommandError` with `notSupported` | `CONFIG_MCUMGR_GRP_IMG` or `CONFIG_MCUMGR_GRP_OS` is off |
| The link drops halfway | Reconnect and upload the same image. The device continues from where it stopped if it kept the data |

## Test boot and confirm

| What you see | Likely cause |
| --- | --- |
| The old image runs after the reset | MCUboot refused the new one (wrong key, or made for another board), or it crashed. The serial log may say which |
| The new image runs, then the old one is back | It wasn't confirmed before the next reset |
| Reconnecting takes over a minute | MCUboot is swapping the images. `reconnect()` tries for two minutes |
| Chrome can't reconnect after the reset | Chrome only reconnects to a device it saw recently. Call `findDevice()` from a button again |

## Slow uploads

Check reassembly and packet size first, in [firmware.md](firmware.md). Then check
the connection interval.

macOS accepts intervals of 15 ms or more, with the maximum at least 15 ms above
the minimum, and a supervision timeout from 2 to 6 seconds. Zephyr's defaults for
`CONFIG_MCUMGR_TRANSPORT_BT_CONN_PARAM_CONTROL` are faster than that, and macOS
doesn't grant them. On one nRF52840 board, asking for 15 to 30 ms doubled the upload
speed in Chrome:

```ini
CONFIG_MCUMGR_TRANSPORT_BT_CONN_PARAM_CONTROL=y
CONFIG_MCUMGR_TRANSPORT_BT_CONN_PARAM_CONTROL_MIN_INT=12
CONFIG_MCUMGR_TRANSPORT_BT_CONN_PARAM_CONTROL_MAX_INT=24
CONFIG_MCUMGR_TRANSPORT_BT_CONN_PARAM_CONTROL_TIMEOUT=400
```

## The errors in code

- `McuMgrError`: something went wrong on the way. `kind` says what, and
  `kind.retryAfterReconnect` says whether reconnecting and trying again may help.
- `SmpCommandError`: the device understood the command and refused it. `v1Result`
  names the reason for older-style codes, and `retryable` is true if the device
  was only busy.

```dart
try {
  await upload(client, signedImage, onProgress);
} on McuMgrError catch (error) {
  if (error.kind.retryAfterReconnect) {
    // Connect again, then upload the same image.
  }
} on SmpCommandError catch (error) {
  if (error.retryable) {
    // Wait a moment and try again.
  }
}
```
