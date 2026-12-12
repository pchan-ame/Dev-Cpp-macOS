#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -eu
mkdir -p 'build/示例 project'
cp ../Templates/Hello_cpp.txt 'build/示例 project/main.cpp'
cp ../Source/Tests/Project/TestProject.dev 'build/示例 project/TestProject.dev'
"$1/Contents/MacOS/DevCpp" -language zh --smoke "$PWD/build/示例 project/TestProject.dev"
