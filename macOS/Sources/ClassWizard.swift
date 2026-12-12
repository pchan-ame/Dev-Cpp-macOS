// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func newClassWizard() throws {
    let area = NSView(frame: NSRect(x: 0, y: 0, width: 510, height: 330))
    func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 155) {
      let field = NSTextField(labelWithString: local(text, text))
      field.frame = NSRect(x: x, y: y, width: width, height: 22)
      area.addSubview(field)
    }
    func text(_ value: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 326) -> NSTextField {
      let field = NSTextField(string: value)
      field.frame = NSRect(x: x, y: y, width: width, height: 25)
      area.addSubview(field)
      return field
    }
    func check(_ title: String, _ x: CGFloat, _ y: CGFloat, _ selected: Bool = false) -> NSButton {
      let control = NSButton(checkboxWithTitle: local(title, title), target: nil, action: nil)
      control.frame = NSRect(x: x, y: y, width: 260, height: 22)
      control.state = selected ? .on : .off
      area.addSubview(control)
      return control
    }

    let className = text("", 165, 298)
    label("Class name", 8, 300)
    let args = text("", 165, 266)
    label("Constructor arguments", 8, 268)
    let makeConstructor = check("Create constructor", 165, 237)
    let makeDestructor = check("Create destructor", 325, 237)
    let inherit = check("Inherit from a base class", 8, 203)
    let baseName = text("", 165, 170)
    label("Base class", 8, 172)
    let access = NSPopUpButton(frame: NSRect(x: 165, y: 137, width: 326, height: 25))
    access.addItems(withTitles: ["public", "protected", "private"])
    area.addSubview(access)
    label("Inheritance access", 8, 139)
    let baseHeader = text("", 165, 104)
    label("Base header", 8, 106)

    let addToProject = check("Add generated files to the open project", 8, 67, project != nil)
    addToProject.isEnabled = project != nil
    let location = NSTextField(
      labelWithString: project?.root.path ?? selected?.url?.deletingLastPathComponent().path
        ?? FileManager.default.homeDirectoryForCurrentUser.path)
    location.frame = NSRect(x: 8, y: 29, width: 430, height: 22)
    location.lineBreakMode = .byTruncatingMiddle
    location.toolTip = location.stringValue
    area.addSubview(location)
    let browse = NSButton(
      title: local("Choose folder…", "Choose folder…"), target: nil, action: nil)
    browse.frame = NSRect(x: 405, y: 62, width: 95, height: 27)
    browse.target = self
    browse.action = #selector(chooseClassFolder(_:))
    area.addSubview(browse)
    classFolderField = location

    inherit.target = self
    inherit.action = #selector(toggleClassInheritance(_:))
    baseName.isEnabled = false
    baseHeader.isEnabled = false
    access.isEnabled = false

    let alert = NSAlert()
    alert.messageText = local("New class", "New class")
    alert.accessoryView = area
    alert.addButton(withTitle: local("Create", "Create"))
    alert.addButton(withTitle: local("Cancel", "Cancel"))
    guard alert.runModal() == .alertFirstButtonReturn else {
      classFolderField = nil
      return
    }
    classFolderField = nil

    let name = className.stringValue.trim
    guard name.range(of: #"^[A-Za-z_][A-Za-z_0-9]*$"#, options: .regularExpression) != nil else {
      throw Problem("Enter a valid C++ class identifier.")
    }
    let base = inherit.state == .on ? baseName.stringValue.trim : ""
    if !base.isEmpty
      && base.range(of: #"^[A-Za-z_][A-Za-z_0-9:]*$"#, options: .regularExpression) == nil
    {
      throw Problem("Enter a valid base class name.")
    }
    guard inherit.state != .on || !base.isEmpty else {
      throw Problem("Enter the base class name.")
    }
    let folder = URL(fileURLWithPath: location.stringValue, isDirectory: true).standardizedFileURL
    let headerURL = folder.appendingPathComponent(name + ".h")
    let sourceURL = folder.appendingPathComponent(name + ".cpp")
    let blueprint = ClassBlueprint(
      name: name, arguments: args.stringValue.trim, baseName: base,
      baseHeader: inherit.state == .on ? baseHeader.stringValue.trim : "",
      access: access.titleOfSelectedItem ?? "public",
      constructor: makeConstructor.state == .on, destructor: makeDestructor.state == .on)
    try createClass(
      blueprint, headerURL: headerURL, sourceURL: sourceURL, addToProject: addToProject.state == .on
    )
  }

  @objc private func toggleClassInheritance(_ sender: NSButton) {
    guard let area = sender.superview else { return }
    for control in area.subviews
    where control.frame.minY == 104 || control.frame.minY == 137 || control.frame.minY == 170 {
      (control as? NSControl)?.isEnabled = sender.state == .on
    }
  }

  @objc private func chooseClassFolder(_ sender: NSButton) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    if let current = classFolderField?.stringValue {
      panel.directoryURL = URL(fileURLWithPath: current)
    }
    if panel.runModal() == .OK, let url = panel.url {
      classFolderField?.stringValue = url.path
      classFolderField?.toolTip = url.path
    }
  }

  func createClass(
    _ blueprint: ClassBlueprint, headerURL: URL, sourceURL: URL, addToProject: Bool
  ) throws {
    let header = headerURL.standardizedFileURL
    let source = sourceURL.standardizedFileURL
    guard header != source, !FileManager.default.fileExists(atPath: header.path),
      !FileManager.default.fileExists(atPath: source.path)
    else { throw Problem("A generated class file already exists.") }
    guard !addToProject || project != nil else {
      throw Problem("Open a project before adding generated class files.")
    }
    let generated = try ClassFileGenerator.generate(blueprint, headerName: header.lastPathComponent)
    var updated = project
    if addToProject {
      try updated?.add(header)
      try updated?.add(source)
    }
    try FileManager.default.createDirectory(
      at: header.deletingLastPathComponent(), withIntermediateDirectories: true)
    try ProjectTemplate.writeNew([
      (header, Data(generated.header.utf8)), (source, Data(generated.source.utf8)),
    ])
    do {
      try updated?.save()
    } catch {
      try? FileManager.default.removeItem(at: header)
      try? FileManager.default.removeItem(at: source)
      throw error
    }
    project = updated
    refresh(true)
    try open(source)
    try open(header)
    if let sourceTab = tabs.first(where: { $0.url == source }) { select(sourceTab) }
  }
}
