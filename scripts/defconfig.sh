#!/usr/bin/env bash
# Run make defconfig once, then verify target/subtarget/profile selection.
set -euo pipefail

SRC="${1:-$(pwd)}"
cd "$SRC"

make defconfig

grep -q '^CONFIG_TARGET_taurus=y' .config || {
  echo "::error::目标平台未选中 CONFIG_TARGET_taurus"; exit 1; }
grep -q '^CONFIG_TARGET_taurus_generic=y' .config || {
  echo "::error::Subtarget 未选中 CONFIG_TARGET_taurus_generic"; exit 1; }

N=$(grep -c '^CONFIG_TARGET_taurus_generic_DEVICE_.*=y' .config || true)
if [ "$N" -ne 1 ]; then
  echo "::error::应只选中 1 个机型，实际 $N 个"
  grep '^CONFIG_TARGET_taurus_generic_DEVICE_' .config || true
  exit 1
fi

# DAED assertions (PT1570-R10 only): fail fast if defconfig dropped them
if grep -q '^CONFIG_TARGET_taurus_generic_DEVICE_youhua_pt1570_r10_4ge=y' .config; then
  for sym in CONFIG_PACKAGE_daed CONFIG_PACKAGE_luci-app-daed \
             CONFIG_DAED_USE_KERNEL_BTF CONFIG_KERNEL_DEBUG_INFO_BTF; do
    grep -q "^${sym}=y" .config || {
      echo "::error::DAED 配置未保留 ${sym}=y（defconfig 后丢失）"; exit 1; }
  done
  echo "DAED/BTF 配置校验通过"
fi

echo "配置校验通过: $(grep '^CONFIG_TARGET_taurus_generic_DEVICE_.*=y' .config)"
