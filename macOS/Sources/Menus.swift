// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import UniformTypeIdentifiers

let supported = Set(
  """
  NewSource NewProject NewTemplate NewClass Open Save SaveAs SaveAll Close CloseAll CloseProject FileProperties ExportHTML ExportRTF Print Exit
  Undo Redo Cut Copy Paste SelectAll Comment Uncomment ToggleComment ToggleCommentInline DuplicateLine DeleteLine MoveSelUp MoveSelDown Indent Unindent Insert Toggle Goto
  Find FindAll Replace ReplaceAll SearchAgain RevSearchAgain Incremental GotoFunction GotoLine ProjectManager Statusbar ViewToDoList SwapHeaderSource
  ProjectNew ProjectAdd ProjectRemove ProjectOptions Compile Run CompRun Rebuild SyntaxCheck SyntaxCheckFile ExecParams ProjectMakeFile Clean Profile DeleteProfile GotoBreakPoint BreakPoint Debug StopExecute
  BrowserShowInherited AttachProcess ProjectSource BrowserViewIncludes BrowserViewCurrent BrowserViewProject BrowserViewAll BrowserGotoDeclaration BrowserGotoDefinition BrowserNewClass BrowserNewMember BrowserNewVar
  GotoDeclEditor GotoImplEditor HistoryClear SaveProjectAs ExportTex ExportProject PrintSU UnitRemove UnitRename UnitHeader UnitOpen UnitClose
  EditWatch WatchItem RemoveWatch ModifyWatch CloseAllButThis ProjectNewFolder ProjectRenameFolder ProjectRemoveFolder AbortCompilation NextIns StepIns MsgCopy MsgCopyAll MsgSelAll MsgSaveAll MsgClear ConsoleClose
  PackageManager PackageCheck CMD PowerShell Generic1CMD Generic2CMD Generic3CMD GenericSet MsgCut MsgPaste ShortenCompPaths
  Collapse UnCollapse SwapEditor ImportMSVC ImportCodeBlocks EnviroOptions ShowTips ConfigTools ConfigdevShortcuts CompOptions EditorOptions FormatCurrentFile FormatOptions FullScreen Next Prev Help About NextLine StepLine StepOver AddWatch CodeCompletion OpenFolder ShowBars AddToDo ViewCPU SkipFunction
  """.split(whereSeparator: { $0.isWhitespace }).map(String.init))

extension IDE {
  func menus() {
    let main = NSMenu()
    let app = NSMenu(title: "Dev-C++")
    main.addItem(withTitle: "Dev-C++", action: nil, keyEquivalent: "").submenu = app
    app.addItem(
      withTitle: "About Dev-C++", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      keyEquivalent: "")
    app.addItem(.separator())
    app.addItem(
      withTitle: "Hide Dev-C++", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    app.addItem(
      withTitle: "Quit Dev-C++", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    func add(_ menu: NSMenu, _ id: String, _ title: String = "") {
      let a = ui.actions[id]
      let item = NSMenuItem(
        title: title.isEmpty ? local(id, a?.name) : local(title), action: #selector(click(_:)),
        keyEquivalent: "")
      item.identifier = NSUserInterfaceItemIdentifier(id)
      item.target = self
      item.image = image(id)
      let code = shortcut(id)
      if (112...123).contains(code) {
        item.keyEquivalent = String(UnicodeScalar(0xf704 + code - 112)!)
        item.keyEquivalentModifierMask = []
      } else if code & 16384 != 0, (65...90).contains(code & 255),
        !["SwapHeaderSource", "ProjectOptions"].contains(id)
      {
        item.keyEquivalent = String(UnicodeScalar(code & 255)!).lowercased()
        item.keyEquivalentModifierMask = code & 8192 == 0 ? [.command] : [.command, .shift]
      }
      if id == "SaveAs" {
        item.keyEquivalent = "s"
        item.keyEquivalentModifierMask = [.option, .command, .shift]
      }
      menu.addItem(item)
    }
    func make(_ node: Interface.Item) -> NSMenu {
      let m = NSMenu(title: local(node.title))
      for child in node.children {
        if child.title == "-" {
          if m.items.last?.isSeparatorItem == false { m.addItem(.separator()) }
        } else if child.title == "Code::Blocks project" {
          // This upstream leaf uses an OnClick handler instead of a TAction.
          add(m, "ImportCodeBlocks", child.title)
        } else if supported.contains(child.action) {
          add(m, child.action, child.action == "PackageManager" ? "Package Manager" : "")
        } else if !child.children.isEmpty {
          let sub = make(child)
          if !sub.items.isEmpty {
            m.addItem(withTitle: local(child.title), action: nil, keyEquivalent: "").submenu = sub
          }
        }
      }
      while m.items.last?.isSeparatorItem == true { m.removeItem(at: m.items.count - 1) }
      return m
    }
    for node in ui.menus {
      let menu = make(node)
      switch node.title {
      case "File":
        add(menu, "OpenFolder")
        add(menu, "Reopen", "Reopen with Encoding…")
      case "Edit":
        add(menu, "CodeCompletion")
        add(menu, "AddToDo")
      case "Search":
        add(menu, "GotoDeclEditor")
        add(menu, "GotoImplEditor")
        add(menu, "Insight", "Code Insight")
      case "View":
        let browser = context([
          "BrowserViewCurrent", "BrowserViewProject", "BrowserViewAll", "BrowserViewIncludes",
          "BrowserShowInherited", "BrowserGotoDeclaration",
          "BrowserGotoDefinition", "BrowserNewClass", "BrowserNewMember", "BrowserNewVar",
        ])
        menu.addItem(withTitle: local("Classes"), action: nil, keyEquivalent: "").submenu = browser
        add(menu, "ShortenCompPaths")
        add(menu, "ShowBars")
        add(menu, "EOL", "Line Endings…")
      case "Window": add(menu, "CloseAllButThis")
      case "Project":
        add(menu, "ProjectSource")
        for key in ["ProjectNewFolder", "ProjectRenameFolder", "ProjectRemoveFolder"] {
          add(menu, key)
        }
        add(menu, "Make", "Run Makefile…")
      case "Execute":
        for id in [
          "NextLine", "StepLine", "StepOver", "SkipFunction", "NextIns", "StepIns", "AddWatch",
          "ViewCPU", "AttachProcess", "AbortCompilation", "ConsoleClose",
        ] {
          add(menu, id)
        }
      case "Tools":
        add(menu, "PackageCheck", "Verify Packages")
        add(menu, "Language", "Language")
        add(menu, "Shell", "Terminal (zsh)")
        for id in ["CMD", "PowerShell", "Generic1CMD", "Generic2CMD", "Generic3CMD", "GenericSet"] {
          add(menu, id)
        }
        add(menu, "CVS", "CVS…")
        for name in tools.keys.sorted() { add(menu, "tool:" + name, name) }
      case "Help": add(menu, "Licenses", "Licenses")
      default: break
      }
      main.addItem(withTitle: local(node.title), action: nil, keyEquivalent: "").submenu = menu
    }
    NSApp.mainMenu = main
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self, event.window === self.window else { return event }
      let mods = event.modifierFlags.intersection([.command, .option, .shift, .control])
      guard !mods.contains(.command), !mods.contains(.option),
        let scalar = event.charactersIgnoringModifiers?.uppercased().unicodeScalars.first
      else { return event }
      var code = Int(scalar.value)
      if code >= 0xf704 && code <= 0xf70f {
        code = code - 0xf704 + 112
      } else if !mods.contains(.control) {
        return event
      }
      if mods.contains(.control) && code == 68 && self.input.currentEditor() != nil {
        self.runner?.eof()
        return nil
      }
      code = [47: 191, 46: 190, 44: 188, 59: 186][code] ?? code
      if mods.contains(.control) { code += 16384 }
      if mods.contains(.shift) { code += 8192 }
      if let id = ui.actions.first(where: {
        supported.contains($0.key) && !$0.key.hasPrefix("Msg") && self.shortcut($0.key) == code
      })?.key {
        self.performAction(id)
        return nil
      }
      return event
    }
  }
  @objc func click(_ sender: AnyObject) {
    if let key = (sender as? NSMenuItem)?.identifier ?? (sender as? NSButton)?.identifier {
      performAction(key.rawValue)
    }
  }
  func performAction(_ key: String) {
    let fields = key.components(separatedBy: ":")
    let arg = fields.last ?? ""
    let i = Int(arg) ?? 0
    attempt {
      switch fields[0] {
      case "menu":
        NSApp.mainMenu?.items[i + 1].submenu?.popUp(
          positioning: nil, at: NSPoint(x: bar.subviews[i].frame.minX, y: 26), in: bar)
      case "tab": select(tabs[i])
      case "close": _ = close(tabs[i])
      case "side":
        sidebar = arg
        refreshSide()
      case "panel":
        if arg == "Close" {
          bottomHidden = true
          arrange()
        } else {
          switchChannel(arg)
        }
      case "unit": if let u = try project?.units[i] { try open(u.file) }
      case "symbol":
        let symbol = symbols.entries[i]
        if let url = symbol.file { try open(url) }
        selected?.goto(symbol.line)
      case "BrowserViewCurrent", "BrowserViewProject", "BrowserViewAll", "BrowserViewIncludes",
        "BrowserShowInherited", "BrowserGotoDeclaration",
        "BrowserGotoDefinition", "BrowserNewClass", "BrowserNewMember", "BrowserNewVar":
        try browserAction(key)
      case "break":
        select(tabs[Int(fields[1])!])
        selected?.goto(i)
      case "watch": try debugCommand("frame variable " + watches[i])
      case "CodeCompletion", "GotoDeclEditor", "GotoImplEditor", "Insight":
        if let selected { try insight(key, selected) }
      case "ProjectSource": try showProjectSource()
      case "AttachProcess": try attach()
      case "NewSource": newTab()
      case "NewProject": try newProject()
      case "NewTemplate":
        guard let project else { throw Problem("Open a project first.") }
        if try saveAll(), let name = prompt("Template name", project.name) {
          try ProjectTemplate.store(project, name: name)
        }
      case "NewClass":
        if let name = prompt("Class name"),
          name.range(of: #"^[A-Za-z_]\w*$"#, options: .regularExpression) != nil
        {
          newTab()
          selected?.text.insertText(
            "class \(name) {\npublic:\n\t\(name)() = default;\n};\n",
            replacementRange: NSRange(location: 0, length: 0))
        }
      case "ImportMSVC":
        let panel = NSOpenPanel()
        panel.title = "Visual C++ (.dsp / .vcxproj)"
        guard panel.runModal() == .OK, let file = panel.url else { return }
        let incoming = try MSProject(file)
        var choice = incoming.configurations.first ?? ""
        if incoming.configurations.count > 1 {
          guard let index = choose("Configuration", incoming.configurations) else { return }
          choice = incoming.configurations[index]
        }
        if let dest = pick(file.deletingPathExtension().lastPathComponent + ".dev") {
          let imported = try incoming.convert(dest, configuration: choice)
          try open(imported.url)
        }
      case "ImportCodeBlocks":
        let panel = NSOpenPanel()
        panel.title = "Code::Blocks project (.cbp)"
        panel.allowedContentTypes = [UTType(filenameExtension: "cbp") ?? .data]
        guard panel.runModal() == .OK, let file = panel.url else { return }
        let incoming = try CodeBlocksProject(file)
        var choice = incoming.configurations.first ?? ""
        if incoming.configurations.count > 1 {
          guard let index = choose("Build target", incoming.configurations) else { return }
          choice = incoming.configurations[index]
        }
        if let dest = pick(file.deletingPathExtension().lastPathComponent + ".dev") {
          let imported = try incoming.convert(dest, configuration: choice)
          try open(imported.url)
        }
      case "Open":
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        if p.runModal() == .OK { for file in p.urls { try open(file) } }
      case "OpenFolder":
        if let f = selected?.url { NSWorkspace.shared.activateFileViewerSelecting([f]) }
      case "Save", "SaveAs": if let t = selected { _ = try save(t, as: key == "SaveAs") }
      case "SaveAll": _ = try saveAll()
      case "Close": if let t = selected { _ = close(t) }
      case "CloseAll", "CloseProject": _ = closeAll()
      case "Exit": NSApp.terminate(nil)
      case "Next", "Prev":
        if let idx = tabs.firstIndex(where: { $0 === selected }) {
          select(tabs[(idx + tabs.count + (key == "Next" ? 1 : -1)) % tabs.count])
        }
      case "Collapse", "UnCollapse":
        if let selected { selected.folding.set(key == "Collapse", in: selected) }
      case "SwapEditor":
        guard let tab = selected else { return }
        if rightTab === tab {
          rightTab = nil
        } else {
          if tabs.count == 1 { newTab() }
          rightTab = tab
        }
        select(tab)
      case "ProjectManager":
        sideHidden.toggle()
        arrange()
      case "Statusbar":
        statusHidden.toggle()
        arrange()
      case "ShowBars":
        barsHidden.toggle()
        arrange()
      case "FullScreen": window.toggleFullScreen(nil)
      case "ProjectNew", "ProjectAdd", "ProjectRemove", "ProjectOptions": try projectAction(key)
      case "Compile", "CompRun", "Run", "Debug", "SyntaxCheck", "SyntaxCheckFile", "Clean",
        "Rebuild", "ProjectMakeFile", "Profile", "DeleteProfile":
        try build(key)
      case "CMD", "PowerShell", "Generic1CMD", "Generic2CMD", "Generic3CMD", "GenericSet", "CVS":
        try console(key)
      case "ShortenCompPaths":
        defaults.set(!defaults.bool(forKey: "shortPaths"), forKey: "shortPaths")
      case "HistoryClear":
        NSDocumentController.shared.clearRecentDocuments(nil)
        welcomeScreen()
      case "recent":
        let files = NSDocumentController.shared.recentDocumentURLs
        if files.indices.contains(i) { try open(files[i]) }
      case "EnviroOptions": environment()
      case "ShowTips": try tip()
      case "PrintSU": NSPageLayout().runModal(with: NSPrintInfo.shared)
      case "SaveProjectAs":
        if let project, let file = pick(project.url.lastPathComponent) {
          self.project = try project.copy(to: file)
          refresh(true)
        }
      case "ExportProject", "ExportTex": try export(key)
      case "ProjectNewFolder", "ProjectRenameFolder", "ProjectRemoveFolder", "UnitOpen",
        "UnitClose", "UnitHeader", "UnitRename", "UnitFolder", "UnitRemove":
        try treeAction(fields[0], i)
      case "WatchItem", "EditWatch", "ModifyWatch", "RemoveWatch": try watchAction(fields[0], i)
      case "MsgCut": (input.currentEditor() as? NSTextView)?.cut(nil)
      case "MsgPaste":
        window.makeFirstResponder(input)
        (input.currentEditor() as? NSTextView)?.paste(nil)
      case "MsgCopy", "MsgCopyAll", "MsgSelAll", "MsgSaveAll", "MsgClear": try reportAction(key)
      case "CloseAllButThis":
        for t in tabs.reversed() where t !== selected { if !close(t) { break } }
      case "ConsoleClose":
        bottomHidden = true
        arrange()
      case "NextIns":
        try debugCommand(lastBuild?.windows == true ? "nexti" : "thread step-inst-over")
      case "StepIns": try debugCommand(lastBuild?.windows == true ? "stepi" : "thread step-inst")
      case "StopExecute", "AbortCompilation": runner?.stop()
      case "ExecParams":
        if let s = prompt("Parameters", runArguments ?? project?.get("CommandLine") ?? "") {
          runArguments = s
        }
      case "NextLine": try debugCommand("next")
      case "StepLine": try debugCommand("step")
      case "StepOver": try debugCommand("continue")
      case "SkipFunction": try debugCommand("finish")
      case "ViewCPU":
        try debugCommand(
          lastBuild?.windows == true
            ? "info registers\ndisassemble" : "register read\ndisassemble --frame")
      case "AddWatch":
        if let w = prompt("Variable"), !w.isEmpty {
          watches.append(w)
          sidebar = "Debug"
          refreshSide()
          if debugMode { try debugCommand("frame variable " + w) }
        }
      case "Make", "Shell", "FormatCurrentFile": try external(key)
      case "FormatOptions", "CompOptions":
        let k = key == "CompOptions" ? "flags" : "style"
        if let s = prompt(
          k == "flags" ? "Clang options" : "AStyle options",
          defaults.string(forKey: k) ?? (k == "flags" ? "" : "--style=java"))
        {
          defaults.set(s, forKey: k)
        }
      case "EditorOptions":
        if let n = prompt("Font size (9–48)"), let size = Int(n), (9...48).contains(size) {
          defaults.set(size, forKey: "font")
          for t in tabs {
            t.text.font = .monospacedSystemFont(ofSize: CGFloat(size), weight: .regular)
          }
        }
      case "PackageManager", "PackageCheck": try packageManager(key == "PackageCheck")
      case "ConfigTools": try configureTools()
      case "ConfigdevShortcuts": try configureKeys()
      case "tool": try runTool(String(key.dropFirst(5)))
      case "Language":
        if let lang = choose("Language / 界面语言", ["简体中文", "English"]) {
          defaults.set(lang == 0 ? "zh" : "en", forKey: "language")
          bar.subviews.forEach { $0.removeFromSuperview() }
          menus()
          toolbar()
          refresh(true)
          switchChannel(channel)
        }
      case "About": NSApp.orderFrontStandardAboutPanel(nil)
      case "Help", "Licenses":
        NSWorkspace.shared.open(
          resources.appendingPathComponent(key == "Help" ? "PORTING.md" : "Licenses"))
      default: if let t = selected { try edit(key, t) }
      }
    }
  }
}
