# Dev-C++ for macOS

English | [简体中文](README.zh-CN.md)

Embarcadero Dev-C++ 6.3 was made for Windows. This repository adds an unofficial native macOS port, built with Swift and AppKit. It keeps the familiar project format and workflow where practical, while using macOS tools such as Clang and LLDB.

The port is usable for editing, building, and debugging C and C++ projects, but it is still a work in progress. Some Windows features and parts of the original interface are not available yet.

## Install

Download the DMG from the repository's Releases page, open it, and run `Dev-C++-6.3-macOS.pkg`. The installer places the app in `/Applications`.

- macOS 13 or later
- Universal app for Apple silicon and Intel
- The app is ad hoc signed and not notarized by Apple, so macOS may show a security warning the first time it opens
- Building and debugging require Apple's Command Line Tools. Install them with `xcode-select --install` if needed

The universal app has been tested on Apple silicon, including an x86_64 smoke test through Rosetta. It has not yet been tested on a physical Intel Mac.

## Using the IDE

Open a `.dev` project or a C/C++ source file, then use **Compile and Run** (F11). Native executables are written beside the active source file unless the project specifies an `ExeOutput` directory. Build intermediates stay under `.devcpp-mac`.

Programs launched from the IDE run in its Console panel. The panel keeps the program output and shows the elapsed time and return value when the program exits. Double-clicking the generated command-line executable in Finder opens it in macOS Terminal instead. Terminal adds its own login and session messages, which do not come from the program.

Current macOS features include:

- C and C++ builds with Clang and debugging with LLDB
- `.dev` project files and common project settings
- An integrated console with standard input, ANSI colors, and terminal-style programs
- Header navigation with Shift-click, paired brackets, automatic indentation, and editor zoom
- Partial import support for Visual Studio and Code::Blocks project files

The Windows toolchain is optional and is not included in the DMG. Some Windows targets can be built with TDM-GCC and Wine after setting them up separately.

## Build and test from source

Install Apple's Command Line Tools and Python 3, then run these commands from the project folder:

```sh
make -C macOS
make -C macOS test
make -C macOS smoke
make -C macOS verify
```

`verify` creates and checks the DMG and runs the GUI smoke tests. It needs an active macOS desktop session.

## Known gaps

This is an independent macOS implementation, not a feature-complete port of the Windows IDE. AppKit controls and window behavior differ from VCL. The native debugger is LLDB, and some Windows-specific project formats, tools, and UI features are only partly supported. The included `macOS/PORTING.md` has a more detailed feature list and test notes.

If you report a problem, please include your macOS version, whether you use Apple silicon or Intel, and the relevant build or Console output. A screenshot helps with interface issues.

## License and credits

The original Dev-C++ project is distributed under GPL v2. New macOS port code is marked GPL-2.0-or-later. Third-party components retain their own licenses and notices. See `LICENSE`, `COPYING.txt`, and the relevant directories for details.

This is an unofficial community port of Embarcadero Dev-C++, which follows the Bloodshed and Orwell Dev-C++ projects. The original Windows README and its feature history are kept in [`README-Windows.md`](README-Windows.md).
