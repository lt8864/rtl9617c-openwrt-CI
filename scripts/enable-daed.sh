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

# Upstream Build/Prepare currently chains frontend commands with semicolons.
# Make the shell fail immediately so a failed pnpm build cannot be hidden by
# copying an empty dist directory and failing later at Go's //go:embed step.
python3 - "$TMP/luci-app-daed/daed/Makefile" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
s = p.read_text()
marker = "define Build/Prepare\n\t( \\\n"
if marker not in s:
    raise SystemExit("Cannot find upstream daed Build/Prepare shell block")
s = s.replace(marker, marker + "\t\tset -e; \\\n", 1)
old = "\t\t\tpnpm build --filter daed ; \\\n"
new = old + "\t\t\ttest -s apps/web/dist/index.html ; \\\n"
if old not in s:
    raise SystemExit("Cannot find upstream frontend build command")
if "test -s apps/web/dist/index.html" not in s:
    s = s.replace(old, new, 1)
install_old = "pnpm install ;"
install_new = "pnpm install --no-frozen-lockfile ;"
if install_old in s:
    s = s.replace(install_old, install_new, 1)
elif install_new not in s:
    raise SystemExit("Cannot find upstream pnpm install command")
p.write_text(s)
print("[DAED] Patched Build/Prepare: fail fast, refresh pnpm lockfile when needed, and verify frontend index.html")
PY

# Remove same-name feed symlinks so the injected packages are not shadowed
# by the packages feed copies (duplicate package definitions).
for link in "$ROOT"/package/feeds/*/daed "$ROOT"/package/feeds/*/luci-app-daed "$ROOT"/package/feeds/*/dae; do
  if [ -L "$link" ]; then
    echo "[DAED] Removing shadowing feed symlink: $link"
    rm -f "$link"
  fi
done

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
