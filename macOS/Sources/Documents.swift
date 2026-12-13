// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func prompt(_ label: String, _ current: String = "") -> String? {
    let a = NSAlert()
    a.messageText = label
    let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 390, height: 25))
    f.stringValue = current
    a.accessoryView = f
    a.addButton(withTitle: "OK")
    a.addButton(withTitle: "Cancel")
    a.window.initialFirstResponder = f
    return a.runModal() == .alertFirstButtonReturn ? f.stringValue : nil
  }
  func choose(_ label: String, _ options: [String], selected: Int = 0) -> Int? {
    let a = NSAlert()
    a.messageText = label
    let f = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 330, height: 27))
    f.addItems(withTitles: options)
    if options.indices.contains(selected) { f.selectItem(at: selected) }
    a.accessoryView = f
    a.addButton(withTitle: "OK")
    a.addButton(withTitle: "Cancel")
    return a.runModal() == .alertFirstButtonReturn ? f.indexOfSelectedItem : nil
  }
  func pick(_ name: String) -> URL? {
    let p = NSSavePanel()
    p.nameFieldStringValue = name
    p.directoryURL = project?.root ?? selected?.url?.deletingLastPathComponent()
    return p.runModal() == .OK ? p.url : nil
  }
  func newTab(_ text: SourceText = SourceText(), file: URL? = nil) {
    var source = text
    if file == nil, source.value.isEmpty {
      source.format = EditorPreferences.defaultEncodingIndex(in: defaults)
    }
    let t = Tab(source, file)
    t.text.backgroundColor = theme
    t.scroll.backgroundColor = theme
    t.text.openShiftClickedInclude = { [weak self, weak t] path in
      guard let self, let t else { return }
      self.attempt { try self.openIncludedHeader(path, from: t) }
    }
    t.text.zoomFont = { [weak self] steps in self?.zoomEditorFont(by: steps) }
    tabs.append(t)
    t.changed = { [weak self, weak t] edit in
      guard let self, let t else { return }
      if self.rightTab != nil && self.window.firstResponder === t.text && self.selected !== t {
        self.selected = t
        self.refresh(true)
      } else if self.selected === t {
        self.refresh(edit)
      }
    }
    select(t)
  }

  func zoomEditorFont(by steps: Int) {
    let oldSize = EditorPreferences.integer("font", default: 14, in: defaults)
    let newSize = min(max(oldSize + steps, 9), 48)
    guard newSize != oldSize else { return }
    defaults.set(newSize, forKey: "font")
    applyEditorPreferences()
  }

  func openIncludedHeader(_ reference: IncludeReference, from tab: Tab) throws {
    guard let source = tab.url else {
      throw Problem("Save this source file before opening its header.")
    }
    let windows = compiler.indexOfSelectedItem >= 2
    let compilerPath = windows
      ? ""
      : (source.pathExtension.lowercased() == "c" ? NativeTools.cCompiler : NativeTools.cppCompiler)
    guard let file = HeaderNavigation.resolve(
      reference, source: source, project: project, compiler: compilerPath, windows: windows,
      extraFlags: defaults.string(forKey: "flags") ?? "")
    else { throw Problem("Header file was not found: \(reference.path)") }
    try open(file)
  }

  func select(_ t: Tab?) {
    if tabs.count < 2 { rightTab = nil }
    let other =
      rightTab == nil
      ? nil
      : (t === rightTab
        ? tabs.first { $0 !== t && $0.scroll.superview != nil } ?? tabs.first { $0 !== t }
        : rightTab)
    for tab in tabs where tab !== t && tab !== other {
      tab.scroll.removeFromSuperview()
      tab.gutter.removeFromSuperview()
    }
    selected = t
    for tab in [t, other].compactMap({ $0 }) where tab.scroll.superview == nil {
      root.addSubview(tab.scroll)
      root.addSubview(tab.gutter)
    }
    arrange()
    if let t {
      t.text.sizeToFit()
      window.makeFirstResponder(t.text)
    }
    refresh(true)
  }
  func open(_ url: URL) throws {
    let file = url.standardizedFileURL
    if file.pathExtension.lowercased() == "dev" {
      let p = try DevProject(file)
      let units = try p.units
      guard closeAll() else { return }
      project = p
      runArguments = nil
      sidebar = "Project"
      refresh(true)
      if let first = units.first(where: { $0.compile }) ?? units.first { try open(first.file) }
    } else if let t = tabs.first(where: { $0.url == file }) {
      select(t)
    } else {
      let source = try SourceText(data: Data(contentsOf: file))
      if tabs.count == 1, let blank = selected, blank.url == nil, !blank.dirty,
        blank.text.string.isEmpty
      {
        _ = close(blank)
      }
      newTab(source, file: file)
    }
    if !testing { NSDocumentController.shared.noteNewRecentDocumentURL(file) }
  }
  func save(_ t: Tab, as copy: Bool = false) throws -> Bool {
    guard let file = (!copy ? t.url : nil) ?? pick(t.url?.lastPathComponent ?? "Untitled.cpp")
    else { return false }
    if tabs.contains(where: { $0 !== t && $0.url == file }) {
      throw Problem("Already open in another tab")
    }
    var content = t.text.string
    if EditorPreferences.bool("trimTrailingSpaces", default: false, in: defaults) {
      content = EditorPreferences.trimTrailingWhitespace(content)
      if content != t.text.string {
        let selection = t.text.selectedRange()
        t.text.string = content
        t.text.setSelectedRange(
          NSRange(location: min(selection.location, content.ns.length), length: 0))
        t.refresh()
      }
    }
    t.doc.value = content
    if EditorPreferences.bool("backupFiles", default: false, in: defaults),
      FileManager.default.fileExists(atPath: file.path)
    {
      let backup = file.appendingPathExtension("bak")
      if FileManager.default.fileExists(atPath: backup.path) {
        try FileManager.default.removeItem(at: backup)
      }
      try FileManager.default.copyItem(at: file, to: backup)
    }
    try t.doc.data().write(to: file, options: .atomic)
    t.url = file
    t.dirty = false
    refresh(true)
    return true
  }
  func saveAll() throws -> Bool {
    for t in tabs where t.dirty { if try !save(t) { return false } }
    return true
  }
  func close(_ t: Tab) -> Bool {
    if t.dirty {
      select(t)
      let a = NSAlert()
      a.messageText = "Save changes to \(t.name)?"
      for k in ["Save", "Cancel", "Don't Save"] { a.addButton(withTitle: k) }
      switch a.runModal() {
      case .alertFirstButtonReturn:
        do { if try !save(t) { return false } } catch {
          attempt { throw error }
          return false
        }
      case .alertThirdButtonReturn: break
      default: return false
      }
    }
    if rightTab === t { rightTab = nil }
    t.scroll.removeFromSuperview()
    t.gutter.removeFromSuperview()
    tabs.removeAll { $0 === t }
    select(selected === t ? tabs.last : selected)
    return true
  }
  func closeAll() -> Bool {
    for t in tabs.reversed() { if !close(t) { return false } }
    project = nil
    runArguments = nil
    refresh(true)
    return true
  }
  func newProject() throws {
    var templates = try ProjectTemplate.list(in: resources.appendingPathComponent("Templates"))
    templates += (try? ProjectTemplate.list(in: ProjectTemplate.userFolder)) ?? []
    let titles =
      templates.map { $0.title + ($0.windows ? " · Windows" : "") } + ["Dynamic Library (.dylib)"]
    guard let index = choose(local("NewProject"), titles) else { return }
    let template = index < templates.count ? templates[index] : nil
    if template?.windows == true && !Build.windowsInstalled {
      throw Problem("Install the optional TDM-GCC toolchain first. See Help.")
    }
    let lang =
      ["StdThread", "Jackpot", "Direct3D"].contains(template?.id ?? "")
      ? 0
      : choose(
        "Language", ["C++", "C"],
        selected: EditorPreferences.defaultLanguageIndex(in: defaults))
    guard let lang, let dest = pick("Project1.dev") else { return }
    let file = dest.pathExtension.lowercased() == "dev" ? dest : dest.appendingPathExtension("dev")
    if let template {
      _ = try template.create(file, cpp: lang == 0)
      if template.windows { compiler.selectItem(at: 2) }
    } else {
      var p = DevProject(new: file, type: 3, cpp: lang == 0)
      let unit = p.root.appendingPathComponent(lang == 0 ? "library.cpp" : "library.c")
      try p.add(unit)
      try ProjectTemplate.writeNew([
        (unit, Data("int add(int a, int b) { return a+b; }\n".utf8)), (file, try p.document.data()),
      ])
      compiler.selectItem(at: 0)
    }
    try open(file)
  }
  func projectAction(_ key: String) throws {
    guard var p = project else { throw Problem("Open a .dev project first.") }
    switch key {
    case "ProjectRemove":
      guard let i = choose("Remove from project", try p.units.map { $0.file.lastPathComponent })
      else { return }
      try p.remove(i)
    case "ProjectAdd":
      let panel = NSOpenPanel()
      panel.allowsMultipleSelection = true
      panel.directoryURL = p.root
      guard panel.runModal() == .OK else { return }
      for url in panel.urls { try p.add(url) }
    case "ProjectNew":
      guard let url = pick("Unit1.cpp") else { return }
      try Data().write(to: url, options: .withoutOverwriting)
      try p.add(url)
      try open(url)
    case "ProjectOptions":
      guard try editProjectOptions(&p) else { return }
    default:
      return
    }
    try p.save()
    project = p
    refresh(true)
  }
}
