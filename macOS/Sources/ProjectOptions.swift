// SPDX-License-Identifier: GPL-2.0-or-later
// AppKit project options editor.  Values are written using the original
// Dev-C++ INI keys so a project edited on macOS remains usable on Windows.
import AppKit

private final class ProjectOptionsPanel: NSObject, NSWindowDelegate {
  var project: DevProject
  let window: NSWindow
  let tabs = NSTabView()
  var accepted = false
  var unitIndex = 0
  var units: [DevProject.Unit]

  let nameField = NSTextField()
  let typePopup = NSPopUpButton()
  let cppCheck = NSButton(checkboxWithTitle: "Default to C++ for new files", target: nil, action: nil)
  let iconField = NSTextField()

  let unitPopup = NSPopUpButton()
  let unitFile = NSTextField(labelWithString: "")
  let compileCheck = NSButton(checkboxWithTitle: "Include in compilation", target: nil, action: nil)
  let cppUnitCheck = NSButton(checkboxWithTitle: "Compile unit as C++", target: nil, action: nil)
  let linkCheck = NSButton(checkboxWithTitle: "Include in linking", target: nil, action: nil)
  let overrideUnitCheck = NSButton(
    checkboxWithTitle: "Override build command", target: nil, action: nil)
  let priorityField = NSTextField()
  let buildCommand = NSTextView()

  let compilerSet = NSPopUpButton()
  let compilerView = NSTextView()
  let cppCompilerView = NSTextView()
  let linkerView = NSTextView()
  let includesView = NSTextView()
  let libsView = NSTextView()
  let resourceIncludesView = NSTextView()
  let exeOutput = NSTextField()
  let objectOutput = NSTextField()
  let logOutput = NSTextField()
  let logOutputCheck = NSButton(checkboxWithTitle: "Save compiler log", target: nil, action: nil)
  let overrideOutputCheck = NSButton(
    checkboxWithTitle: "Override output filename", target: nil, action: nil)
  let overrideOutput = NSTextField()
  let customMakeCheck = NSButton(
    checkboxWithTitle: "Use custom Makefile", target: nil, action: nil)
  let customMakefile = NSTextField()
  let makeIncludesView = NSTextView()
  let versionCheck = NSButton(
    checkboxWithTitle: "Include version information", target: nil, action: nil)
  let versionMajor = NSTextField(), versionMinor = NSTextField()
  let versionRelease = NSTextField(), versionBuild = NSTextField()
  let versionDescription = NSTextField(), productName = NSTextField()
  let syncProduct = NSButton(
    checkboxWithTitle: "Keep product version in sync", target: nil, action: nil)

  init(project: DevProject) throws {
    self.project = project
    units = try project.units
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 780, height: 620),
      styleMask: [.titled, .closable], backing: .buffered, defer: false)
    super.init()
    window.title = "Project Options"
    window.delegate = self
    window.isReleasedWhenClosed = false
    build()
    load()
  }

  func run() -> DevProject? {
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.runModal(for: window)
    window.orderOut(nil)
    return accepted ? project : nil
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    cancel()
    return false
  }

  private func tab(_ title: String) -> NSView {
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 760, height: 510))
    let item = NSTabViewItem(identifier: title)
    item.view = view
    tabs.addTabViewItem(item)
    tabs.tabViewItem(at: tabs.numberOfTabViewItems - 1).label = title
    return view
  }

  @discardableResult
  private func label(_ text: String, _ view: NSView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat)
    -> NSTextField
  {
    let field = NSTextField(labelWithString: text)
    field.frame = NSRect(x: x, y: y, width: width, height: 22)
    view.addSubview(field)
    return field
  }

  private func field(
    _ control: NSTextField, _ view: NSView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat
  ) {
    control.frame = NSRect(x: x, y: y, width: width, height: 25)
    control.font = .systemFont(ofSize: 13)
    view.addSubview(control)
  }

  private func textView(_ text: NSTextView, _ view: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
    let scroll = NSScrollView(frame: NSRect(x: x, y: y, width: w, height: h))
    scroll.hasVerticalScroller = true
    scroll.hasHorizontalScroller = true
    scroll.borderType = .bezelBorder
    text.isRichText = false
    text.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
    text.isVerticallyResizable = true
    text.isHorizontallyResizable = true
    text.minSize = scroll.contentSize
    text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    scroll.documentView = text
    view.addSubview(scroll)
  }

  private func checkbox(_ control: NSButton, _ view: NSView, _ x: CGFloat, _ y: CGFloat) {
    control.frame = NSRect(x: x, y: y, width: 300, height: 24)
    control.target = self
    view.addSubview(control)
  }

  private func build() {
    let content = NSView(frame: NSRect(x: 0, y: 0, width: 780, height: 620))
    window.contentView = content
    tabs.frame = NSRect(x: 10, y: 56, width: 760, height: 548)
    content.addSubview(tabs)

    let general = tab("General")
    label("Project name:", general, 16, 442, 120)
    field(nameField, general, 145, 440, 580)
    label("Project type:", general, 16, 395, 120)
    typePopup.addItems(withTitles: ["Win32 GUI", "Console", "Static library", "Dynamic library"])
    typePopup.frame = NSRect(x: 145, y: 393, width: 250, height: 26)
    general.addSubview(typePopup)
    checkbox(cppCheck, general, 145, 350)
    label("Project icon:", general, 16, 300, 120)
    field(iconField, general, 145, 298, 580)
    label("The original icon path is preserved for Windows builds.", general, 145, 268, 450)
    label("Output and unit counts are shown in the Files and Output tabs.", general, 16, 220, 560)

    let files = tab("Files")
    label("Unit:", files, 16, 455, 80)
    unitPopup.frame = NSRect(x: 95, y: 453, width: 620, height: 26)
    unitPopup.target = self
    unitPopup.action = #selector(selectUnit(_:))
    files.addSubview(unitPopup)
    unitFile.frame = NSRect(x: 16, y: 415, width: 700, height: 22)
    unitFile.isEditable = false
    unitFile.textColor = .secondaryLabelColor
    files.addSubview(unitFile)
    checkbox(compileCheck, files, 16, 370)
    checkbox(cppUnitCheck, files, 16, 338)
    checkbox(linkCheck, files, 16, 306)
    checkbox(overrideUnitCheck, files, 16, 274)
    label("Build priority:", files, 380, 370, 110)
    field(priorityField, files, 500, 368, 100)
    label("Custom build command (<CRTAB> is supported):", files, 16, 232, 420)
    textView(buildCommand, files, 16, 20, 700, 205)
    for c in [compileCheck, cppUnitCheck, linkCheck, overrideUnitCheck] {
      c.target = self
      c.action = #selector(unitChanged(_:))
    }

    let options = tab("Compiler & options")
    label("Base compiler set:", options, 16, 455, 145)
    compilerSet.addItems(withTitles: ["Apple Clang", "TDM-GCC (Windows)"])
    compilerSet.frame = NSRect(x: 165, y: 453, width: 260, height: 26)
    options.addSubview(compilerSet)
    label("C compiler flags", options, 16, 418, 220)
    label("C++ compiler flags", options, 260, 418, 220)
    label("Linker flags", options, 504, 418, 180)
    textView(compilerView, options, 16, 45, 230, 360)
    textView(cppCompilerView, options, 260, 45, 230, 360)
    textView(linkerView, options, 504, 115, 220, 290)
    label("Flags are stored in the original Compiler, CppCompiler and Linker keys.", options, 16, 18, 620)

    let dirs = tab("Directories")
    label("Include directories (one per line)", dirs, 16, 438, 235)
    label("Library directories / files (one per line)", dirs, 265, 438, 260)
    label("Resource directories (one per line)", dirs, 525, 438, 210)
    textView(includesView, dirs, 16, 170, 235, 250)
    textView(libsView, dirs, 265, 170, 250, 250)
    textView(resourceIncludesView, dirs, 525, 170, 210, 250)
    label("Paths may be relative to the project and may contain spaces or non-ASCII characters.", dirs, 16, 125, 680)

    let output = tab("Output")
    label("Executable output directory:", output, 16, 430, 210)
    field(exeOutput, output, 235, 428, 490)
    label("Object file output directory:", output, 16, 380, 210)
    field(objectOutput, output, 235, 378, 490)
    checkbox(logOutputCheck, output, 16, 330)
    field(logOutput, output, 235, 328, 490)
    checkbox(overrideOutputCheck, output, 16, 270)
    field(overrideOutput, output, 235, 268, 490)
    label("macOS builds keep generated intermediates under .devcpp-mac unless an output directory is set.", output, 16, 205, 680)

    let makefile = tab("Makefile")
    checkbox(customMakeCheck, makefile, 16, 435)
    label("Custom Makefile:", makefile, 16, 390, 150)
    field(customMakefile, makefile, 160, 388, 565)
    label("Include these files (one per line):", makefile, 16, 350, 300)
    textView(makeIncludesView, makefile, 16, 80, 700, 255)
    label("A custom Makefile is executed with the configured native Make tool on macOS.", makefile, 16, 40, 620)

    let version = tab("Version info")
    checkbox(versionCheck, version, 16, 445)
    label("Version:", version, 16, 395, 90)
    field(versionMajor, version, 105, 393, 75)
    field(versionMinor, version, 190, 393, 75)
    field(versionRelease, version, 275, 393, 75)
    field(versionBuild, version, 360, 393, 75)
    checkbox(syncProduct, version, 465, 393)
    label("File description:", version, 16, 335, 130)
    field(versionDescription, version, 150, 333, 570)
    label("Product name:", version, 16, 290, 130)
    field(productName, version, 150, 288, 570)
    label("Version metadata is retained for Windows resource builds; macOS uses the bundle version.", version, 16, 220, 700)

    let ok = NSButton(title: "OK", target: self, action: #selector(confirm))
    ok.keyEquivalent = "\r"
    ok.frame = NSRect(x: 580, y: 16, width: 90, height: 30)
    content.addSubview(ok)
    let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancel))
    cancel.keyEquivalent = "\u{1b}"
    cancel.frame = NSRect(x: 680, y: 16, width: 90, height: 30)
    content.addSubview(cancel)
  }

  private func list(_ key: String) -> String {
    (try? project.get(key).arguments(list: true).joined(separator: "\n")) ?? project.get(key)
  }

  private func setList(_ key: String, _ value: String) {
    let values = value.components(separatedBy: .newlines).map(\.trim).filter { !$0.isEmpty }
    project.set(
      key,
      values.map { "\"" + $0.replacingOccurrences(of: "\"", with: "") + "\"" }
        .joined(separator: ";"))
  }

  private func load() {
    nameField.stringValue = project.get("Name", "Project", project.name)
    typePopup.selectItem(at: max(0, min(3, Int(project.get("Type")) ?? 1)))
    cppCheck.state = project.get("IsCpp") == "1" ? .on : .off
    iconField.stringValue = project.get("Icon")
    compilerSet.selectItem(at: Int(project.get("CompilerSet")) ?? 0)
    compilerView.string = project.get("Compiler").replacingOccurrences(of: "_@@_", with: "\n")
    cppCompilerView.string = project.get("CppCompiler").replacingOccurrences(of: "_@@_", with: "\n")
    linkerView.string = project.get("Linker").replacingOccurrences(of: "_@@_", with: "\n")
    includesView.string = list("Includes")
    libsView.string = list("Libs")
    resourceIncludesView.string = list("ResourceIncludes")
    exeOutput.stringValue = project.get("ExeOutput")
    objectOutput.stringValue = project.get("ObjectOutput")
    logOutput.stringValue = project.get("LogOutput")
    logOutputCheck.state = project.get("LogOutputEnabled") == "1" ? .on : .off
    overrideOutputCheck.state = project.get("OverrideOutput") == "1" ? .on : .off
    overrideOutput.stringValue = project.get("OverrideOutputName")
    customMakeCheck.state = project.get("UseCustomMakefile") == "1" ? .on : .off
    customMakefile.stringValue = project.get("CustomMakefile")
    makeIncludesView.string = list("MakeIncludes")
    versionCheck.state = project.get("IncludeVersionInfo") == "1" ? .on : .off
    versionMajor.stringValue = project.get("Major", "VersionInfo", "0")
    versionMinor.stringValue = project.get("Minor", "VersionInfo", "1")
    versionRelease.stringValue = project.get("Release", "VersionInfo", "1")
    versionBuild.stringValue = project.get("Build", "VersionInfo", "1")
    versionDescription.stringValue = project.get("FileDescription", "VersionInfo")
    productName.stringValue = project.get("ProductName", "VersionInfo", project.name)
    syncProduct.state = project.get("SyncProduct", "VersionInfo") == "1" ? .on : .off
    unitPopup.removeAllItems()
    unitPopup.addItems(withTitles: units.isEmpty ? ["(no units)"] : units.map { $0.file.path })
    unitPopup.isEnabled = !units.isEmpty
    loadUnit(0)
  }

  @objc private func selectUnit(_ sender: NSPopUpButton) {
    saveUnit()
    loadUnit(sender.indexOfSelectedItem)
  }

  private func loadUnit(_ index: Int) {
    guard units.indices.contains(index) else {
      unitIndex = 0
      unitFile.stringValue = "(no units)"
      for c in [compileCheck, cppUnitCheck, linkCheck, overrideUnitCheck] { c.isEnabled = false }
      buildCommand.string = ""
      priorityField.stringValue = ""
      return
    }
    unitIndex = index
    let unit = units[index]
    unitFile.stringValue = unit.file.path
    compileCheck.state = unit.compile ? .on : .off
    cppUnitCheck.state = unit.cpp ? .on : .off
    linkCheck.state = unit.link ? .on : .off
    overrideUnitCheck.state = project.get("OverrideBuildCmd", unit.section) == "1" ? .on : .off
    priorityField.stringValue = project.get("Priority", unit.section, "1000")
    buildCommand.string = project.get("BuildCmd", unit.section).replacingOccurrences(of: "<CRTAB>", with: "\n")
    for c in [compileCheck, cppUnitCheck, linkCheck, overrideUnitCheck] { c.isEnabled = true }
    buildCommand.isEditable = true
  }

  @objc private func unitChanged(_ sender: NSButton) { saveUnit() }

  private func saveUnit() {
    guard units.indices.contains(unitIndex) else { return }
    let section = units[unitIndex].section
    project.set("Compile", compileCheck.state == .on ? "1" : "0", section)
    project.set("CompileCpp", cppUnitCheck.state == .on ? "1" : "0", section)
    project.set("Link", linkCheck.state == .on ? "1" : "0", section)
    project.set("Priority", String(max(0, Int(priorityField.stringValue) ?? 1000)), section)
    project.set("OverrideBuildCmd", overrideUnitCheck.state == .on ? "1" : "0", section)
    project.set(
      "BuildCmd", buildCommand.string.replacingOccurrences(of: "\n", with: "<CRTAB>"), section)
  }

  func applyChanges() {
    saveUnit()
    project.set("Name", nameField.stringValue)
    project.set("Type", String(typePopup.indexOfSelectedItem))
    project.set("IsCpp", cppCheck.state == .on ? "1" : "0")
    project.set("Icon", iconField.stringValue)
    project.set("CompilerSet", String(compilerSet.indexOfSelectedItem))
    project.set("Compiler", compilerView.string.replacingOccurrences(of: "\n", with: "_@@_"))
    project.set("CppCompiler", cppCompilerView.string.replacingOccurrences(of: "\n", with: "_@@_"))
    project.set("Linker", linkerView.string.replacingOccurrences(of: "\n", with: "_@@_"))
    setList("Includes", includesView.string)
    setList("Libs", libsView.string)
    setList("ResourceIncludes", resourceIncludesView.string)
    project.set("ExeOutput", exeOutput.stringValue.trim)
    project.set("ObjectOutput", objectOutput.stringValue.trim)
    project.set("LogOutput", logOutput.stringValue.trim)
    project.set("LogOutputEnabled", logOutputCheck.state == .on ? "1" : "0")
    project.set("OverrideOutput", overrideOutputCheck.state == .on ? "1" : "0")
    project.set("OverrideOutputName", overrideOutput.stringValue.trim)
    project.set("UseCustomMakefile", customMakeCheck.state == .on ? "1" : "0")
    project.set("CustomMakefile", customMakefile.stringValue.trim)
    setList("MakeIncludes", makeIncludesView.string)
    project.set("IncludeVersionInfo", versionCheck.state == .on ? "1" : "0")
    project.set("Major", versionMajor.stringValue, "VersionInfo")
    project.set("Minor", versionMinor.stringValue, "VersionInfo")
    project.set("Release", versionRelease.stringValue, "VersionInfo")
    project.set("Build", versionBuild.stringValue, "VersionInfo")
    project.set("FileDescription", versionDescription.stringValue, "VersionInfo")
    project.set("ProductName", productName.stringValue, "VersionInfo")
    project.set("SyncProduct", syncProduct.state == .on ? "1" : "0", "VersionInfo")
    accepted = true
  }

  @objc func confirm() {
    applyChanges()
    NSApp.stopModal(withCode: .OK)
  }

  @objc func cancel() {
    accepted = false
    NSApp.abortModal()
  }
}

extension IDE {
  func projectOptionsSmoke() throws {
    guard testing, let project else { return }
    let originalName = project.get("Name", "Project", project.name)
    let cancelled = try ProjectOptionsPanel(project: project)
    guard cancelled.tabs.numberOfTabViewItems == 7, !cancelled.units.isEmpty else {
      throw Problem("Project Options tabs or unit list")
    }
    cancelled.nameField.stringValue = "Cancelled edit"
    guard cancelled.project.get("Name", "Project", cancelled.project.name) == originalName,
      project.get("Name", "Project", project.name) == originalName
    else {
      throw Problem("Project Options Cancel changed project data")
    }

    let accepted = try ProjectOptionsPanel(project: project)
    accepted.nameField.stringValue = "Accepted options test"
    accepted.applyChanges()
    guard accepted.accepted, accepted.project.get("Name") == "Accepted options test" else {
      throw Problem("Project Options OK did not return edits")
    }
    print("PASS: Project Options tabs, deferred edits and OK serialization")
  }

  func editProjectOptions(_ project: inout DevProject) throws -> Bool {
    guard !testing else { return false }
    let panel = try ProjectOptionsPanel(project: project)
    guard let updated = panel.run() else { return false }
    project = updated
    return true
  }
}
