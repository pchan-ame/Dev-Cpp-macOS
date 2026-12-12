// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

private final class VariableWizardControls: NSObject, NSTextFieldDelegate {
  let name, getterName, setterName: NSTextField
  let getter, setter, inlineGetter, inlineSetter: NSButton
  private var oldGetter: String
  private var oldSetter: String

  init(
    name: NSTextField, getterName: NSTextField, setterName: NSTextField,
    getter: NSButton, setter: NSButton, inlineGetter: NSButton, inlineSetter: NSButton
  ) {
    self.name = name
    self.getterName = getterName
    self.setterName = setterName
    self.getter = getter
    self.setter = setter
    self.inlineGetter = inlineGetter
    self.inlineSetter = inlineSetter
    oldGetter = getterName.stringValue
    oldSetter = setterName.stringValue
  }

  func controlTextDidChange(_ notification: Notification) {
    guard notification.object as? NSTextField === name else { return }
    if getterName.stringValue == oldGetter {
      getterName.stringValue = "Get" + name.stringValue
      oldGetter = getterName.stringValue
    }
    if setterName.stringValue == oldSetter {
      setterName.stringValue = "Set" + name.stringValue
      oldSetter = setterName.stringValue
    }
  }

  @objc func updateEnabled(_ sender: Any?) {
    getterName.isEnabled = getter.state == .on
    inlineGetter.isEnabled = getter.state == .on
    setterName.isEnabled = setter.state == .on
    inlineSetter.isEnabled = setter.state == .on
  }
}

extension IDE {
  func newVariableWizard() throws {
    let candidates = try memberClassCandidates()
    guard !candidates.isEmpty else { throw Problem("Open a header containing a class first.") }

    let view = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 410))
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      stack.topAnchor.constraint(equalTo: view.topAnchor),
    ])

    func field(_ title: String, _ value: String = "") -> (NSTextField, NSStackView) {
      let label = NSTextField(labelWithString: local(title, title))
      label.widthAnchor.constraint(equalToConstant: 145).isActive = true
      let editor = NSTextField(string: value)
      let row = NSStackView(views: [label, editor])
      row.orientation = .horizontal
      row.alignment = .centerY
      row.spacing = 8
      row.widthAnchor.constraint(equalToConstant: 510).isActive = true
      return (editor, row)
    }
    func popup(_ title: String, _ values: [String]) -> (NSPopUpButton, NSStackView) {
      let label = NSTextField(labelWithString: local(title, title))
      label.widthAnchor.constraint(equalToConstant: 145).isActive = true
      let control = NSPopUpButton(frame: .zero, pullsDown: false)
      control.addItems(withTitles: values)
      let row = NSStackView(views: [label, control])
      row.orientation = .horizontal
      row.alignment = .centerY
      row.spacing = 8
      row.widthAnchor.constraint(equalToConstant: 510).isActive = true
      return (control, row)
    }
    func checkbox(_ title: String) -> NSButton {
      NSButton(checkboxWithTitle: local(title, title), target: nil, action: nil)
    }

    let (classPicker, classRow) = popup("Implement in class", candidates.map(\.label))
    stack.addArrangedSubview(classRow)
    let (type, typeRow) = field("Variable type", "int")
    stack.addArrangedSubview(typeRow)
    let (name, nameRow) = field("Variable name")
    stack.addArrangedSubview(nameRow)
    let (scope, scopeRow) = popup("Access scope", ["private", "protected", "public"])
    stack.addArrangedSubview(scopeRow)

    let getter = checkbox("Create member function to read from this variable")
    let (getterName, getterRow) = field("Getter name", "Get")
    let inlineGetter = checkbox("Inline getter in header")
    let setter = checkbox("Create member function to write to this variable")
    let (setterName, setterRow) = field("Setter name", "Set")
    let inlineSetter = checkbox("Inline setter in header")
    getterName.isEnabled = false
    inlineGetter.isEnabled = false
    setterName.isEnabled = false
    inlineSetter.isEnabled = false
    stack.addArrangedSubview(getter)
    stack.addArrangedSubview(getterRow)
    stack.addArrangedSubview(inlineGetter)
    stack.addArrangedSubview(setter)
    stack.addArrangedSubview(setterRow)
    stack.addArrangedSubview(inlineSetter)
    let note = NSTextField(
      labelWithString: local(
        "Non-inline accessors are added to the matching source file.",
        "Non-inline accessors are added to the matching source file."))
    stack.addArrangedSubview(note)

    let controls = VariableWizardControls(
      name: name, getterName: getterName, setterName: setterName, getter: getter,
      setter: setter, inlineGetter: inlineGetter, inlineSetter: inlineSetter)
    name.delegate = controls
    for button in [getter, setter] {
      button.target = controls
      button.action = #selector(VariableWizardControls.updateEnabled(_:))
    }
    controls.updateEnabled(nil)

    if let selectedURL = selected?.url {
      let openClassNames = Set(CxxMemberEditor.classes(in: selected?.text.string ?? "").map(\.name))
      if let candidate = candidates.first(where: {
        $0.file.standardizedFileURL == selectedURL.standardizedFileURL
          && openClassNames.contains($0.name)
      }) {
        classPicker.selectItem(withTitle: candidate.label)
      }
    }

    let alert = NSAlert()
    alert.messageText = local("New variable", "New variable")
    alert.accessoryView = view
    alert.addButton(withTitle: local("Create", "Create"))
    alert.addButton(withTitle: local("Cancel", "Cancel"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    guard candidates.indices.contains(classPicker.indexOfSelectedItem) else {
      throw Problem("Choose a class to receive the new variable.")
    }

    let candidate = candidates[classPicker.indexOfSelectedItem]
    let member = MemberVariableBlueprint(
      owner: candidate.name, type: type.stringValue, name: name.stringValue,
      access: scope.titleOfSelectedItem ?? "private", getter: getterName.stringValue,
      setter: setterName.stringValue, makeGetter: getter.state == .on,
      inlineGetter: inlineGetter.state == .on, makeSetter: setter.state == .on,
      inlineSetter: inlineSetter.state == .on)
    let sourceURL = ["cpp", "cc", "cxx"].map {
      candidate.file.deletingPathExtension().appendingPathExtension($0)
    }.first { file in
      FileManager.default.fileExists(atPath: file.path)
        || tabs.contains(where: { $0.url?.standardizedFileURL == file.standardizedFileURL })
    }
    let sourceText = sourceURL.flatMap(text(of:))
    let generated = try MemberVariableEditor.generate(
      member, header: text(of: candidate.file) ?? "", source: sourceText)

    try open(candidate.file)
    guard
      let headerTab = tabs.first(where: {
        $0.url?.standardizedFileURL == candidate.file.standardizedFileURL
      })
    else { throw Problem("Could not open the selected class header.") }
    headerTab.text.insertText(generated.header, replacementRange: headerTab.text.string.full)
    if let generatedSource = generated.implementation, let sourceURL {
      try open(sourceURL)
      guard
        let sourceTab = tabs.first(where: {
          $0.url?.standardizedFileURL == sourceURL.standardizedFileURL
        })
      else { throw Problem("Could not open the class source file.") }
      sourceTab.text.insertText(generatedSource, replacementRange: sourceTab.text.string.full)
      select(sourceTab)
      sourceTab.goto(sourceTab.lineStarts.count)
    } else {
      select(headerTab)
    }
  }
}
