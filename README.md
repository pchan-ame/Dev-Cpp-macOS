# Dev-C++ for macOS

[下载 DMG](https://github.com/pchan-ame/Dev-Cpp-macOS/releases/latest) · [使用指南](README.zh-CN.md) · [English](#english)

Dev-C++ 的非官方 Mac 版，基于 Embarcadero Dev-C++ 6.3。可以打开原来的 `.dev` 工程，也可以直接打开一个 `.cpp` 文件，按 **F11** 编译运行。

界面用 Swift 和 AppKit 重写，编译用 Clang，调试用 LLDB。写普通的 C/C++ 程序不需要 Wine。

## 安装

需要 macOS 13 或更高版本。Apple 芯片和 Intel 机型用同一个安装包。

1. 打开下载的 DMG，双击里面的 `.pkg`。装好后，在「应用程序」里打开 Dev-C++。
2. 如果还没装过 Xcode 命令行工具，在终端运行 `xcode-select --install`。编译和调试都要用到它。

应用尚未经过 Apple 公证，首次打开时 macOS 可能会显示安全提示。

[运行示例](README.zh-CN.md#运行示例) · [常用快捷键](README.zh-CN.md#常用快捷键) · [Windows 工程兼容性](README.zh-CN.md#windows-工程兼容性)

## 从源码构建

装好 Xcode 命令行工具和 Python 3，在仓库根目录运行：

```sh
make -C macOS
```

生成的应用在 `macOS/build/Dev-C++.app`。另见[测试和打包](README.zh-CN.md#测试和打包)及[移植说明](macOS/PORTING.md)。

## English

An unofficial macOS port of Embarcadero Dev-C++ 6.3, built with Swift and AppKit. Open a `.dev` project or a single C++ file and press **F11** to compile and run it. Native builds use Clang and LLDB. Some Windows project settings and tools are unsupported.

[Download the DMG](https://github.com/pchan-ame/Dev-Cpp-macOS/releases/latest) and run the `.pkg` installer. Both Apple silicon and Intel Macs require macOS 13 or later. The app is ad hoc signed and has not been notarized by Apple.

Install Apple’s Command Line Tools with `xcode-select --install` to compile and debug programs. To build the IDE itself, install Python 3 as well and run `make -C macOS` from the repository root.

## 许可与致谢

Dev-C++ 源自 Bloodshed 和 Orwell Dev-C++。这里保留了 [Embarcadero 版原始说明](README-Windows.md)。原项目采用 GPL v2，新增的 macOS 代码采用 GPL-2.0-or-later。第三方组件保留各自的许可和版权声明，详见 [LICENSE](LICENSE)、[COPYING.txt](COPYING.txt) 和各组件目录。
