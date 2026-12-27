# 在 Mac 上用 Dev-C++

[返回首页](README.md) · [English](README.md#english) · [下载安装包](https://github.com/pchan-ame/Dev-Cpp-macOS/releases/latest)

第一次用的话，跟着[首页的例子](README.md)跑一遍就行。这里记几个从 Windows 换到 Mac 以后容易碰到的问题。

## 写代码时常用的几个操作

- **F11** 编译运行。如果按了以后桌面上的窗口都让开了，试试 **Fn + F11**，或者直接点工具栏里的「编译运行」。
- **Shift + 单击** `#include <iostream>` 里的 `iostream`，可以在新标签页里看头文件。
- 选中几行代码，按 **Shift + /**，每行前面就会加上 `//`。再按一次去掉。空行会留着，原来的缩进也不会变。
- 按住 **Shift** 滚动鼠标滚轮，或者在触控板上双指捏合，可以调整编辑器字号。

同时打开好几个文件时，先点到想运行的那个标签页。编译单个文件时，旁边新建的草稿不用保存。编译工程时，工程里的改动会一起保存。

## 程序跑完了，文件在哪里？

比如你把源码存成了 `~/Desktop/练习/sum.cpp`，编译后，同一个文件夹里会多出一个 `sum`。如果用的是 `.dev` 工程，先看看工程有没有设置 `ExeOutput`。编译过程中产生的中间文件放在 `.devcpp-mac` 里。

在 Dev-C++ 里按 F11，程序在下方的控制台里运行，可以直接输入数据。运行结束后，输出、耗时和返回值都留在原地。

在 Finder 里双击 `sum`，打开的则是系统自带的「终端」。开头的 `Last login` 和最后的 `Saving session` 是终端打印的，不用回去找是哪行 `cout` 写的。

## 以前的工程还能打开吗？

可以先打开 `.dev` 试试。常用设置能读出来，但原来指向 `C:\` 的路径、Windows 专用的库和编译参数需要自己检查。Visual Studio 和 Code::Blocks 工程也能导入一部分设置。

Mac 版用 Clang 编译、LLDB 调试。要生成 Windows 程序，可以另外配置 TDM-GCC 和 Wine，目前只支持部分目标，安装包里没带这两样东西。具体支持到哪一步，见[移植记录](macOS/PORTING.md)。

## 测试和打包

装好 Apple 命令行开发工具和 Python 3，在仓库根目录按需运行：

```sh
make -C macOS          # 编译应用
make -C macOS test     # 跑自动化测试
make -C macOS smoke    # 打开编辑器，试跑示例工程
make -C macOS verify   # 生成 DMG，解开安装包，检查里面的应用并跑界面测试
```

后两条会打开窗口，需要在登录后的 Mac 桌面上运行。打好的 `Dev-C++-6.3-macOS.dmg` 在仓库根目录。

目前在 Apple 芯片的 Mac 上做过测试，Intel 版通过 Rosetta 运行，还没在 Intel 真机上测过。

如果遇到问题，欢迎[提 Issue](https://github.com/pchan-ame/Dev-Cpp-macOS/issues)。写上 macOS 版本、芯片型号、按了哪几个键以及实际的报错。如果只用十几行代码就能复现，直接贴出来最方便。

[项目许可与致谢](README.md#许可与致谢--license) · [原版 Windows README](README-Windows.md)
