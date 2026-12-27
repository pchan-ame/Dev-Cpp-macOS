#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d "$PWD/build/image.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/root/Applications"
ditto build/Dev-C++.app "$stage/root/Applications/Dev-C++.app"
pkgbuild --analyze --root "$stage/root" "$stage/components.plist"
python3 -c 'import plistlib,sys; p=sys.argv[1]; a=plistlib.load(open(p,"rb")); a[0]["BundleIsRelocatable"]=False; plistlib.dump(a,open(p,"wb"),fmt=plistlib.FMT_XML); assert a[0]["BundleIsRelocatable"] is False' "$stage/components.plist"
pkgbuild \
  --root "$stage/root" \
  --component-plist "$stage/components.plist" \
  --install-location / \
  --identifier org.dev-cpp.DevCpp63 \
  --version 6.3.3 \
  "$stage/Dev-C++-6.3-macOS.pkg"
cp build/DevCpp.icns "$stage/.VolumeIcon.icns"
SetFile -a C "$stage"
cp PORTING.md "$stage/安装与使用说明.txt"
mkdir "$stage/Source & Licenses"
cp build/Dev-C++.app/Contents/Resources/Actions.tsv "$stage/Source & Licenses/"
cp ../LICENSE ../COPYING.txt ../README.md ../README-Windows.md ../README.zh-CN.md "$stage/Source & Licenses/"
# Archive the original tree from Git so both VCL icon path spellings survive on APFS.
python3 archive.py "$stage/Source & Licenses/DevCpp-source.zip"
hdiutil create -ov -volname 'Dev-C++ 6.3' -fs HFS+ -format UDZO -srcfolder "$stage" build/DevCpp.dmg
mv build/DevCpp.dmg ../Dev-C++-6.3-macOS.dmg
