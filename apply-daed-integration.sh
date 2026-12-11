#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_ROOT"

for f in .github/workflows/build.yml configs/youhua_pt1570_r10_4ge.config scripts/enable-daed.sh; do
  [ -f "$f" ] || { echo "Missing $f; run from rtl9617c-openwrt-CI repository root." >&2; exit 1; }
done

python3 - <<'PY'
from pathlib import Path

wf = Path('.github/workflows/build.yml')
s = wf.read_text(encoding='utf-8')
push = """  push:
    branches:
      - integrate/pt1570-r10-daed
"""
if 'integrate/pt1570-r10-daed' not in s:
    s = s.replace('on:\n  workflow_dispatch:\n', 'on:\n' + push + '  workflow_dispatch:\n', 1)
s = s.replace("SELECTED: ${{ inputs.device || 'all' }}",
              "SELECTED: ${{ inputs.device || (github.ref_name == 'integrate/pt1570-r10-daed' && 'pt1570-r10' || 'all') }}", 1)
step = '''      - name: Integrate DAED packages for PT1570-R10
        if: matrix.key == 'pt1570-r10'
        run: |
          bash "$GITHUB_WORKSPACE/scripts/enable-daed.sh" "$CACHE_ROOT"

'''
anchor = '      - name: Pull optional plugins (diy-part1.sh)\n'
if step not in s:
    if anchor not in s:
        raise SystemExit('Cannot locate optional-plugin workflow step.')
    s = s.replace(anchor, step + anchor, 1)
old = '''      - name: Validate configuration
        run: |
          cd "$CACHE_ROOT"
          bash "$GITHUB_WORKSPACE/scripts/defconfig.sh" "$PWD"
'''
new = '''      - name: Validate configuration
        run: |
          set -euo pipefail
          cd "$CACHE_ROOT"
          bash "$GITHUB_WORKSPACE/scripts/defconfig.sh" "$PWD"
          if [ "${{ matrix.key }}" = "pt1570-r10" ]; then
            for sym in CONFIG_KERNEL_DEBUG_INFO_BTF CONFIG_DAED_USE_KERNEL_BTF CONFIG_PACKAGE_luci-app-daed CONFIG_PACKAGE_daed; do
              grep -qx "${sym}=y" .config || {
                echo "::error::DAED requires ${sym}=y; check kernel BTF/Kconfig support."
                exit 1
              }
            done
          fi
'''
if old in s:
    s = s.replace(old, new, 1)
elif 'CONFIG_DAED_USE_KERNEL_BTF' not in s:
    raise SystemExit('Cannot locate configuration validation block.')
wf.write_text(s, encoding='utf-8')

cfg = Path('configs/youhua_pt1570_r10_4ge.config')
c = cfg.read_text(encoding='utf-8')
if 'CONFIG_PACKAGE_luci-app-daed=y' not in c:
    c = c.rstrip() + '''
 
# DAED dashboard + integrated kernel BTF (PT1570-R10 only)
CONFIG_PACKAGE_daed=y
CONFIG_PACKAGE_luci-app-daed=y
CONFIG_DAED_USE_KERNEL_BTF=y
CONFIG_KERNEL_DEBUG_INFO=y
CONFIG_KERNEL_DEBUG_INFO_BTF=y
CONFIG_KERNEL_XDP_SOCKETS=y
'''
    cfg.write_text(c, encoding='utf-8')
print('DAED integration applied.')
PY

git diff --check
