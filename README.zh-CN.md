# Dev-C++ for macOS 使用指南

[安装](README.md#安装) · [English](README.md#english) · [反馈问题](https://github.com/pchan-ame/Dev-Cpp-macOS/issues)

## 运行示例

新建一个文件，保存为 `main.cpp`：

```cpp
#include <iostream>

int main() {
    int a, b;
    std::cin >> a >> b;
    std::cout << a + b << '\n';
    return 0;
}
```

按 **F11**，在下方的控制台输入 `1 2`，回车。程序会输出 `3`，接着显示运行时间和返回值。

如果按 F11 看到的是桌面，试试 **Fn + F11**，或者点工具栏里的「编译运行」。

## 常用快捷键

| 操作 | 快捷键 |
| --- | --- |
| 编译 / 运行 / 编译运行 | F9 / F10 / F11 |
| 设置或取消断点 | F4 |
| 开始调试或继续运行 | F5 |
| 停止 | F6 |
| 打开头文件 | 按住 Shift，单击 `#include` 中的文件名 |
| 注释或取消注释 | 选中代码，按 Shift + / |
| 调整字号 | Shift + 鼠标滚轮，或在触控板上双指捏合 |

## 编译输出

单独编译 `main.cpp` 时，可执行文件 `main` 就在源码旁边。其他标签页里没保存的草稿不影响这次编译。编译整个工程时，会先保存工程里的改动；如果设置了 `ExeOutput`，生成的程序会放在指定目录。中间文件在 `.devcpp-mac` 里。

按 F11 运行时，输出会留在 Dev-C++ 的控制台里。如果在 Finder 中双击 `main`，macOS 会打开「终端」。这时看到的 `Last login` 和 `Saving session` 来自终端，和程序本身无关。

## Windows 工程兼容性

打开 `.dev` 工程后，先检查头文件和库的路径。像 `C:\include` 这样的路径要改成 Mac 上的实际目录，或者改用相对路径。Visual Studio 和 Code::Blocks 工程目前只能导入部分设置。

- Apple Clang 默认不带 `bits/stdc++.h`。按需引入标准头文件即可，比如上面的例子只用到了 `iostream`。
- `windows.h` 属于 Windows SDK。要编译成 Mac 程序，需要替换代码里用到的 Windows API。
- 要生成 Windows 程序，可以另外配置 TDM-GCC 和 Wine。安装包里不含这两项工具，目前支持的功能见[移植说明](macOS/PORTING.md)。

## 测试和打包

装好 Apple 命令行开发工具和 Python 3，在仓库根目录按需运行：

```sh
make -C macOS          # 编译应用
make -C macOS test     # 跑自动化测试
make -C macOS smoke    # 打开编辑器，试跑示例工程
make -C macOS verify   # 生成 DMG，解开安装包，检查里面的应用并跑界面测试
```

后两条会打开窗口，需要在登录后的 Mac 桌面上运行。打好的 `Dev-C++-6.3-macOS.dmg` 在仓库根目录。

测试用的是 Apple 芯片的 Mac。x86_64 版本通过了 Rosetta 下的界面测试，尚未在 Intel Mac 上实测。

## 反馈问题

[提交 Issue](https://github.com/pchan-ame/Dev-Cpp-macOS/issues) 时，请写上 macOS 版本、芯片型号、复现步骤和报错信息。如果几行代码就能复现，直接贴出来就好。

[许可与致谢](README.md#许可与致谢) · [Windows 版原始说明](README-Windows.md)
