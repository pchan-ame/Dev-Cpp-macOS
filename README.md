# Dev-C++ for macOS

[下载最新版 DMG](https://github.com/pchan-ame/Dev-Cpp-macOS/releases/latest) · [使用说明](README.zh-CN.md) · [English](#english)

在 Mac 上写一道 C++ 题，建个 `main.cpp`，写完按 F11，跟以前在 Windows 上用 Dev-C++ 一样。不用先建个工程。

这是 Embarcadero Dev-C++ 6.3 的非官方 macOS 版。界面用 Swift 和 AppKit 重写，编译和调试用的是 Mac 上的 Clang 和 LLDB。写普通的 C/C++ 程序不用装 Wine。

## 装好以后，先跑个程序

需要 macOS 13 或更高版本。Intel 和 Apple 芯片的 Mac 下载同一个 `.dmg` 就行。打开它，双击里面的 `.pkg`，装完到「应用程序」里找 Dev-C++。应用还没经过 Apple 公证，首次打开时系统可能会提示。

如果这台 Mac 上还没装过命令行开发工具，先在终端里运行一次 `xcode-select --install`，等它装完。

新建一个文件，保存为 `main.cpp`，试试这几行：

```cpp
#include <iostream>

int main() {
    int a, b;
    std::cin >> a >> b;
    std::cout << a + b << '\n';
    return 0;
}
```

按 **F11**（编译运行），在下方的控制台输入 `1 2`，回车。看到 `3` 就跑通了。下面还会显示运行时间和返回值，窗口不会一闪就关。

打开 `main.cpp` 所在的文件夹，还会看到一个叫 `main` 的文件。这就是刚编译出来的程序，Mac 上没有 `.exe` 后缀。

## 从 Windows 复制过来的代码能直接跑吗？

上面这样的代码可以。要是第一行就写了 `#include <windows.h>`，就得看看后面用到了哪些 Windows API，再换成 Mac 上能用的写法。刷题常用的 `bits/stdc++.h` 也不是标准头文件，Apple Clang 默认不带。比如上面的程序只需要 `iostream`。

旧的 `.dev` 工程可以直接打开，不过有些 Windows 工程设置还用不了。遇到问题可以看看[使用说明](README.zh-CN.md)，或带上能复现问题的代码和报错来[提 Issue](https://github.com/pchan-ame/Dev-Cpp-macOS/issues)。

## 自己编译

装好命令行开发工具和 Python 3，在仓库根目录运行 `make -C macOS`。编译好的应用在 `macOS/build/Dev-C++.app`。测试和打包命令见[这里](README.zh-CN.md#测试和打包)。

## English

This is an unofficial macOS port of Embarcadero Dev-C++ 6.3. [Download the DMG](https://github.com/pchan-ame/Dev-Cpp-macOS/releases/latest) and run the PKG inside. The same installer works on Apple silicon and Intel Macs running macOS 13 or later. The app is ad hoc signed and has not been notarized by Apple.

Install Apple’s Command Line Tools with `xcode-select --install`. Save the example above as `main.cpp`, press **F11**, then type `1 2` in the console and press Return. You should see `3`. Look for the executable `main` next to your source file.

The editor uses Swift and AppKit, with Clang and LLDB for native builds. Some Windows project settings and tools are unsupported. See [porting notes](macOS/PORTING.md) for details. To build from source, install Python 3 and run `make -C macOS` from the repository root.

## 许可与致谢 / License

Dev-C++ 源自 Bloodshed 和 Orwell Dev-C++。这里保留了 [Embarcadero 版原始说明](README-Windows.md)。原项目采用 GPL v2，新增的 macOS 代码采用 GPL-2.0-or-later。第三方组件保留各自的许可和版权声明，详见 [LICENSE](LICENSE)、[COPYING.txt](COPYING.txt) 和各组件目录。
