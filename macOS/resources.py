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
