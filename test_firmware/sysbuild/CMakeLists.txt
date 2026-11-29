# SPDX-License-Identifier: Apache-2.0
cmake_minimum_required(VERSION 3.20.0)
find_package(Sysbuild REQUIRED HINTS $ENV{ZEPHYR_BASE})
project(sysbuild LANGUAGES)

sysbuild_get(demo_sign_version IMAGE ${DEFAULT_IMAGE}
  VAR CONFIG_MCUBOOT_IMGTOOL_SIGN_VERSION KCONFIG)
string(REGEX REPLACE "\\+0$" "" demo_version "${demo_sign_version}")
set(merged_hex "${CMAKE_BINARY_DIR}/merged.hex")
set(versioned_hex "${CMAKE_BINARY_DIR}/mcumgr-demo-${demo_version}.hex")

add_custom_target(demo_merged_hex ALL
  COMMAND "${PYTHON_EXECUTABLE}" "${ZEPHYR_BASE}/scripts/build/mergehex.py"
    --overlap error -o "${merged_hex}"
    "${CMAKE_BINARY_DIR}/mcuboot/zephyr/zephyr.hex"
    "${CMAKE_BINARY_DIR}/${DEFAULT_IMAGE}/zephyr/zephyr.signed.hex"
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${merged_hex}" "${versioned_hex}"
  DEPENDS mcuboot ${DEFAULT_IMAGE}
  BYPRODUCTS "${merged_hex}" "${versioned_hex}"
  COMMENT "Merging MCUboot and signed MCUmgr demo ${demo_version}"
  VERBATIM
)
