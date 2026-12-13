#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
dmg=../Dev-C++-6.3-macOS.dmg
hdiutil verify "$dmg" >build/verify.log
mount=$(mktemp -d "$PWD/build/mount.XXXXXX")
hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$dmg"
package_tree=$(mktemp -d "$PWD/build/package-tree.XXXXXX")
trap 'hdiutil detach "$mount"; rmdir "$mount" 2>/dev/null || true; rm -rf "$package_tree"' EXIT
pkg="$mount/Dev-C++-6.3-macOS.pkg"
[[ -f "$pkg" && ! -e "$mount/Applications" ]]
pkgutil --expand-full "$pkg" "$package_tree/expanded"
grep -Fq 'install-location="/"' "$package_tree/expanded/PackageInfo"
grep -Fq 'path="./Applications/Dev-C++.app"' "$package_tree/expanded/PackageInfo"
app="$package_tree/expanded/Payload/Applications/Dev-C++.app"
codesign --verify --deep --strict "$app"
lipo "$app/Contents/MacOS/DevCpp" -verify_arch arm64 x86_64
[[ -s "$mount/.VolumeIcon.icns" ]]
cmp "$app/Contents/Resources/DevCpp.icns" build/DevCpp.icns
python3 - "$mount/Source & Licenses/DevCpp-source.zip" <<'PY'
from zipfile import ZipFile
from pathlib import Path
import sys
with ZipFile(sys.argv[1]) as z:
    assert z.testzip() is None
    for name in ['LICENSE','COPYING.txt','README.md','README-Windows.md','README.zh-CN.md','AStyle/doc/LICENSE.md','Source/devcpp.dpr','Source/VCL/DDetours/LICENSE','Source/VCL/SVGIconImageList/LICENSE','macOS/Makefile','macOS/Icon.swift','macOS/Tests/TerminalTests.swift','macOS/Tests/ConsoleTUI.c',*[str(f.relative_to('..')) for f in Path('../macOS/Sources').glob('*.swift')]]:
        assert z.read('DevCpp/'+name) == (Path('..')/name).read_bytes(),name
print('PASS: source, icon, original notices and licenses')
PY
bash Tests/smoke.sh "$app"
if arch -x86_64 /usr/bin/true >/dev/null 2>&1; then
  echo "Running x86_64 smoke through the available translation/runtime layer"
  DEVCPP_TEST_ARCH=x86_64 bash Tests/smoke.sh "$app"
fi
shasum -a 256 "$dmg"
