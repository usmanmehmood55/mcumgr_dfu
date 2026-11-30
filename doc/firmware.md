# What your firmware needs

Your device has to run Zephyr with MCUboot and accept MCUmgr commands over
Bluetooth LE. The options here are from nRF Connect SDK 3.4.2 (Zephyr 4.4), and
their names can differ in other versions.

## Start from a working build

Either of these works with this package as it is:

- [test_firmware](https://github.com/usmanmehmood55/mcumgr_dfu/tree/main/test_firmware)
  in this repository, for the nRF52 DK (nRF52832), nRF52840 DK, and nRF54L15 DK.
  The example bundles signed images for all three.
- Zephyr's `smp_svr` sample, with its Bluetooth configuration:

  ```sh
  west build --sysbuild -b nrf52840dk/nrf52840 \
    zephyr/samples/subsys/mgmt/mcumgr/smp_svr -- -DEXTRA_CONF_FILE=bt.conf
  ```

  In older Zephyr versions the file is called `overlay-bt.conf`.

## Add it to your own firmware

In `sysbuild.conf`:

```ini
SB_CONFIG_BOOTLOADER_MCUBOOT=y
```

In `prj.conf`:

```ini
# Bluetooth
CONFIG_BT=y
CONFIG_BT_PERIPHERAL=y

# MCUboot and the MCUmgr commands this package uses
CONFIG_BOOTLOADER_MCUBOOT=y
CONFIG_FLASH=y
CONFIG_FLASH_MAP=y
CONFIG_STREAM_FLASH=y
CONFIG_IMG_MANAGER=y
CONFIG_NET_BUF=y
CONFIG_ZCBOR=y
CONFIG_CRC=y
CONFIG_MCUMGR=y
CONFIG_MCUMGR_GRP_IMG=y
CONFIG_MCUMGR_GRP_OS=y
CONFIG_MCUMGR_TRANSPORT_BT=y
```

Advertise the SMP service UUID, `8d53dc1d-1db7-4cd3-868b-8a527460aa84`, so the
app can find your device. [bluetooth.c](https://github.com/usmanmehmood55/mcumgr_dfu/blob/main/test_firmware/src/bluetooth.c)
shows how. If you use another way to find it, change the scan filter in the app.

## Faster uploads

Larger packets and SMP reassembly speed up uploads:

```ini
CONFIG_BT_L2CAP_TX_MTU=498
CONFIG_BT_BUF_ACL_RX_SIZE=502
CONFIG_BT_BUF_ACL_TX_SIZE=502
CONFIG_BT_CTLR_DATA_LENGTH_MAX=251

CONFIG_MCUMGR_TRANSPORT_BT_REASSEMBLY=y
CONFIG_MCUMGR_TRANSPORT_NETBUF_SIZE=2475
CONFIG_MCUMGR_GRP_OS_MCUMGR_PARAMS=y
CONFIG_MCUMGR_TRANSPORT_WORKQUEUE_STACK_SIZE=4608
```

`CONFIG_MCUMGR_TRANSPORT_NETBUF_SIZE` is 384 by default. If you raise the MTU,
raise it to at least the MTU too, even without reassembly.

Then pass `allowFragmentation: true` to `upload()`. The package cannot detect
reassembly. Leave it off (the default) for firmware that doesn't have it.

On an nRF52840 DK with this configuration, an iPhone 16 uploaded at about
20 KB/s.

## Which file to send

Send the signed image, `build/<your app>/zephyr/zephyr.signed.bin`. These look
similar but won't do:

| File | Problem |
| --- | --- |
| `zephyr.bin` | Not signed. MCUboot refuses it |
| `zephyr.signed.hex` | For a debug probe |
| `merged.hex` | Contains MCUboot too, for a debug probe |
| `zephyr.signed.confirmed.bin` | Already confirmed. It skips the test boot |

## Before you ship

- Sign with your own key. MCUboot's default keys are public, and anyone can use
  them to sign firmware your device accepts. Set
  `SB_CONFIG_BOOT_SIGNATURE_KEY_FILE` to the path of your own.
- Restrict who can send commands. Without `CONFIG_BT_SMP`, the SMP service is
  open to anyone in range. With it, Zephyr requires an authenticated pairing by
  default. `CONFIG_MCUMGR_TRANSPORT_BT_PERM_RW_ENCRYPT=y` asks for encryption
  only. (That SMP is Bluetooth's Security Manager Protocol.)
- Use one of MCUboot's swap modes. It can't roll back in overwrite-only mode.

## Glossary

| Word | Meaning |
| --- | --- |
| Slot 0, slot 1 | The running image, and where a new one is uploaded |
| Pending | Marked to boot once, as a test, on the next reset |
| Confirmed | Kept after every reset |
| Rollback | MCUboot going back to the old image, because the new one wasn't confirmed |
| SMP | Simple Management Protocol, the messages MCUmgr uses |
