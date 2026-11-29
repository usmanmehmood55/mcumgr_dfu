#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
  echo "Usage: $0 OUTPUT_DIR (run with a Zephyr west workspace and toolchain active)" >&2
  exit 2
fi

fixture=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
mkdir -p "$1"
output=$(cd "$1" && pwd)

build_image() {
  local role=$1 version=$2
  local config="$output/$role.conf"
  printf 'CONFIG_MCUBOOT_IMGTOOL_SIGN_VERSION="%s"\n' "$version" > "$config"
  west build -p always --sysbuild -b nrf52840dk/nrf52840 \
    -d "$output/$role" "$fixture" -- \
    "-DEXTRA_CONF_FILE=$config"
  cp "$output/$role/mcumgr-demo-$version.hex" "$output/"
  cp "$output/$role/test_firmware/zephyr/zephyr.signed.bin" \
    "$output/mcumgr-demo-$version.signed.bin"
}

build_image baseline 1.0.0
build_image candidate 1.0.1
build_image swap 1.0.2
