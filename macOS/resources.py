# SPDX-License-Identifier: GPL-2.0-or-later
"""Translate the original VCL menu and action list at build time."""
import json, re, shutil, sys
from pathlib import Path
out = Path(sys.argv[1])
src = Path(__file__).resolve().parents[1]/'Source'
dfm = (src/'main.dfm').read_text(errors='replace')
icons = re.findall(r"IconName = '([^']+)'", (src/'DataFrm.dfm').read_text(errors='replace'))
actions = {}
for key, body in re.findall(r'object (\w+): TAction\n(.*?)\n    end',dfm,re.S):
    props = dict(re.findall(r'^      (\w+) = (.+)$',body,re.M))
    idx = int(props.get('ImageIndex',-1))
    icon = icons[idx] if idx >= 0 else ''
    name = props.get('Caption',key[3:]).strip("'").replace('&','')
    actions[key[3:]] = dict(name=name, icon=icon, shortcut=int(props.get('ShortCut',0)))
    if icon: shutil.copy(src/'Images'/'SVG Icons'/(icon+'.svg'),out)
menus = []
stack = [menus]
for line in dfm.split('object MainMenu: TMainMenu',1)[1].split('\n  end',1)[0].splitlines():
    s = line.strip()
    if s.startswith('object '):
        item = dict(title='',action='',children=[])
        stack[-1].append(item)
        stack.append(item['children'])
    elif s == 'end': stack.pop()
    elif s.startswith('Caption = '): stack[-2][-1]['title'] = s[10:].strip("'").replace('&','')
    elif s.startswith('Action = act'): stack[-2][-1]['action'] = s[12:]
assert len(menus) == 10 and len(actions) == 151
(out/'interface.json').write_text(json.dumps(dict(menus=menus,actions=actions),indent=2))
# Follow LoadText in main.pas instead of depending on positional menu indices.
ids = dict(re.findall(r'(?m)^\s*(ID_\w+)\s*=\s*(\d+);',(src/'LangIDs.inc').read_text(errors='replace')))
translations = dict(re.findall(r'(?m)^(\d+)=(.*)$',(src.parent/'Lang/Chinese.lng').read_text(encoding='gb18030', errors='replace')))
assignments = re.findall(r'(?im)^\s*act(\w+)\.Caption\s*:=\s*Lang\[(\w+)\]',(src/'main.pas').read_text(errors='replace'))
zh = {key:translations[ids[symbol]].replace('&','') for key,symbol in assignments if symbol in ids and ids[symbol] in translations}
zh.update({'File':'文件','Edit':'编辑','Search':'搜索','View':'视图','Project':'项目','Execute':'运行','Tools':'工具','Window':'窗口','Help':'帮助','New':'新建','Export':'导出','Classes':'类','Debug':'调试','Compiler':'编译器','Resources':'资源','Compile Log':'编译日志','Find Results':'查找结果','Console':'控制台','Close':'关闭','Language':'界面语言…','Open Files':'打开的文件','Run Makefile…':'运行 Makefile…','Licenses':'开源许可','Terminal (zsh)':'终端 (zsh)','Line Endings…':'换行符…','Reopen with Encoding…':'按指定编码重新打开…'})
zh.update({'UnitFolder':'移动到文件夹…','Code Insight':'代码提示','NextIns':'下一条指令','StepIns':'进入指令','BrowserViewAll':'所有文件','BrowserViewCurrent':'当前文件','BrowserViewProject':'工程文件','ConsoleClose':'关闭控制台','AbortCompilation':'终止编译','GotoDeclEditor':'跳转到声明','GotoImplEditor':'跳转到定义','Undo':'撤销','Redo':'重做','FileProperties':'文件属性','Incremental':'增量查找'})
zh.update({'Change Theme':'更改主题','Change Font':'更改字体','Change Language':'更改语言','New Document':'新建文档','Open Document':'打开文档','Options':'选项','Version':'版本','Documentation':'查看文档','Recent Files':'最近文件','WELCOME':'欢迎使用','EnviroOptions':'环境选项…'})
zh.update({'Import':'导入','Package Manager':'软件包管理器','Verify Packages':'检查已安装的软件包','ProjectSource':'项目源码','GenericSet':'设置自定义控制台…','PowerShell':'PowerShell','BrowserViewIncludes':'系统头文件','BrowserShowInherited':'显示继承成员','AttachProcess':'附加进程…','ShortenCompPaths':'缩短编译路径'})
zh.update({'Editor Options':'编辑器选项','Editor font':'编辑器字体','Font size':'字体大小','Tab width':'制表符宽度','Auto indent':'自动缩进','Indent after brace':'在花括号后增加缩进','Use tab characters':'使用制表符','Show editor gutter':'显示编辑器边栏','Show line numbers':'显示行号','Trim trailing spaces on save':'保存时删除行尾空格','Create file backups':'创建文件备份'})
zh.update({'C compiler':'C 编译器','C++ compiler':'C++ 编译器','Linker (optional)':'链接器（可选）','Make':'Make','Debugger':'调试器','Profiler':'性能分析器','Language server':'语言服务器','Additional compiler flags':'附加编译器选项','Compiler Options':'编译器选项','These settings apply to native macOS projects.':'这些设置用于 macOS 原生工程。','Use absolute executable paths. Leave Linker empty to select the C or C++ compiler automatically.':'请输入可执行文件的绝对路径。链接器留空时自动使用 C 或 C++ 编译器。'})
zh.update({'Default encoding':'默认编码'})
zh.update({'Project Defaults':'项目默认设置','Default to C++ for new projects':'新建项目默认使用 C++','Minimize on Run':'运行时最小化','Recent files on welcome page':'欢迎页最近文件数量'})
zh.update({'Enable editor autosave':'启用编辑器自动保存','Autosave interval (minutes)':'自动保存间隔（分钟）','Autosave files':'自动保存文件范围','Autosave filename mode':'自动保存文件名模式','Current file':'当前文件','All open files':'所有已打开文件','Project files':'项目文件','Overwrite original':'覆盖原文件','Unix timestamp copy':'另存为 Unix 时间戳副本','Date and time copy':'另存为日期时间副本'})
zh.update({'New class':'新建类','Class name':'类名称','Constructor arguments':'构造函数参数','Create constructor':'创建构造函数','Create destructor':'创建析构函数','Inherit from a base class':'继承基类','Base class':'基类名称','Inheritance access':'继承访问级别','Base header':'基类头文件','Add generated files to the open project':'将生成的文件添加到当前项目','Choose folder…':'选择文件夹…','Create':'创建','Enter a valid C++ class identifier.':'请输入有效的 C++ 类标识符。','Enter a valid base class name.':'请输入有效的基类名称。','Enter the base class name.':'请输入基类名称。','A generated class file already exists.':'类文件已存在。','Open a project before adding generated class files.':'添加生成文件前请先打开项目。'})
zh.update({'New member function':'新建成员函数','Implement in class':'所属类','Return type':'返回类型','Function name':'函数名称','Arguments':'参数','Access scope':'访问级别','Static':'静态','Virtual':'虚函数','Pure virtual':'纯虚函数','Inline in header':'在头文件内联实现','Add TODO comment':'添加 TODO 注释','A source/header pair is required unless the member is inline or pure virtual.':'除内联或纯虚函数外，需有对应的源文件和头文件。','A member cannot be both static and virtual.':'成员函数不能同时为静态和虚函数。','A pure virtual member cannot have an inline body.':'纯虚函数不能带内联函数体。','Open a header containing a class first.':'请先打开包含类定义的头文件。','Invalid member function declaration.':'成员函数声明无效。','Class definition not found in the selected header.':'所选头文件中找不到类定义。','No matching implementation file found beside the class header.':'未找到与类头文件对应的实现文件。','Could not open the class header.':'无法打开类头文件。'})
zh.update({'New variable':'新建成员变量','Variable type':'变量类型','Variable name':'变量名称','Getter name':'读取函数名称','Setter name':'写入函数名称','Create member function to read from this variable':'创建读取该变量的成员函数','Create member function to write to this variable':'创建写入该变量的成员函数','Inline getter in header':'在头文件内联实现读取函数','Inline setter in header':'在头文件内联实现写入函数','Non-inline accessors are added to the matching source file.':'非内联访问函数将添加到对应源文件。','Invalid C++ member variable declaration.':'C++ 成员变量声明无效。','Invalid getter or setter name.':'读取或写入函数名称无效。','A matching source file is required for non-inline accessors.':'非内联访问函数需要对应的源文件。','The selected header was not modified.':'所选头文件未能修改。','Choose a class to receive the new variable.':'请选择要添加变量的类。'})
(out/'zh.json').write_text(json.dumps(zh,ensure_ascii=False,indent=2))

# An accessible inventory, not a claim of behavioural equivalence.
port = Path(__file__).parent / 'Sources/Menus.swift'
routed = set(port.read_text().split('"""')[1].split())
# A few macOS commands are explicit native routes for upstream click handlers
# that have no TAction entry in the VCL action list.
native = {'ImportCodeBlocks'}
assert (routed - native) <= actions.keys()
states = {'BrowserAddFolder':'No OnExecute in DFM','BrowserRenameFolder':'No OnExecute in DFM','BrowserRemoveFolder':'No OnExecute in DFM','Donate':'Hidden; no OnExecute in DFM','RunTests':'Disabled; macOS tests run via make'}
rows = ['Action\tWindows caption\tVCL shortcut code\tNative routing (not parity)\tWindows baseline notes']
for name, props in actions.items():
    status = 'mapped' if name in routed else 'not mapped by ID'
    rows.append(f"act{name}\t{props['name']}\t{props['shortcut']}\t{status}\t{states.get(name,'')}")
(out/'Actions.tsv').write_text('\n'.join(rows)+'\n')
