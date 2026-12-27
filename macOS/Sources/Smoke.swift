// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func smoke() {
    attempt {
      let url = URL(fileURLWithPath: CommandLine.arguments.last!)
      try editorInputSmoke()
      window.displayIfNeeded()
      let welcomeImage = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
      root.cacheDisplay(in: root.bounds, to: welcomeImage)
      try welcomeImage.representation(using: .png, properties: [:])!.write(
        to: url.deletingLastPathComponent().appendingPathComponent("welcome.png"))
      guard
        let newButton = welcome.subviews.first?.subviews.first(where: {
          $0.identifier?.rawValue == "NewSource"
        }) as? NSButton
      else { throw Problem("Welcome screen") }
      newButton.performClick(nil)
      guard selected != nil && welcome.isHidden else { throw Problem("Welcome → editor") }
      performAction("Close")
      guard !welcome.isHidden else { throw Problem("Editor → welcome") }
      print("PASS: welcome, create, close")
      try open(url)
      guard let tab = selected, tab.url != nil else { throw Problem("No editor") }
      try shiftClickHeaderSmoke(restore: tab)
      try fontZoomSmoke(tab)
      try projectOptionsSmoke()
      try splitterSmoke()
      try classWizardSmoke(restore: tab)
      let savedGutterSetting = defaults.object(forKey: "showGutter")
      let savedFontSetting = defaults.object(forKey: "font")
      let savedTrimSetting = defaults.object(forKey: "trimTrailingSpaces")
      let savedBackupSetting = defaults.object(forKey: "backupFiles")
      defaults.set(false, forKey: "showGutter")
      applyEditorPreferences()
      guard tab.gutter.isHidden && tab.gutter.frame.width == 0 else {
        throw Problem("Editor gutter preference was not applied")
      }
      defaults.set(18, forKey: "font")
      applyEditorPreferences()
      guard tab.text.font?.pointSize == 18 else { throw Problem("Editor font preference") }
      if let savedGutterSetting {
        defaults.set(savedGutterSetting, forKey: "showGutter")
      } else {
        defaults.removeObject(forKey: "showGutter")
      }
      if let savedFontSetting {
        defaults.set(savedFontSetting, forKey: "font")
      } else {
        defaults.removeObject(forKey: "font")
      }
      applyEditorPreferences()
      guard !tab.gutter.isHidden && tab.gutter.frame.width == 54 else {
        throw Problem("Editor gutter preference reset")
      }
      let saveFolder = FileManager.default.temporaryDirectory.appendingPathComponent(
        "DevCpp-editor-options-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: saveFolder, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: saveFolder) }
      let saveFile = saveFolder.appendingPathComponent("preferences.cpp")
      try "original\n".write(to: saveFile, atomically: true, encoding: .utf8)
      let saveTab = Tab(SourceText(""), saveFile)
      saveTab.text.string = "saved with spaces   \n"
      saveTab.dirty = true
      defaults.set(true, forKey: "trimTrailingSpaces")
      defaults.set(true, forKey: "backupFiles")
      guard try save(saveTab),
        try String(contentsOf: saveFile, encoding: .utf8) == "saved with spaces\n",
        try String(contentsOf: saveFile.appendingPathExtension("bak"), encoding: .utf8)
          == "original\n"
      else { throw Problem("Editor save preferences") }
      let savedAutoSaveFilter = defaults.object(forKey: "autoSaveFilter")
      let savedAutoSaveMode = defaults.object(forKey: "autoSaveMode")
      let savedAutoSaveEnabled = defaults.object(forKey: "autoSaveEnabled")
      let savedAutoSaveInterval = defaults.object(forKey: "autoSaveInterval")
      let previousSelection = selected
      selected = saveTab
      saveTab.text.string = "snapshot   \n"
      defaults.set(0, forKey: "autoSaveFilter")
      defaults.set(1, forKey: "autoSaveMode")
      let epoch = Date(timeIntervalSince1970: 0)
      try autoSave(at: epoch)
      guard
        try String(
          contentsOf: saveFolder.appendingPathComponent("preferences.0.cpp"), encoding: .utf8)
          == "snapshot   \n"
      else { throw Problem("Unix timestamp autosave output") }
      defaults.set(2, forKey: "autoSaveMode")
      try autoSave(at: epoch)
      let formattedCopy = EditorPreferences.autoSaveURL(for: saveFile, mode: 2, at: epoch)!
      guard
        try String(contentsOf: formattedCopy, encoding: .utf8) == "snapshot   \n"
      else { throw Problem("Formatted timestamp autosave output") }
      selected = previousSelection
      if let savedAutoSaveFilter {
        defaults.set(savedAutoSaveFilter, forKey: "autoSaveFilter")
      } else {
        defaults.removeObject(forKey: "autoSaveFilter")
      }
      if let savedAutoSaveMode {
        defaults.set(savedAutoSaveMode, forKey: "autoSaveMode")
      } else {
        defaults.removeObject(forKey: "autoSaveMode")
      }
      defaults.set(1, forKey: "autoSaveInterval")
      defaults.set(true, forKey: "autoSaveEnabled")
      configureAutoSave()
      guard autoSaveTimer?.isValid == true else { throw Problem("Autosave timer enable") }
      defaults.set(false, forKey: "autoSaveEnabled")
      configureAutoSave()
      guard autoSaveTimer == nil else { throw Problem("Autosave timer disable") }
      if let savedAutoSaveEnabled {
        defaults.set(savedAutoSaveEnabled, forKey: "autoSaveEnabled")
      } else {
        defaults.removeObject(forKey: "autoSaveEnabled")
      }
      if let savedAutoSaveInterval {
        defaults.set(savedAutoSaveInterval, forKey: "autoSaveInterval")
      } else {
        defaults.removeObject(forKey: "autoSaveInterval")
      }
      configureAutoSave()
      if let savedTrimSetting {
        defaults.set(savedTrimSetting, forKey: "trimTrailingSpaces")
      } else {
        defaults.removeObject(forKey: "trimTrailingSpaces")
      }
      if let savedBackupSetting {
        defaults.set(savedBackupSetting, forKey: "backupFiles")
      } else {
        defaults.removeObject(forKey: "backupFiles")
      }
      let savedDefaultEncoding = defaults.object(forKey: "defaultEncoding")
      defaults.set(7, forKey: "defaultEncoding")
      let encodingTab = selected
      newTab()
      guard selected?.doc.format == 7 else { throw Problem("Default document encoding") }
      if let current = selected {
        current.dirty = false
        _ = close(current)
      }
      if let encodingTab { select(encodingTab) }
      if let savedDefaultEncoding {
        defaults.set(savedDefaultEncoding, forKey: "defaultEncoding")
      } else {
        defaults.removeObject(forKey: "defaultEncoding")
      }
      print("PASS: editor options, trimming, backups and autosave")
      guard NSApp.mainMenu?.items[1].title == local("File"), !local("Compile").isEmpty else {
        throw Problem("Menu resources")
      }
      performAction("NewSource")
      guard let scratch = selected, scratch !== tab else { throw Problem("New tab") }
      try commentShortcutSmoke(scratch.text)
      scratch.text.insertText("// 你好\n", replacementRange: NSRange(location: 0, length: 0))
      guard scratch.dirty, scratch.lineStarts.count == 2 else { throw Problem("Edit event") }
      scratch.text.insertText(
        "struct Base { int height; };\nstruct Child : public Base {};",
        replacementRange: scratch.text.string.full)
      performAction("BrowserShowInherited")
      guard symbols.entries.contains(where: { $0.name.contains("Base::height") }) else {
        throw Problem("Inherited field missing")
      }
      performAction("BrowserShowInherited")
      performAction("SwapEditor")
      guard
        tab.scroll.superview != nil && scratch.scroll.superview != nil
          && scratch.scroll.frame.minX > tab.scroll.frame.maxX
      else { throw Problem("Split editor") }
      scratch.dirty = false
      performAction("Close")
      guard selected === tab else { throw Problem("Tab switch") }
      let before = tab.text.string
      performAction("Collapse")
      guard !tab.folding.spans.isEmpty && tab.text.string == before && !tab.dirty else {
        throw Problem("Folding changed text")
      }
      performAction("UnCollapse")
      print("PASS: split editor and non-destructive folding")
      performAction("BrowserViewProject")
      guard symbols.entries.contains(where: { $0.name == "main" }) else {
        throw Problem("Project symbol not indexed")
      }
      performAction("side:Project")
      tab.goto(4)
      performAction("BreakPoint")
      guard tab.stops.contains(4), image("Compile") != nil else {
        throw Problem("Missing UI resources or breakpoint")
      }
      window.displayIfNeeded()
      let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
      root.cacheDisplay(in: root.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])!.write(
        to: url.deletingLastPathComponent().appendingPathComponent("window.png"))
      DispatchQueue.main.asyncAfter(deadline: .now() + 90) {
        self.runner?.stop()
        print("FAIL: timeout", self.logs)
        exit(1)
      }
      guard
        let compile = bar.subviews.first(where: { $0.identifier?.rawValue == "CompRun" })
          as? NSButton
      else { throw Problem("Missing compile and run button") }
      try withUnrelatedDraft { compile.performClick(nil) }
    }
  }

  private func commentShortcutSmoke(_ view: CodeView) throws {
    guard window.makeFirstResponder(view) else { throw Problem("Editor focus for Shift+/") }
    func pressSlash(repeated: Bool = false) throws {
      guard let event = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [.shift],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, characters: "?", charactersIgnoringModifiers: "?", isARepeat: repeated,
        keyCode: 44)
      else { throw Problem("Cannot create Shift+/ event") }
      window.sendEvent(event)
    }
    let prefix = "int main(){\n"
    let block = "\t// 原注释 🧪\n    cin >> n;\n\n\t \n\t\tfor (;;) {}\n"
    let suffix = "    return 0;\n}"
    let original = prefix + block + suffix
    view.insertText(original, replacementRange: view.string.full)
    // Start partway through the first line, ending at column zero of the next statement.
    view.setSelectedRange(NSRange(location: prefix.ns.length + 2, length: block.ns.length - 2))
    try pressSlash()
    let commented = "\t// // 原注释 🧪\n    // cin >> n;\n\n\t \n\t\t// for (;;) {}\n"
    try pressSlash(repeated: true)
    guard view.string == prefix + commented + suffix,
      view.string.ns.substring(with: view.selectedRange()) == commented
    else { throw Problem("Shift+/ must comment exactly the selected lines") }
    try pressSlash()
    guard view.string == original else { throw Problem("Shift+/ must restore the original code") }
    view.setSelectedRange(NSRange(location: view.string.ns.length, length: 0))
    try pressSlash()
    guard view.string == original + "?" else { throw Problem("Shift+/ without selection") }
    view.insertText("// {", replacementRange: view.string.full)
    view.setSelectedRange(view.string.full)
    try pressSlash()
    guard view.string == "{" else { throw Problem("Uncommenting must not insert a closing brace") }
    view.insertText("", replacementRange: view.string.full)
    print("PASS: Shift+/ comments and restores selected lines, preserves normal question marks")
  }

  private func withUnrelatedDraft(_ startBuild: () -> Void) throws {
    guard let source = selected, let file = source.url else { throw Problem("Missing build input") }
    source.text.insertText("\n// edited before build\n", replacementRange: NSRange(
      location: source.text.string.ns.length, length: 0))
    newTab()
    guard let draft = selected, draft !== source else { throw Problem("Missing untitled tab") }
    let content = "// unfinished draft"
    draft.text.insertText(content, replacementRange: draft.text.selectedRange())
    select(source)
    startBuild()
    guard selected === source, !source.dirty,
      try String(contentsOf: file, encoding: .utf8).contains("// edited before build"),
      draft.url == nil, draft.dirty, draft.text.string == content
    else { throw Problem("Compile must save the active input and preserve the unrelated draft") }
    draft.dirty = false
    _ = close(draft)
    print("PASS: \(project == nil ? "single-file" : "project") compile leaves untitled draft untouched")
  }

  func editorInputSmoke() throws {
    let saved = ["autoIndent", "addIndent", "useTabs", "tabWidth", "font"].map {
      ($0, defaults.object(forKey: $0))
    }
    defer {
      for (key, value) in saved {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
      }
    }
    defaults.set(true, forKey: "autoIndent")
    defaults.set(true, forKey: "addIndent")
    defaults.set(true, forKey: "useTabs")
    defaults.set(4, forKey: "tabWidth")
    defaults.set(19, forKey: "font")
    try nestedIndentSmoke()

    for (opener, pair) in [("{", "{}"), ("[", "[]"), ("(", "()"), ("\"", "\"\""), ("'", "''")] {
      let editor = CodeView(frame: NSRect(x: 0, y: 0, width: 300, height: 120))
      editor.insertText(opener, replacementRange: NSRange(location: 0, length: 0))
      guard editor.string == pair, editor.selectedRange().location == 1 else {
        throw Problem("Auto-pair insertion for \(opener)")
      }
    }

    let braces = CodeView(frame: NSRect(x: 0, y: 0, width: 300, height: 120))
    braces.insertText("{", replacementRange: NSRange(location: 0, length: 0))
    braces.insertNewline(nil)
    guard braces.string == "{\n\t\n}" && braces.selectedRange().location == 3 else {
      throw Problem("Opening and closing brace indentation")
    }
    let nested = CodeView(frame: NSRect(x: 0, y: 0, width: 300, height: 120))
    nested.string = "\t\t"
    nested.setSelectedRange(NSRange(location: nested.string.ns.length, length: 0))
    nested.insertText("}", replacementRange: nested.selectedRange())
    guard nested.string == "\t}" else { throw Problem("Typed closing brace outdent") }

    var zoomSteps = 0
    let zoom = CodeView(frame: NSRect(x: 0, y: 0, width: 300, height: 120))
    zoom.zoomFont = { zoomSteps += $0 }
    guard zoom.zoomFromShiftScroll(deltaY: 1) else { throw Problem("Shift-scroll font zoom") }
    zoom.accumulateMagnification(0.08)
    guard zoomSteps == 2 else { throw Problem("Trackpad magnification font zoom") }
    print("PASS: paired delimiters, brace indentation, shift-scroll and pinch zoom")
  }

  private func nestedIndentSmoke() throws {
    // Start with four literal spaces, then create two nested blocks using the editor.
    let tab = Tab(SourceText("int main(){\n    for (;;)\n    return 0;\n}"), nil)
    let view = tab.text
    view.setSelectedRange(NSRange(location: NSMaxRange(view.string.ns.range(of: "for (;;)")), length: 0))
    for body in ["for (;;)", "if (ready)"] {
      view.insertText("{", replacementRange: view.selectedRange())
      view.insertNewline(nil)
      view.insertText(body, replacementRange: view.selectedRange())
    }
    let expected = "int main(){\n    for (;;){\n    \tfor (;;){\n    \t\tif (ready)\n    \t}\n    }\n    return 0;\n}"
    guard view.string == expected, let layout = view.layoutManager, let container = view.textContainer else {
      throw Problem("Nested loop text or closing brace alignment")
    }
    for size in [19, 24] {
      if size != 19 {
        defaults.set(size, forKey: "font")
        let font = EditorPreferences.font()
        view.applyTextStyle(font: font, paragraph: EditorPreferences.paragraphStyle(for: font))
      }
      layout.ensureLayout(for: container)
      let interval = ("    " as NSString).size(withAttributes: [.font: view.font!]).width
      func x(_ index: Int) -> CGFloat {
        layout.location(forGlyphAt: layout.glyphIndexForCharacter(at: index)).x
      }
      let levels = [0, 1, 2, 3, 2, 1, 1, 0]
      for (row, level) in levels.enumerated() {
        let start = tab.lineStarts[row]
        let offset = view.string.ns.substring(from: start).prefix { $0 == " " || $0 == "\t" }.count
        guard abs(x(start + offset) - x(0) - CGFloat(level) * interval) < 0.5 else {
          throw Problem("Incorrect visual tab width at line \(row + 1), font \(size)")
        }
      }
    }
    print("PASS: mixed spaces and tabs align at nested loop levels before and after zoom")
  }

  func shiftClickHeaderSmoke(restore original: Tab) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
      "DevCpp-header-click-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = folder.appendingPathComponent("include test.cpp")
    let header = folder.appendingPathComponent("header test.h")
    try "#pragma once\n".write(to: header, atomically: true, encoding: .utf8)
    newTab(SourceText("#include \"header test.h\"\n"), file: source)
    guard let sourceTab = selected else { throw Problem("Temporary source tab did not open") }
    let pathRange = sourceTab.text.string.ns.range(of: "header test.h")
    guard pathRange.location != NSNotFound,
      let container = sourceTab.text.textContainer,
      let layout = sourceTab.text.layoutManager
    else { throw Problem("Include token is not laid out") }
    layout.ensureLayout(for: container)
    let glyphRange = layout.glyphRange(forCharacterRange: pathRange, actualCharacterRange: nil)
    let tokenRect = layout.boundingRect(forGlyphRange: glyphRange, in: container)
    let localPoint = NSPoint(
      x: tokenRect.midX + sourceTab.text.textContainerOrigin.x,
      y: tokenRect.midY + sourceTab.text.textContainerOrigin.y)
    let windowPoint = sourceTab.text.convert(localPoint, to: nil)
    guard let click = NSEvent.mouseEvent(
      with: .leftMouseDown, location: windowPoint, modifierFlags: [.shift],
      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
      context: nil, eventNumber: 1, clickCount: 1, pressure: 1)
    else { throw Problem("Could not create Shift-click event") }
    sourceTab.text.mouseDown(with: click)
    guard selected?.url?.standardizedFileURL == header.standardizedFileURL,
      tabs.contains(where: { $0.url?.standardizedFileURL == header.standardizedFileURL })
    else { throw Problem("Shift-click did not open the header as a tab") }
    for tab in tabs.reversed() where tab.url == source || tab.url == header {
      guard close(tab) else { throw Problem("Temporary header tab would not close") }
    }
    select(original)
    print("PASS: shift-click include opens its header tab")
  }

  func fontZoomSmoke(_ tab: Tab) throws {
    let original = EditorPreferences.integer("font", default: 14, in: defaults)
    tab.text.zoomFromShiftScroll(deltaY: 1)
    guard tab.text.font?.pointSize == CGFloat(min(original + 1, 48)) else {
      throw Problem("Shift-scroll did not change editor font size")
    }
    tab.text.accumulateMagnification(-0.08)
    guard tab.text.font?.pointSize == CGFloat(original) else {
      throw Problem("Pinch did not restore editor font size")
    }
    print("PASS: font zoom updates all editor layout")
  }

  func classWizardSmoke(restore original: Tab) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
      "DevCpp-class-wizard-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let originalProject = project
    let base = folder.appendingPathComponent("SmokeBase.h")
    try "class SmokeBase { public: virtual ~SmokeBase() = default; };\n".write(
      to: base, atomically: true, encoding: .utf8)
    let header = folder.appendingPathComponent("SmokeWidget.h")
    let source = folder.appendingPathComponent("SmokeWidget.cpp")
    try createClass(
      ClassBlueprint(
        name: "SmokeWidget", arguments: "int value", baseName: "SmokeBase",
        baseHeader: "SmokeBase.h", access: "public", constructor: true, destructor: true),
      headerURL: header, sourceURL: source, addToProject: false)
    guard FileManager.default.fileExists(atPath: header.path),
      FileManager.default.fileExists(atPath: source.path),
      tabs.contains(where: { $0.url == header }), tabs.contains(where: { $0.url == source }),
      selected?.url == source
    else { throw Problem("Class wizard did not create/open its files") }
    for tab in tabs.reversed() where tab.url == header || tab.url == source {
      guard close(tab) else { throw Problem("Class wizard files were unexpectedly modified") }
    }

    var temporaryProject = DevProject(
      new: folder.appendingPathComponent("WizardProject.dev"), type: 1, cpp: true)
    try temporaryProject.save()
    project = temporaryProject
    let projectHeader = folder.appendingPathComponent("ProjectWidget.h")
    let projectSource = folder.appendingPathComponent("ProjectWidget.cpp")
    try createClass(
      ClassBlueprint(
        name: "ProjectWidget", arguments: "", baseName: "SmokeBase", baseHeader: "SmokeBase.h",
        access: "public", constructor: true, destructor: false),
      headerURL: projectHeader, sourceURL: projectSource, addToProject: true)
    temporaryProject = project!
    let createdUnits = try temporaryProject.units
    guard createdUnits.contains(where: { $0.file == projectHeader }),
      createdUnits.contains(where: { $0.file == projectSource })
    else { throw Problem("Class wizard did not add files to the project") }
    let member = MemberFunctionBlueprint(
      owner: "ProjectWidget", returnType: "int", name: "value", arguments: "int input",
      access: "public", isStatic: false, isVirtual: false, isPure: false, isInline: false,
      addTodo: true)
    try addMemberFunction(member, to: projectHeader)
    guard
      tabs.first(where: { $0.url == projectHeader })?.text.string.contains("value(int input);")
        == true,
      tabs.first(where: { $0.url == projectSource })?.text.string.contains("ProjectWidget::value")
        == true
    else { throw Problem("Member function wizard did not update both files") }
    for tab in tabs.reversed() where tab.url == projectHeader || tab.url == projectSource {
      tab.dirty = false
      guard close(tab) else {
        throw Problem("Project class wizard files were unexpectedly modified")
      }
    }
    project = originalProject
    select(original)
    print("PASS: class wizard creates files and adds to project")
  }

  func testDebugger() {
    let log = logs["Debug"] ?? ""
    if testPhase == 1 && log.contains("stop reason = breakpoint") {
      testPhase = 2
      performAction("StepOver")
    }
    if testPhase == 2 && log.contains("exited with status = 0") && log.contains("Hello world!") {
      testPhase = 3
      runner?.write("quit\n")
    }
  }
  func testConsoleOutput() {
    if testPhase == 4, smokeExpectedTerminalSize == nil,
      consoleTerminal.plainText.contains("Enter value:")
    {
      let contentSize = window.contentRect(forFrameRect: window.frame).size
      smokeOriginalContentSize = contentSize
      window.setContentSize(NSSize(width: contentSize.width + 100, height: contentSize.height + 80))
      window.displayIfNeeded()
      arrange()
      smokeExpectedTerminalSize = terminalDimensions()
      input.stringValue = "41"
      sendInput()
    }
    if testPhase == 5, output.string.contains("TUI ready") {
      guard consoleTerminal.alternate, !output.string.contains("primary-before"),
        let up = NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: [.function],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, characters: "\u{f700}", charactersIgnoringModifiers: "\u{f700}",
          isARepeat: false, keyCode: 126), routeConsoleKey(up)
      else {
        print("FAIL: curses screen or direct key delivery", logs)
        exit(1)
      }
      testPhase = 6
    }
  }

  func smokeDone(_ status: Int32) {
    if testPhase == 6 {
      guard status == 0, !consoleTerminal.alternate,
        output.string.contains("primary-before"), output.string.contains("primary-after"),
        !output.string.contains("TUI ready")
      else {
        print("FAIL: ncurses", logs, output.string)
        exit(1)
      }
      print("PASS: ncurses alternate screen, immediate KEY_UP and primary screen restoration")
      testPhase = 7
      attempt {
        guard let sourceRoot = selected?.url?.deletingLastPathComponent(), closeAll() else {
          throw Problem("Cannot open profiling fixture")
        }
        let source = sourceRoot.appendingPathComponent("DevCppProfile.c")
        try "#include <unistd.h>\nint main(void){ for(;;) sleep(1); }\n".write(
          to: source, atomically: true, encoding: .utf8)
        var fixture = DevProject(
          new: sourceRoot.appendingPathComponent("DevCppProfile.dev"), type: 1, cpp: false)
        try fixture.add(source)
        try fixture.save()
        try open(fixture.url)
        performAction("Profile")
      }
      return
    }
    if testPhase == 7 {
      let report = lastBuild.map { $0.sampleData }
      guard let report, FileManager.default.fileExists(atPath: report.path),
        (logs["Debug"] ?? "").contains("Analysis of sampling")
      else {
        print("FAIL: native macOS profile", logs)
        exit(1)
      }
      print("PASS: native macOS sample profile action")
      NSApp.terminate(nil)
      return
    }
    if testPhase >= 5 {
      print("FAIL: unexpected console test phase")
      exit(1)
    }
    let completedConsole = logs["Console"] ?? ""
    if status != 0 || !completedConsole.contains("Hello world!") {
      print(logs)
      exit(1)
    }
    if testPhase == 0 {
      guard completedConsole.contains(String(repeating: "-", count: 70)),
        completedConsole.contains("with return value 0\nPress any key to continue . . ."),
        !completedConsole.contains("Last login:"), !completedConsole.contains("Saving session"),
        channel == "Console", !bottomHidden
      else {
        print("FAIL: console completion summary or retained console", logs)
        exit(1)
      }
      print("PASS: native window, SVG, breakpoint, build, console")
      testPhase = 1
      performAction("Debug")
      return
    }
    if testPhase == 3 {
      print("PASS: GUI LLDB launch, stop, continue, exit")
      testPhase = 4
      attempt {
        guard (logs["Console"] ?? "").contains("Hello world!") else {
          throw Problem("Console stdout capture")
        }
        guard let root = project?.root, closeAll() else { throw Problem("Project close") }
        let src = root.appendingPathComponent("devcpp-smoke-input.c")
        try
          "#include <stdio.h>\n#include <unistd.h>\n#include <sys/ioctl.h>\nint main(void){ struct winsize w; if(!isatty(0)||!isatty(1)||ioctl(1,TIOCGWINSZ,&w)!=0||!w.ws_row||!w.ws_col)return 2; printf(\"Terminal size: %u x %u\\nEnter value: \" ,w.ws_row,w.ws_col); int n; if(scanf(\"%d\",&n)!=1)return 1; if(ioctl(1,TIOCGWINSZ,&w)!=0)return 3; printf(\"\\033[31mHello world! %d · TTY after %u x %u\\033[0m\\n\",n+1,w.ws_row,w.ws_col); return 0; }"
          .write(to: src, atomically: true, encoding: .utf8)
        try open(src)
        try withUnrelatedDraft { performAction("CompRun") }
      }
      return
    }
    guard testPhase == 4, let console = logs["Console"],
      console.contains("Enter value: "), console.contains("Hello world! 42"),
      console.contains(String(repeating: "-", count: 70)),
      console.contains("with return value 0\nPress any key to continue . . ."),
      consoleTerminal.plainText.contains("Hello world! 42"),
      let expectedSize = smokeExpectedTerminalSize,
      consoleTerminal.plainText.contains(
        "TTY after \(expectedSize.rows) x \(expectedSize.columns)")
    else {
      print("FAIL: stdin", logs)
      exit(1)
    }
    let colorRange = consoleTerminal.plainText.ns.range(of: "Hello world! 42")
    let color =
      output.textStorage?.attribute(.foregroundColor, at: colorRange.location, effectiveRange: nil)
      as? NSColor
    guard color != nil, color!.redComponent > color!.greenComponent else {
      print("FAIL: ANSI foreground rendering")
      exit(1)
    }
    if let smokeOriginalContentSize {
      window.setContentSize(smokeOriginalContentSize)
      arrange()
      self.smokeOriginalContentSize = nil
    }
    print("PASS: C compile, PTY input and ANSI color rendering")
    testPhase = 5
    attempt {
      guard let root = selected?.url?.deletingLastPathComponent(), closeAll() else {
        throw Problem("Cannot open terminal fixture")
      }
      var fixture = DevProject(
        new: root.appendingPathComponent("ConsoleTUI.dev"), type: 1, cpp: false)
      try fixture.add(root.appendingPathComponent("ConsoleTUI.c"))
      fixture.set("Linker", "-lncurses")
      try fixture.save()
      try open(fixture.url)
      performAction("CompRun")
    }
  }
}
