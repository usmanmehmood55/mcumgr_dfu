#!/usr/bin/env bash
set -euo pipefail

if [[ $# < 1 || $# > 2 ]]; then
  echo "Usage: $0 OUTPUT_DIR [BOARD] (run with a Zephyr west workspace and toolchain active)" >&2
  exit 2
fi

fixture=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
mkdir -p "$1"
output=$(cd "$1" && pwd)
board=${2:-nrf52840dk/nrf52840}
case "$board" in
  nrf52dk/nrf52832) chip=nRF52832 ;;
  nrf52840dk/nrf52840) chip=nRF52840 ;;
  nrf54l15dk/nrf54l15/cpuapp) chip=nRF54L15 ;;
  *) echo "Unsupported fixture board: $board" >&2; exit 2 ;;
esac

build_image() {
  local role=$1 version=$2
  local config="$output/$role.conf"
  printf 'CONFIG_MCUBOOT_IMGTOOL_SIGN_VERSION="%s"\nCONFIG_BT_DEVICE_NAME="MCUmgr %s"\n' \
    "$version" "$chip" > "$config"
  west build -p always --sysbuild -b "$board" \
    -d "$output/$role" "$fixture" -- \
    "-DEXTRA_CONF_FILE=$config"
  cp "$output/$role/mcumgr-demo-$version.hex" "$output/"
  cp "$output/$role/test_firmware/zephyr/zephyr.signed.bin" \
    "$output/mcumgr-demo-$version.signed.bin"
}

build_image baseline 1.0.0
build_image candidate 1.0.1
build_image swap 1.0.2
