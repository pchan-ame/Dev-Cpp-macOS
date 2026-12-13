# macOS 版 Dev-C++

[English](README.md) | 简体中文

Embarcadero Dev-C++ 6.3 原本面向 Windows。本仓库提供一个非官方的 macOS 原生移植版，使用 Swift 和 AppKit 编写。它尽量沿用熟悉的工程格式和操作方式，同时使用 Clang、LLDB 等 macOS 工具。

目前可以用它编辑、编译和调试 C/C++ 工程，移植工作仍在继续。部分 Windows 功能和界面细节尚未实现。

## 安装

从仓库的 Releases 页面下载 DMG，打开后运行 `Dev-C++-6.3-macOS.pkg`。安装器会将应用安装到 `/Applications`。

- 需要 macOS 13 或更新版本
- 一个通用应用同时包含 Apple 芯片和 Intel 架构
- 应用使用 ad hoc 签名，尚未经过 Apple 公证。首次打开时 macOS 可能会显示安全提示
- 编译和调试需要 Apple Command Line Tools。尚未安装时可运行 `xcode-select --install`

目前已在 Apple 芯片 Mac 上测试，也通过了 Rosetta 下的 x86_64 冒烟测试。还没有在实体 Intel Mac 上测试。

## 使用

打开 `.dev` 工程或 C/C++ 源文件，然后选择“编译运行”（F11）。原生可执行文件默认生成在当前源文件所在目录。工程中设置了 `ExeOutput` 时会使用该目录。中间文件保存在 `.devcpp-mac` 下。

从 IDE 启动的程序会在内嵌 Console 中运行。程序结束后，Console 会保留输出并显示耗时和返回值。如果在 Finder 中双击生成的命令行可执行文件，macOS 会用 Terminal 打开它，登录和会话提示由 Terminal 显示，并非程序输出。

当前 macOS 版包含这些功能：

- 使用 Clang 编译 C/C++，使用 LLDB 调试
- 打开 `.dev` 工程并读取常用工程设置
- 内嵌控制台，支持标准输入、ANSI 颜色和终端类程序
- Shift+点击头文件跳转、括号自动配对、自动缩进和编辑器缩放
- 部分导入 Visual Studio 和 Code::Blocks 工程

DMG 不包含 Windows 编译器。完成单独配置后，可使用 TDM-GCC 和 Wine 构建部分 Windows 目标。

## 从源码构建和测试

需要 Apple Command Line Tools 和 Python 3。在项目目录中运行：

```sh
make -C macOS
make -C macOS test
make -C macOS smoke
make -C macOS verify
```

`verify` 会创建并检查 DMG，也会运行 GUI 冒烟测试，因此需要处于 macOS 图形桌面会话中。

## 尚存差异

macOS 版是独立实现，功能还没有与 Windows 版完全一致。AppKit 的控件和窗口行为与 VCL 不同；原生调试器使用 LLDB，部分 Windows 工程格式、工具和界面功能也只支持了一部分。更详细的功能状态和测试说明见 [`macOS/PORTING.md`](macOS/PORTING.md)。

反馈问题时，请附上 macOS 版本、芯片类型（Apple 芯片或 Intel）以及相关的构建或 Console 输出。界面问题最好也附截图。

## 许可证和致谢

原始 Dev-C++ 项目采用 GPL v2。新增的 macOS 移植代码标注为 GPL-2.0-or-later。第三方组件仍遵循各自的许可证和版权声明，详情见 `LICENSE`、`COPYING.txt` 和相关目录。

这是 Embarcadero Dev-C++ 的非官方社区移植版。原始 Windows 版 README 和功能历史保留在 [`README-Windows.md`](README-Windows.md) 中。Embarcadero 版延续了 Bloodshed 和 Orwell Dev-C++ 项目。
