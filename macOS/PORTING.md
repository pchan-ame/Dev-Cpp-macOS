# Dev-C++ 6.3 → macOS：基线与实施顺序

基线为 Embarcadero/Dev-Cpp，v6.3 (`26c14f051c7a51a276079e0c9c557e83cb0aa1d2`)。用户提供的 NSIS 安装包 SHA-256 为 `9ea2f0237e5c72d485f9fa29def3f0a11c51f8b252f650be533e09a5e2ada247`，包含 Windows IDE 和 TDM-GCC，不能作为 Delphi 源码编译。标签是按发行版匹配的，尚未做二进制可复现性比对。Git 中 `Source/VCL/DevCpp_Icon.ico` 与 `devcpp_Icon.ico` blob 相同，默认 APFS 合并这两个名字；不改写上游索引。

|阶段|依据与方案|验收条件|
|---|---|---|
|1. 保留参照|`Source/devcpp.dpr`、`devcpp.dproj` 使用 Win32、VCL、FastMM5、DDetours；`main.pas/.dfm` 依赖窗口消息、VCL 样式与 SynEdit。原构建链保留；单独 Wine 前缀运行附件中的 IDE 和 TDM 工具，作为 Windows 行为对照。|启动、编译、运行及逐项检查 Windows 特性；兼容层不等于原生移植。|
|2. 工程与文件|按 `Project.pas` 的 INI 和 Unit 字段实现 Swift 读写，保留未知字段，处理反斜杠、空格、非 ASCII、BOM、CRLF、旧编码。|用 `Source/Tests/Project`、混合语言、中文路径和异常输入验证，绝不静默丢失不可表示字符。|
|3. 工具链|按 `Compiler.pas`、`devExec.pas`、`devRun.pas` 拆出编译、链接和进程管理。Clang/Clang++ 生成 Mach-O，libtool 静态库、动态库、Makefile 独立验证。`Debugger.pas`、`DebugReader.pas` 的 GDB 交互改用 LLDB。|成功及失败诊断、重建、输入输出、断点、变量、步进、停止。|
|4. 桌面端|Swift + AppKit 直接由系统 SDK 构建 .app；按 `main.dfm`、`DataFrm.dfm` 的命令、SVG 与 `Source/Images/screenshot800x600.png` 的面板实现。保留 F4–F12 与 Ctrl，增加 Command；macOS 可能需 Fn。|检查工程/类/调试侧栏、标签、编辑、查找、补全、格式化、控制台、状态栏、菜单与快捷键；在实际窗口验证。|
|5. 差异核对|按 DFM 的 Action 清单和 README 逐项检查，Win32 资源、DLL、DevPak、GPROF、CVS、扩展及 Windows 专属模板单列。|分开记录原生、兼容模式和未验证的功能，不以启动成功代替全功能验收。|

上游 LICENSE、COPYING.txt、作者声明以及 Source/VCL、Source/Tools、AStyle 等目录中的第三方授权和源文件继续原样保留。新移植代码遵循上游入口声明 GPL-2.0-or-later。未将 Delphi、Windows 安装包、Wine、编译器或其他外部运行时纳入原生应用的分发包。

## 安装与使用

这是基于 6.3 的非官方原生移植预览版。目标系统为 macOS 13 或更新版本，包含 arm64 和 x86_64。打开 DMG，将 Dev-C++.app 拖到 Applications 后启动。当前采用本地 ad hoc 签名，未进行 Apple Developer ID 签名与公证。编译和调试使用系统 Command Line Tools；缺少时运行 `xcode-select --install`。AStyle 为可选工具，安装方式 `brew install astyle`。

- 文件 → 新建 → 项目（File → New → Project）：选择 Hello World 和 C++，保存在新的可写文件夹，按 F11。可在底部 Console 输入并回车，Ctrl+D 结束输入。单个源文件也可直接打开编译。
- F4 断点，F5 调试或继续，F6 停止，F7 下一行，F8 进入函数，F9 编译，F10 运行，F11 编译运行，F12 重建。部分键盘需要 Fn。Debug 输入框可用 LLDB 命令，如 `frame variable`、`bt`、`finish` 和 `quit`。断点在启动调试时下发。
- Tools → Language 可在简体中文、英文间切换。原版菜单和大部分命令采用 Lang/Chinese.lng；部分对话框、工具输出仍是英文。右下角更改保存编码；File → Reopen with Encoding 可指定打开编码。无 BOM 旧编码存在歧义，先确认文本再保存。混合换行符保存后统一为同一种。Clang 默认需要 UTF-8 源码。
- 双击诊断或查找结果跳到源码。编译产物位于工程目录 `.devcpp-mac`。Project → Run Makefile 可显式执行自定义 Makefile。生成的 Makefile 使用本机绝对路径，移动后需重新生成。`Type=1/2/3` 分别生成控制台、静态库、动态库；Windows 路径中的盘符和 UNC 路径需手工改成相对路径。

## 构建及验证

解压 Source & Licenses/DevCpp-source.zip 后进入 DevCpp 目录，需 Command Line Tools、Python 3。执行 `make -C macOS`、`make -C macOS test`、`make -C macOS smoke`；`make -C macOS verify` 创建并验证 DMG（需要图形登录会话）。测试在临时目录中编译真实的 C/C++，检查返回值、错误行号、符号、编码、LLDB 断点与变量。窗口测试会在 macOS/build/示例 project 生成窗口截图和编译产物。打包脚本从 Git 标签对应提交提取完整上游源码，再加入 macOS/，从解压目录重建则直接读取源文件树。

## 功能差异与替代方案

- macOS 窗口装饰、字体、工具提示、系统菜单和打印对话框由 AppKit 提供。主菜单结构、图标、面板布局取自上游。欢迎页可切换四种深色背景、字体大小及语言；侧栏和底部输出区可拖动调整尺寸并记住位置；视图菜单可把当前文件移到另一栏；可在工具菜单自定义 F1–F12 和 Ctrl 字母组合、管理外部工具（参数支持 <FILE> <DIR> <PROJECT>）。VCL 主题、完整拖拽停靠、首选项及向导尚未全部等价。类浏览器可切换当前文件、工程和全部已打开文件，以文本模式列出函数与类，可查看头文件依赖，支持当前文件的简单继承成员，不提供完整继承图。语义补全、类型提示和声明/定义跳转通过系统 clangd 使用当前缓冲区与工程选项；无语义结果时补全回退到词表。工程虚拟文件夹支持新增、改名、删除，右键单元可以移动、重命名、移出工程。
- `bash macOS/classic --setup /path/to/Embarcadero_Dev-Cpp_6.3_TDM-GCC_9.2_Setup.exe` 使用指定 SHA-256 的用户安装包，需要 `brew install sevenzip`、可运行 x86_64 程序的系统及网络。它将 Wine 和 TDM 工具安装在 ~/Library/Application Support/DevCpp63。重启应用后可另选 TDM-GCC 9.2 构建 Windows PE，由 Wine 运行。该组件不是 DMG 内置运行时。直接运行 `macOS/classic` 尝试启动 Windows 原版仅作排查：当前测试机 Wine 11 下 devcpp.exe 初始化异常退出 41，不能作为已通过的兼容方案。
- TDM-GCC 模式支持文本编辑 .rc、调用 windres、构建 DLL 和 Win32 示例、执行 Windows 自定义 Makefile（mingw32-make），调试调用随附的 gdb64，控制台程序的性能分析使用 -pg 和 GPROF，报告在 Debug 面板。含非 ASCII 文件名的 Windows 断点可能需要用 GDB 的短路径或函数名指定。可导入 Visual C++ .dsp/.vcxproj 的文件清单、宏、包含目录与部分配置；Code::Blocks 导入支持项目级单元、构建目标、虚拟目录、单元过滤、权重和常用编译/链接选项。MSBuild 的全部条件、目标和自定义命令、可视化资源编辑及 Delphi 插件尚未完整迁移。可用 Windows 虚拟机运行原版处理这些项目；macOS 原生性能分析可用 Instruments，版本控制可用外部客户端。macOS 程序的调试使用 LLDB，未实现 GDB 的全部视图和跟踪语义。macOS 运行控制台现使用 PTY，可检测交互程序所需的 TTY 属性并支持标准输入；窗口内仍是纯文本视图，不绘制 ANSI/VT 游标控制和全屏终端界面，也未实现终端尺寸变化同步。调试器保持独立管道，以免破坏 LLDB 命令协议。
- 保留上游 LICENSE、COPYING.txt 及原始版权头；源归档内含完整第三方文件，包括 AStyle/doc/LICENSE.md、Source/VCL 下各组件和 Source/Tools 下 LibTar 的许可证。macOS 子目录为新增的 GPL-2.0-or-later 代码，非上游官方发行版。


- 工具菜单包含可选的 CMD（Wine）、PowerShell（pwsh）、三个自定义控制台及 CVS 命令入口。pwsh 可位于 /usr/local/bin、/opt/homebrew/bin 或 ~/Library/Application Support/DevCpp63/PowerShell，CVS 可用 `brew install cvs`。本机已安装上述工具；不随 DMG 分发。当前同一时间运行一个任务。LLDB 附加进程需要目标允许调试，未在任意第三方程序上验证。
- 包管理按 Source/Tools/Packman/File Format.txt 实现 v1 数据文件子集。选择本地 .DevPackage 或包含清单的 .DevPak，将文件安装至 ~/Library/Application Support/DevCpp63/Packages 下独立目录。支持保留清单声明的许可证、核对文件是否存在、卸载、把 include/lib 路径加入当前项目。未执行安装脚本、写入系统目录、自动下载依赖或实现旧版联网升级。原版 Packman 在本机 Wine 下同样异常退出。

## 已做的检查与证据边界

- 已在 Apple 芯片 Mac 上通过 `make -C macOS test`：UTF-8/UTF-16/GB18030/Windows-1252 样本、拒绝有损保存、上游 TestProject 语法检查、路径含空格和中文的混合 C/C++ 工程、Makefile、静态库与动态库导出、Clang 错误行号、LLDB 断点/变量/单步/继续。
- 本机可选工具链已通过 TDM-GCC 的 Windows Makefile、PE 执行、GDB main 断点和回溯、GPROF 文本报告。16 个内置模板均以 C++ 模式实例化，抽测 DLL、std::thread、WinAnim 构建并核对位图资源。其余模板未全部执行。上游 StdThread 示例的返回类型、线程 ID 输出及内存释放在生成时调整，原始模板保留。自定义模板保存于 ~/Library/Application Support/DevCpp63/Templates。
- `make -C macOS packages` 检查测试 DevPak 的递归映射、许可证、缺失文件、卸载与越界路径；另测 .dsp 和 .vcxproj 转换后编译运行，虚拟文件夹及另存工程。`make -C macOS insight` 验证 clangd 对未保存代码的成员补全、声明、定义与类型提示。`make -C macOS smoke` 在中文窗口验证欢迎页、新建与关闭、继承字段、分栏、折叠、编辑、切换标签、设置断点、点击工具栏，编译运行 Hello World，调用 LLDB 并继续到退出，再编译独立的 C 文件测试输入输出。GDB 和 GPROF 测试调用相同的工具链命令，未逐个验证所有 GUI 按钮。
- `Actions.tsv` 从原版 main.dfm 和原生菜单路由产生。151 项中 146 项有原生命令映射，另外 5 项为 3 个未绑定的类浏览器文件夹动作、隐藏的 Donate 和默认禁用的 RunTests。映射表仅记录有无对应命令入口，不说明界面、全部选项或行为等价。尚未完成在真实 Windows 环境逐个功能、截图比对及 Intel 实机验证。

## 2026-12-12 检查点

当前源码检查点已加入：

- `Project Options` 原生 AppKit 多标签窗口，读写 General、Files、Compiler & options、Directories、Output、Makefile 和 Version info，并保留原 `.dev` 键名及未知字段。
- 构建器支持 `ExeOutput`、`ObjectOutput`、`OverrideOutputName`、单元优先级、单元自定义命令和自定义 Makefile 路径；输出目录会先创建，清理只作用于构建目录中的已知产物。
- `Code::Blocks project (.cbp)` 导入，支持目标选择、源单元、编译/链接开关、虚拟文件夹、权重、常用编译器/链接器选项和输出名称。
- 测试夹具已覆盖 Code::Blocks 导入、工程输出目录、覆盖输出名和自定义 Makefile；`make -C macOS test`、`make -C macOS smoke` 和 `make -C macOS verify` 均已通过。
- GUI 冒烟会额外确认子程序的 stdin/stdout 都是 TTY，并验证在输入前输出的提示、标准输入和结果文本，调试器则单独验证 LLDB 管道交互。
- GUI 冒烟还会调整侧栏和输出区分隔尺寸并检查布局随设置变化；尺寸存入用户默认设置。
- 工程选项窗口的自动检查确认七个标签、单元列表、编辑未确认前仍保持原工程副本，并在确认后将修改写回兼容的 `.dev` 字段；交互式系统模态框未由此测试替代。

当前 DMG 已从该检查点重建并通过干净挂载验收。最新 SHA-256 为 `026b48b6d28fa6ae4a941f1f34fe9f313b6ff108615b5ddfc80b5a75b026fe12`。
