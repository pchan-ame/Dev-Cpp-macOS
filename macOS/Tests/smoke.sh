#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -eu
smoke_root=$(mktemp -d "${TMPDIR:-/tmp}/DevCpp-smoke.XXXXXX")
trap 'python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)" "$smoke_root"' EXIT
project="$smoke_root/示例 project"
mkdir -p "$project"
cp Tests/ConsoleTUI.c "$project/"
cp ../Templates/Hello_cpp.txt "$project/main.cpp"
cp ../Source/Tests/Project/TestProject.dev "$project/TestProject.dev"
if [[ -n "${DEVCPP_TEST_ARCH:-}" ]]; then
  arch "-$DEVCPP_TEST_ARCH" "$1/Contents/MacOS/DevCpp" -language zh --smoke "$project/TestProject.dev"
else
  "$1/Contents/MacOS/DevCpp" -language zh --smoke "$project/TestProject.dev"
fi
mkdir -p build/smoke-artifacts
cp "$project/welcome.png" "$project/window.png" build/smoke-artifacts/
