// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

struct CxxClassCandidate {
  let name: String
  let file: URL
  let label: String
}

extension IDE {
  func newMemberWizard() throws {
    let candidates = try memberClassCandidates()
    guard !candidates.isEmpty else { throw Problem("Open a header containing a class first.") }

    let area = NSView(frame: NSRect(x: 0, y: 0, width: 510, height: 360))
    func label(_ title: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 155) {
      let control = NSTextField(labelWithString: local(title, title))
      control.frame = NSRect(x: x, y: y, width: width, height: 22)
      area.addSubview(control)
    }
    func field(_ value: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 330) -> NSTextField {
      let control = NSTextField(string: value)
      control.frame = NSRect(x: x, y: y, width: width, height: 25)
      area.addSubview(control)
      return control
    }
    func checkbox(_ title: String, _ x: CGFloat, _ y: CGFloat, _ checked: Bool = false) -> NSButton
    {
      let control = NSButton(checkboxWithTitle: local(title, title), target: nil, action: nil)
      control.frame = NSRect(x: x, y: y, width: 235, height: 22)
      control.state = checked ? .on : .off
      area.addSubview(control)
      return control
    }

    let classPopup = NSPopUpButton(frame: NSRect(x: 165, y: 324, width: 330, height: 25))
    classPopup.addItems(withTitles: candidates.map(\.label))
    area.addSubview(classPopup)
    label("Implement in class", 8, 326)
    let returnType = field("void", 165, 292)
    label("Return type", 8, 294)
    let name = field("", 165, 260)
    label("Function name", 8, 262)
    let arguments = field("", 165, 228)
    label("Arguments", 8, 230)
    let access = NSPopUpButton(frame: NSRect(x: 165, y: 196, width: 330, height: 25))
    access.addItems(withTitles: ["private", "protected", "public"])
    access.selectItem(withTitle: "public")
    area.addSubview(access)
    label("Access scope", 8, 198)
    let isStatic = checkbox("Static", 8, 160)
    let isVirtual = checkbox("Virtual", 175, 160)
    let isPure = checkbox("Pure virtual", 8, 130)
    let isInline = checkbox("Inline in header", 175, 130)
    let todo = checkbox("Add TODO comment", 8, 94, true)
    label(
      "A source/header pair is required unless the member is inline or pure virtual.", 8, 48, 490)

    let alert = NSAlert()
    alert.messageText = local("New member function", "New member function")
    alert.accessoryView = area
    alert.addButton(withTitle: local("Create", "Create"))
    alert.addButton(withTitle: local("Cancel", "Cancel"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }

    let candidate = candidates[classPopup.indexOfSelectedItem]
    if isStatic.state == .on && (isVirtual.state == .on || isPure.state == .on) {
      throw Problem("A member cannot be both static and virtual.")
    }
    if isPure.state == .on && isInline.state == .on {
      throw Problem("A pure virtual member cannot have an inline body.")
    }
    let blueprint = MemberFunctionBlueprint(
      owner: candidate.name, returnType: returnType.stringValue.trim,
      name: name.stringValue.trim, arguments: arguments.stringValue.trim,
      access: access.titleOfSelectedItem ?? "public", isStatic: isStatic.state == .on,
      isVirtual: isVirtual.state == .on, isPure: isPure.state == .on,
      isInline: isInline.state == .on, addTodo: todo.state == .on)
    try addMemberFunction(blueprint, to: candidate.file)
  }

  func memberClassCandidates() throws -> [CxxClassCandidate] {
    let headerExtensions: Set<String> = ["h", "hh", "hpp", "hxx"]
    var files = tabs.compactMap(\.url).filter {
      headerExtensions.contains($0.pathExtension.lowercased())
    }
    files += try (project?.units ?? []).map(\.file).filter {
      headerExtensions.contains($0.pathExtension.lowercased())
    }
    var seen = Set<URL>()
    var result = [CxxClassCandidate]()
    for file in files where seen.insert(file.standardizedFileURL).inserted {
      guard let content = text(of: file) else { continue }
      for type in CxxMemberEditor.classes(in: content) {
        result.append(
          CxxClassCandidate(
            name: type.name, file: file,
            label: "\(type.name)  —  \(file.lastPathComponent)"))
      }
    }
    return result.sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
  }

  func text(of file: URL) -> String? {
    if let tab = tabs.first(where: { $0.url?.standardizedFileURL == file.standardizedFileURL }) {
      return tab.text.string
    }
    guard let data = try? Data(contentsOf: file) else { return nil }
    return try? SourceText(data: data).value
  }

  func addMemberFunction(_ member: MemberFunctionBlueprint, to headerURL: URL) throws {
    let headerContent = text(of: headerURL) ?? ""
    let updatedHeader = try CxxMemberEditor.insert(member, into: headerContent)
    var sourceURL: URL?
    var updatedSource = ""
    if !member.isPure && !member.isInline {
      sourceURL = ["cpp", "cc", "cxx"].map {
        headerURL.deletingPathExtension().appendingPathExtension($0)
      }.first { candidate in
        FileManager.default.fileExists(atPath: candidate.path)
          || tabs.contains(where: { $0.url?.standardizedFileURL == candidate.standardizedFileURL })
      }
      guard let sourceURL, let sourceContent = text(of: sourceURL) else {
        throw Problem("No matching implementation file found beside the class header.")
      }
      updatedSource = sourceContent
      if !updatedSource.isEmpty && !updatedSource.hasSuffix("\n") && !updatedSource.hasSuffix("\r")
      {
        updatedSource += "\n"
      }
      updatedSource += member.definition
    }

    let headerTab: Tab
    if let existing = tabs.first(where: {
      $0.url?.standardizedFileURL == headerURL.standardizedFileURL
    }) {
      headerTab = existing
    } else {
      try open(headerURL)
      guard let opened = selected else { throw Problem("Could not open the class header.") }
      headerTab = opened
    }
    let sourceTab: Tab?
    if let sourceURL {
      if let existing = tabs.first(where: {
        $0.url?.standardizedFileURL == sourceURL.standardizedFileURL
      }) {
        sourceTab = existing
      } else {
        try open(sourceURL)
        sourceTab = selected
      }
    } else {
      sourceTab = nil
    }
    headerTab.text.insertText(updatedHeader, replacementRange: headerTab.text.string.full)
    if let sourceTab {
      sourceTab.text.insertText(updatedSource, replacementRange: sourceTab.text.string.full)
    }
    select(sourceTab ?? headerTab)
    if let sourceTab { sourceTab.goto(sourceTab.lineStarts.count) }
  }
}
