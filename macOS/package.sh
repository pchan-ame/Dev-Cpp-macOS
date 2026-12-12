#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d "$PWD/build/image.XXXXXX")
trap 'rm -rf "$stage"' EXIT
cp -R build/Dev-C++.app "$stage/"
ln -s /Applications "$stage/Applications"
cp build/DevCpp.icns "$stage/.VolumeIcon.icns"
SetFile -a C "$stage"
cp PORTING.md "$stage/安装与使用说明.txt"
mkdir "$stage/Source & Licenses"
cp build/Dev-C++.app/Contents/Resources/Actions.tsv "$stage/Source & Licenses/"
cp ../LICENSE ../COPYING.txt ../README.md "$stage/Source & Licenses/"
# Archive the original tree from Git so both VCL icon path spellings survive on APFS.
python3 archive.py "$stage/Source & Licenses/DevCpp-source.zip"
hdiutil create -ov -volname 'Dev-C++ 6.3' -fs HFS+ -format UDZO -srcfolder "$stage" build/DevCpp.dmg
mv build/DevCpp.dmg ../Dev-C++-6.3-macOS.dmg
