# SPDX-License-Identifier: GPL-2.0-or-later
APP = build/Dev-C++.app
RES = $(APP)/Contents/Resources
SWIFT = $(wildcard Sources/*.swift)
DMG = ../Dev-C++-6.3-macOS.dmg
.PHONY: all test smoke dmg verify
all: $(APP)/Contents/_CodeSignature/CodeResources

build/DevCpp.icns: Icon.swift ../devcpp.ico
	mkdir -p build/swift-module-cache
	swiftc -module-cache-path build/swift-module-cache Icon.swift -o build/IconTool
	build/IconTool ../devcpp.ico $@

build/DevCpp: $(SWIFT)
	mkdir -p build
	swiftc -module-cache-path build/swift-module-cache -target arm64-apple-macos13.0 -O $(SWIFT) -o build/arm64
	swiftc -module-cache-path build/swift-module-cache -target x86_64-apple-macos13.0 -O $(SWIFT) -o build/intel
	lipo -create build/arm64 build/intel -output $@

$(APP)/Contents/_CodeSignature/CodeResources: build/DevCpp build/DevCpp.icns Info.plist resources.py classic PORTING.md ../Lang/Chinese.lng ../Source/LangIDs.inc ../Source/main.pas ../Source/main.dfm ../Source/DataFrm.dfm
	mkdir -p $(APP)/Contents/MacOS $(RES)/Licenses
	cp Info.plist $(APP)/Contents/
	cp build/DevCpp $(APP)/Contents/MacOS/
	cp build/DevCpp.icns PORTING.md classic ../Lang/Chinese.tips ../Lang/English.tips $(RES)/
	cp ../COPYING.txt ../LICENSE ../README.md $(RES)/Licenses/
	cp -R ../Templates $(RES)/
	python3 resources.py $(RES)
	codesign --force --sign - $(APP)
	codesign --verify --strict $(APP)

build/test: Tests/main.swift Sources/Files.swift Sources/Build.swift Sources/Windows.swift Sources/Templates.swift Sources/ProjectTree.swift Sources/MSVC.swift Sources/CodeBlocks.swift Sources/EditorPreferences.swift Sources/Headers.swift Sources/Terminal.swift Sources/ClassFiles.swift Sources/CxxMemberEditor.swift Sources/MemberVariables.swift Sources/WindowsResources.swift
	mkdir -p build
	swiftc -module-cache-path build/swift-module-cache $^ -o $@

test: build/test
	build/test

smoke: all
	bash Tests/smoke.sh $(APP)

dmg: all
	bash package.sh

verify: dmg
	bash Tests/verify.sh

build/insight: Tests/Insight.swift Sources/Files.swift Sources/Build.swift Sources/Windows.swift Sources/WindowsResources.swift Sources/LanguageServer.swift
	mkdir -p build
	swiftc -module-cache-path build/swift-module-cache $^ -o $@

.PHONY: insight
insight: build/insight
	build/insight

test: insight

build/packages: Tests/PackageTest.swift Sources/Packages.swift Sources/Files.swift Sources/Build.swift Sources/Windows.swift Sources/WindowsResources.swift
	mkdir -p build
	swiftc -module-cache-path build/swift-module-cache $^ -o $@

.PHONY: packages
packages: build/packages
	build/packages

test: packages

.PHONY: terminal
build/terminal: Tests/TerminalTests.swift Sources/Terminal.swift
	mkdir -p build
	swiftc -module-cache-path build/swift-module-cache $^ -o $@

terminal: build/terminal
	build/terminal

test: terminal
