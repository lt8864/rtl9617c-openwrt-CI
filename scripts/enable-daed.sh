#!/usr/bin/env bash
set -euo pipefail

ROOT="${1:?Usage: enable-daed.sh <openwrt-source-root>}"
REPO="https://github.com/QiuSimons/luci-app-daed.git"
BRANCH="kix"
PKG_ROOT="$ROOT/package/custom"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$PKG_ROOT"
echo "[DAED] Fetching $REPO ($BRANCH)"
git clone --depth=1 --single-branch --branch "$BRANCH" "$REPO" "$TMP/luci-app-daed"

for pkg in daed luci-app-daed; do
  [ -f "$TMP/luci-app-daed/$pkg/Makefile" ] || {
    echo "::error::DAED source is missing $pkg/Makefile"
    exit 1
  }
  rm -rf "$PKG_ROOT/$pkg"
  cp -a "$TMP/luci-app-daed/$pkg" "$PKG_ROOT/$pkg"
  echo "[DAED] Installed source package: $PKG_ROOT/$pkg"
done

# The upstream package's kernel-BTF choice depends on KERNEL_DEBUG_INFO_BTF.
grep -q 'config DAED_USE_KERNEL_BTF' "$PKG_ROOT/daed/Makefile"
grep -q 'depends on KERNEL_DEBUG_INFO_BTF' "$PKG_ROOT/daed/Makefile"
grep -q 'bpf-headers' "$PKG_ROOT/daed/Makefile"
test -f "$PKG_ROOT/daed/files/daed.init"
test -f "$PKG_ROOT/luci-app-daed/Makefile"
echo "[DAED] Backend, LuCI and BPF header build dependency are ready."
