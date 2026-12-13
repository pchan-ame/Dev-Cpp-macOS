// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

struct Interface: Decodable {
  struct Action: Decodable {
    let name, icon: String
    let shortcut: Int
  }
  struct Item: Decodable {
    let title, action: String
    let children: [Item]
  }
  let actions: [String: Action], menus: [Item]
}
let resources = Bundle.main.resourceURL!
let ui = try! JSONDecoder().decode(
  Interface.self, from: Data(contentsOf: resources.appendingPathComponent("interface.json")))
let chinese = try! JSONDecoder().decode(
  [String: String].self, from: Data(contentsOf: resources.appendingPathComponent("zh.json")))
func local(_ key: String, _ fallback: String? = nil) -> String {
  let lang =
    UserDefaults.standard.string(forKey: "language") ?? Locale.preferredLanguages.first ?? "en"
  return lang.hasPrefix("zh") ? chinese[key] ?? fallback ?? key : fallback ?? key
}
class Surface: NSView {
  var arrange: (() -> Void)?
  override var isFlipped: Bool { true }
  override func layout() {
    super.layout()
    arrange?()
  }
  init(_ color: NSColor) {
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = color.cgColor
  }
  required init?(coder: NSCoder) { fatalError() }
}
class OutputView: NSTextView {
  var navigate: ((String) -> Void)?
  override func mouseDown(with event: NSEvent) {
    super.mouseDown(with: event)
    if event.clickCount == 2 {
      navigate?(string.ns.substring(with: string.ns.lineRange(for: selectedRange())))
    }
  }
}
final class SplitterHandle: NSView {
  enum Axis { case vertical, horizontal }
  let axis: Axis
  var dragged: ((CGFloat) -> Void)?
  init(_ axis: Axis) {
    self.axis = axis
    super.init(frame: .zero)
    wantsLayer = true
    layer?.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
    layer?.zPosition = 100
  }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override func resetCursorRects() {
    super.resetCursorRects()
    addCursorRect(bounds, cursor: axis == .vertical ? .resizeLeftRight : .resizeUpDown)
  }
  override func mouseDragged(with event: NSEvent) {
    guard let parent = superview else { return }
    let point = parent.convert(event.locationInWindow, from: nil)
    dragged?(axis == .vertical ? point.x : point.y)
  }
}
class IDE: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1180, height: 780),
    styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
  let root = Surface(line), bar = Surface(panelColor), side = Surface(rgb(0x45565f)),
    tabsBar = Surface(line), bottom = Surface(panelColor)
  let sideSplitter = SplitterHandle(.vertical), bottomSplitter = SplitterHandle(.horizontal)
  let status = NSTextField(labelWithString: ""), input = NSTextField(), output = OutputView(),
    logScroll = NSScrollView()
  let compiler = NSPopUpButton(), functions = NSPopUpButton(), encoding = NSPopUpButton()
  var sideScroll = NSScrollView(), sideList = Surface(rgb(0x45565f))
  let welcome = Surface(paper)
  let language = LanguageServer()
  var symbols = SymbolIndex()
  var headerJob: Job?
  var rightTab: Tab?
  var tabs = [Tab](), selected: Tab?, project: DevProject?
  var sidebar = "Project", channel = "Compiler", logs = [String: String]()
  var channels = ["Compiler", "Resources", "Compile Log", "Debug", "Find Results", "Console"]
  var sideHidden = false, bottomHidden = false, statusHidden = false, barsHidden = false
  var runner: Job?, lastBuild: Build?, runArguments: String?, monitor: Any?, autoSaveTimer: Timer?
  var sampleProcess: Process?
  let consoleTerminal = AnsiTerminal()
  var debugMode = false, watches = [String]()
  var classFolderField: NSTextField?
  var testing = CommandLine.arguments.contains("--smoke")
  var testPhase = 0
  var smokeOriginalContentSize: NSSize?
  var smokeExpectedTerminalSize: (rows: UInt16, columns: UInt16)?
  var defaults: UserDefaults { .standard }
  var savedSidebarWidth: CGFloat {
    defaults.object(forKey: "sidebarWidth") == nil
      ? 212 : CGFloat(defaults.double(forKey: "sidebarWidth"))
  }
  var savedOutputHeight: CGFloat {
    defaults.object(forKey: "outputHeight") == nil
      ? 220 : CGFloat(defaults.double(forKey: "outputHeight"))
  }
  func applicationDidFinishLaunching(_ note: Notification) {
    NSApp.appearance = NSAppearance(named: .darkAqua)
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = root
    window.delegate = self
    window.minSize = NSSize(width: 960, height: 560)
    window.center()
    window.setFrameAutosaveName("DevCppMain")
    root.arrange = { [weak self] in self?.arrange() }
    for v in [
      welcome, bar, side, tabsBar, bottom, logScroll, status, input, encoding,
      sideSplitter, bottomSplitter,
    ] {
      root.addSubview(v)
    }
    sideSplitter.dragged = { [weak self] x in
      guard let self else { return }
      self.defaults.set(
        Double(min(max(170, x), self.root.bounds.width - 480)), forKey: "sidebarWidth")
      self.arrange()
      self.refreshSide()
    }
    bottomSplitter.dragged = { [weak self] y in
      guard let self else { return }
      let height = self.root.bounds.height - (self.statusHidden ? 0 : 24) - y
      self.defaults.set(
        Double(min(max(100, height), self.root.bounds.height - 180)), forKey: "outputHeight")
      self.arrange()
    }
    status.font = .systemFont(ofSize: 12)
    status.textColor = ink
    side.addSubview(sideScroll)
    sideScroll.documentView = sideList
    sideScroll.hasVerticalScroller = true
    sideScroll.backgroundColor = rgb(0x45565f)
    output.menu = context(["MsgCopy", "MsgCopyAll", "MsgSelAll", "MsgSaveAll", "MsgClear"])
    output.isEditable = false
    output.isRichText = false
    output.backgroundColor = rgb(0x192327)
    output.textColor = ink
    output.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
    output.textContainerInset = NSSize(width: 5, height: 4)
    output.autoresizingMask = [.width]
    output.textContainer?.widthTracksTextView = true
    output.navigate = { [weak self] s in self?.navigate(s) }
    logScroll.documentView = output
    logScroll.hasVerticalScroller = true
    input.placeholderString = "Standard input"
    input.menu = context(["MsgCut", "MsgCopy", "MsgPaste", "MsgSelAll"])
    input.target = self
    input.action = #selector(sendInput)
    encoding.addItems(withTitles: SourceText.formats.map { $0.0 })
    encoding.target = self
    encoding.action = #selector(setEncoding)
    compiler.addItems(withTitles: ["Apple Clang · Debug", "Apple Clang · Release"])
    if Build.windowsInstalled {
      compiler.addItems(withTitles: ["TDM-GCC 9.2 · Debug", "TDM-GCC 9.2 · Release"])
    }
    functions.target = self
    functions.action = #selector(jumpSymbol)
    menus()
    toolbar()
    switchChannel("Compiler")
    refresh(true)
    arrange()
    configureAutoSave()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    if testing { DispatchQueue.main.async { self.smoke() } }
  }
  func application(_ sender: NSApplication, open urls: [URL]) {
    for u in urls { attempt { try open(u) } }
  }
  func windowShouldClose(_ sender: NSWindow) -> Bool { closeAll() }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if !closeAll() { return .terminateCancel }
    sampleProcess?.terminate()
    sampleProcess = nil
    runner?.stop()
    return .terminateNow
  }
  func attempt(_ body: () throws -> Void) {
    do { try body() } catch {
      if testing {
        print("FAIL: \(error.localizedDescription)")
        exit(1)
      }
      let alert = NSAlert(error: error)
      alert.runModal()
    }
  }
  func arrange() {
    let w = root.bounds.width
    let h = root.bounds.height
    let top: CGFloat = barsHidden ? 0 : 84
    let left: CGFloat = sideHidden ? 0 : min(max(170, savedSidebarWidth), max(170, w - 480))
    let height: CGFloat = statusHidden ? 0 : 24
    let outputHeight = min(max(100, savedOutputHeight), max(100, h - top - 180))
    let y = h - height - (bottomHidden ? 28 : outputHeight)
    bar.isHidden = barsHidden
    bar.frame = NSRect(x: 0, y: 0, width: w, height: 84)
    side.isHidden = sideHidden
    side.frame = NSRect(x: 0, y: top, width: max(0, left - 3), height: y - top - 3)
    sideScroll.frame = NSRect(
      x: 0, y: 27, width: side.bounds.width, height: side.bounds.height - 27)
    sideList.frame.size.width = max(201, sideScroll.contentSize.width)
    for button in sideList.subviews.compactMap({ $0 as? NSButton }) {
      button.frame.size.width = max(80, sideList.bounds.width - 5)
    }
    sideSplitter.isHidden = sideHidden
    sideSplitter.frame = NSRect(x: left - 2, y: top, width: 5, height: max(0, y - top - 3))
    welcome.frame = NSRect(x: left, y: top, width: w - left, height: y - top - 3)
    tabsBar.isHidden = selected == nil
    tabsBar.frame = NSRect(x: left, y: top, width: w - left, height: 27)
    let width = rightTab == nil ? w - left : (w - left - 3) / 2
    let gutterWidth: CGFloat = EditorPreferences.bool("showGutter", default: true) ? 54 : 0
    for tab in tabs where tab === selected || tab === rightTab {
      let x = tab === rightTab ? left + width + 3 : left
      tab.gutter.isHidden = gutterWidth == 0
      tab.gutter.frame = NSRect(x: x, y: top + 27, width: gutterWidth, height: y - top - 30)
      tab.scroll.frame = NSRect(
        x: x + gutterWidth, y: top + 27, width: width - gutterWidth, height: y - top - 30)
      tab.text.minSize = tab.scroll.contentSize
    }
    if let rightTab, selected === rightTab,
      let other = tabs.last(where: { $0 !== rightTab && $0.scroll.superview != nil })
    {
      other.gutter.isHidden = gutterWidth == 0
      other.gutter.frame = NSRect(x: left, y: top + 27, width: gutterWidth, height: y - top - 30)
      other.scroll.frame = NSRect(
        x: left + gutterWidth, y: top + 27, width: width - gutterWidth, height: y - top - 30)
      other.text.minSize = other.scroll.contentSize
    }
    bottom.frame = NSRect(x: 0, y: y, width: w, height: 28)
    bottomSplitter.isHidden = bottomHidden
    bottomSplitter.frame = NSRect(x: 0, y: y - 2, width: w, height: 5)
    let showInput = !bottomHidden && ["Console", "Debug"].contains(channel)
    input.isHidden = !showInput
    input.frame = NSRect(x: 3, y: h - height - 26, width: w - 6, height: 24)
    logScroll.isHidden = bottomHidden
    logScroll.frame = NSRect(
      x: 2, y: y + 28, width: w - 4, height: max(0, h - height - y - 28 - (showInput ? 28 : 0)))
    let size = terminalDimensions()
    if !bottomHidden && channel == "Console" {
      consoleTerminal.resize(rows: Int(size.rows), columns: Int(size.columns))
      runner?.resize(rows: size.rows, columns: size.columns)
    }
    status.isHidden = statusHidden
    status.frame = NSRect(x: 9, y: h - 21, width: w - 155, height: 19)
    encoding.isHidden = statusHidden
    encoding.frame = NSRect(x: w - 142, y: h - 24, width: 140, height: 24)
  }
  func terminalDimensions() -> (rows: UInt16, columns: UInt16) {
    let font = output.font ?? .monospacedSystemFont(ofSize: 13, weight: .regular)
    let cellWidth = max(("M" as NSString).size(withAttributes: [.font: font]).width, 1)
    let lineHeight =
      output.layoutManager?.defaultLineHeight(for: font)
      ?? ceil(font.ascender - font.descender + font.leading)
    let visible = logScroll.contentView.bounds
    let padding = output.textContainer?.lineFragmentPadding ?? 0
    let width = visible.width - 2 * (output.textContainerInset.width + padding)
    let height = visible.height - 2 * output.textContainerInset.height
    let columns = min(max(Int(width / cellWidth), 1), 1024)
    let rows = min(max(Int(height / max(1, lineHeight)), 1), 512)
    return (UInt16(rows), UInt16(columns))
  }
  func image(_ key: String) -> NSImage? {
    guard let icon = ui.actions[key]?.icon, !icon.isEmpty else { return nil }
    let image = NSImage(contentsOf: resources.appendingPathComponent(icon + ".svg"))
    image?.size = NSSize(width: 17, height: 17)
    return image
  }
  @discardableResult func button(
    _ view: NSView, _ title: String, _ id: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat,
    active: Bool = false
  ) -> NSButton {
    let b = NSButton(title: title, target: self, action: #selector(click(_:)))
    b.identifier = NSUserInterfaceItemIdentifier(id)
    b.font = .systemFont(ofSize: 12, weight: active ? .semibold : .regular)
    b.frame = NSRect(x: x, y: y, width: width, height: 26)
    b.isBordered = false
    b.contentTintColor = active ? .white : ink
    b.wantsLayer = true
    b.layer?.backgroundColor = active ? paper.cgColor : nil
    b.toolTip = title.isEmpty ? local(id, ui.actions[id]?.name) : title
    if title.isEmpty {
      b.image = image(id == "StepLine" ? "Insert" : id)
      b.imagePosition = .imageOnly
    }
    view.addSubview(b)
    return b
  }
  func toolbar() {
    var x: CGFloat = 5
    for (i, m) in ui.menus.enumerated() {
      let width =
        (m.title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width
        .rounded() + 19
      button(bar, local(m.title), "menu:\(i)", x, 0, width)
      x += width
    }
    x = 6
    for group in [
      "NewSource Open Save SaveAll Close CloseAll Print", "Find Replace", "Undo Redo",
      "ProjectAdd ProjectRemove ProjectOptions", "Compile Run CompRun Rebuild SyntaxCheck Clean",
      "Debug StopExecute NextLine StepLine",
    ] {
      for key in group.components(separatedBy: " ") {
        button(bar, "", key, x, 27, 28)
        x += 28
      }
      let sep = NSBox(frame: NSRect(x: x + 3, y: 31, width: 1, height: 18))
      sep.boxType = .separator
      bar.addSubview(sep)
      x += 9
    }
    compiler.frame = NSRect(x: x, y: 28, width: 196, height: 25)
    bar.addSubview(compiler)
    for (i, id) in ["Insert", "Toggle", "Goto"].enumerated() {
      button(bar, "", id, CGFloat(i * 28 + 6), 55, 28)
    }
    functions.frame = NSRect(x: 100, y: 55, width: 575, height: 26)
    bar.addSubview(functions)
  }
  func refreshTabs() {
    tabsBar.subviews.forEach { $0.removeFromSuperview() }
    let width = min(174, max(68, (window.frame.width - 220) / CGFloat(max(1, tabs.count))))
    let first = max(
      0,
      (tabs.firstIndex(where: { $0 === selected }) ?? 0) - Int((window.frame.width - 220) / width)
        + 1)
    for (i, t) in tabs.enumerated() where i >= first {
      let x = CGFloat(i - first) * width
      button(tabsBar, t.name, "tab:\(i)", x, 0, width - 22, active: t === selected)
      button(tabsBar, "×", "close:\(i)", x + width - 22, 0, 21, active: t === selected)
    }
    window.title = [project?.name, selected?.name, "Dev-C++ 6.3"].compactMap { $0 }.joined(
      separator: "  –  ")
  }
  func refreshSide() {
    side.subviews.filter { $0 !== sideScroll }.forEach { $0.removeFromSuperview() }
    for (i, key) in ["Project", "Classes", "Debug"].enumerated() {
      button(side, local(key), "side:" + key, CGFloat(i * 69), 0, 69, active: key == sidebar)
    }
    sideList.subviews.forEach { $0.removeFromSuperview() }
    var y: CGFloat = 0
    func row(_ label: String, _ action: String) {
      let b = button(sideList, label, action, 4, y, max(80, sideList.bounds.width - 5))
      if action.hasPrefix("unit:") {
        b.menu = context(
          ["UnitOpen", "UnitClose", "UnitHeader", "UnitRename", "UnitFolder", "UnitRemove"],
          index: Int(action.dropFirst(5)))
      } else if action.hasPrefix("watch:") {
        b.menu = context(
          ["WatchItem", "EditWatch", "ModifyWatch", "RemoveWatch"], index: Int(action.dropFirst(6)))
      } else if action == "ProjectOptions" {
        b.menu = context(["ProjectNewFolder", "ProjectRenameFolder", "ProjectRemoveFolder"])
      }
      b.alignment = .left
      b.lineBreakMode = .byTruncatingMiddle
      y += 26
    }
    sideList.menu = nil
    switch sidebar {
    case "Project":
      row(
        "▾  " + (project?.name ?? local("Open Files")), project == nil ? "Open" : "ProjectOptions")
      if let project, let units = try? project.units {
        let grouping = Dictionary(
          grouping: units.enumerated(), by: { project.get("Folder", $0.element.section) })
        for folder in [""] + project.folders {
          let depth = folder.split(separator: "/").count
          if !folder.isEmpty {
            row(
              String(repeating: "  ", count: depth) + "▾  " + folder.ns.lastPathComponent,
              "ProjectOptions")
          }
          for (i, u) in grouping[folder] ?? [] {
            row(
              String(repeating: "  ", count: depth) + "    └  " + u.file.lastPathComponent,
              "unit:\(i)")
          }
        }
      } else {
        for (i, t) in tabs.enumerated() { row("    └  " + t.name, "tab:\(i)") }
      }
    case "Classes":
      symbols.update(tabs, selected: selected, project: project)
      var previous: URL?
      for (i, entry) in symbols.entries.enumerated() {
        if let file = entry.file, file != previous,
          symbols.mode != "BrowserViewCurrent" && symbols.mode != "BrowserViewIncludes"
        {
          row("▾  " + file.lastPathComponent, "symbol:\(i)")
          previous = file
        }
        row("  ƒ   " + entry.name, "symbol:\(i)")
      }
      sideList.menu = context([
        "BrowserViewCurrent", "BrowserViewProject", "BrowserViewAll", "BrowserNewClass",
        "BrowserNewMember", "BrowserNewVar",
      ])
    default:
      row("▾  Breakpoints", "GotoBreakPoint")
      for (i, t) in tabs.enumerated() {
        for n in t.stops.sorted() { row("  ●  \(t.name):\(n)", "break:\(i):\(n)") }
      }
      row("＋ Add watch", "AddWatch")
      for (i, w) in watches.enumerated() { row("  ◇  \(w)", "watch:\(i)") }
    }
    sideList.frame = NSRect(x: 0, y: 0, width: 201, height: max(y, 1))
  }
  func refresh(_ edited: Bool) {
    if let t = selected {
      let n = t.currentLine
      let r = t.text.selectedRange()
      let col = r.location - t.lineStarts[min(n - 1, t.lineStarts.count - 1)] + 1
      status.stringValue =
        "Line:  \(n)      Col:  \(col)      Sel:  \(r.length)      Lines:  \(t.lineStarts.count)      Length:  \(t.text.string.ns.length)       Insert       \(t.doc.newline == "\n" ? "LF" : "CRLF")       \(runner == nil ? "Ready" : "Running…")"
      encoding.selectItem(at: t.doc.format)
    } else {
      status.stringValue = "Ready"
    }
    if edited {
      welcomeScreen()
      arrange()
      refreshTabs()
      functions.removeAllItems()
      functions.addItem(withTitle: "(globals)")
      for (name, n) in selected?.symbols ?? [] { functions.addItem(withTitle: "\(name)   : \(n)") }
    }
    if edited || sidebar == "Debug" { refreshSide() }
  }
  func switchChannel(_ name: String) {
    channel = name
    bottomHidden = false
    bottom.subviews.forEach { $0.removeFromSuperview() }
    var x: CGFloat = 2
    for (i, k) in (channels + ["Close"]).enumerated() {
      let w = CGFloat(k.count) * 7 + 42
      let b = button(bottom, local(k), "panel:" + k, x, 1, w, active: k == name)
      b.image = image(
        ["Compile", "ProjectNew", "Profile", "Debug", "Find", "ProjectOptions", "StopExecute"][i])
      b.imagePosition = .imageLeading
      x += w + 1
    }
    arrange()
    if name == "Console" {
      output.display(consoleTerminal, interactive: runner?.immediateInput == true)
    } else {
      output.string = logs[name] ?? ""
    }
    input.placeholderString =
      name == "Debug"
      ? (lastBuild?.windows == true ? "(gdb)" : "(lldb)")
      : "Standard input · Return to send · Ctrl+D for EOF"
    output.scrollToEndOfDocument(nil)
  }
  func append(_ text: String, _ key: String, fromPTY: Bool = false) {
    logs[key, default: ""] += text
    if key == "Console" {
      consoleTerminal.feed(text, fromPTY: fromPTY)
      // A full-screen program can redraw for hours. Retain only recent raw data.
      if (logs[key]?.utf8.count ?? 0) > 1_048_576 {
        logs[key] = String(decoding: logs[key]!.utf8.suffix(524288), as: UTF8.self)
      }
    }
    if key == channel {
      if key == "Console" {
        output.display(consoleTerminal, interactive: runner?.immediateInput == true)
      } else {
        output.textStorage?.append(
          NSAttributedString(
            string: text,
            attributes: [
              .font: output.font ?? NSFont.systemFont(ofSize: 13), .foregroundColor: ink,
            ]))
      }
      output.scrollToEndOfDocument(nil)
    }
  }
  func resetConsole(_ preamble: String = "") {
    logs["Console"] = preamble
    consoleTerminal.reset()
    consoleTerminal.feed(preamble)
    if channel == "Console" { output.display(consoleTerminal) }
  }
  func splitterSmoke() throws {
    let originalWidth = savedSidebarWidth
    let originalHeight = savedOutputHeight
    defaults.set(Double(originalWidth + 31), forKey: "sidebarWidth")
    arrange()
    guard abs(tabsBar.frame.minX - (originalWidth + 31)) < 1,
      abs(sideSplitter.frame.minX - (originalWidth + 29)) < 1
    else { throw Problem("Sidebar splitter layout") }
    defaults.set(Double(originalHeight + 37), forKey: "outputHeight")
    arrange()
    guard
      abs(
        (root.bounds.height - (statusHidden ? 0 : 24) - bottom.frame.minY) - (originalHeight + 37))
        < 1
    else { throw Problem("Output splitter layout") }
    defaults.set(Double(originalWidth), forKey: "sidebarWidth")
    defaults.set(Double(originalHeight), forKey: "outputHeight")
    arrange()
    print("PASS: draggable sidebar and output split layout")
  }
  @objc func jumpSymbol() {
    let i = functions.indexOfSelectedItem
    if i > 0, let t = selected, i <= t.symbols.count { t.goto(t.symbols[i - 1].1) }
  }
  @objc func setEncoding() {
    selected?.doc.format = encoding.indexOfSelectedItem
    selected?.dirty = true
    refresh(true)
  }
}
