// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func environmentPreferences() {
    let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 190))
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 12
    accessory.addSubview(stack)
    stack.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: accessory.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: accessory.trailingAnchor),
      stack.topAnchor.constraint(equalTo: accessory.topAnchor),
    ])

    let defaultCpp = NSButton(
      checkboxWithTitle: local(
        "Default to C++ for new projects", "Default to C++ for new projects"),
      target: nil, action: nil)
    defaultCpp.state =
      EditorPreferences.bool("defaultCpp", default: true, in: defaults) ? .on : .off
    stack.addArrangedSubview(defaultCpp)

    let minimize = NSButton(
      checkboxWithTitle: local("Minimize on Run", "Minimize on Run"), target: nil, action: nil)
    minimize.state =
      EditorPreferences.bool("minimizeOnRun", default: false, in: defaults) ? .on : .off
    stack.addArrangedSubview(minimize)

    let label = NSTextField(
      labelWithString: local("Recent files on welcome page", "Recent files on welcome page"))
    label.widthAnchor.constraint(equalToConstant: 225).isActive = true
    let recent = NSPopUpButton(frame: .zero, pullsDown: false)
    recent.addItems(withTitles: ["0", "4", "8", "12", "15"])
    let count = EditorPreferences.recentLimit(in: defaults)
    recent.selectItem(withTitle: "\(count)")
    let row = NSStackView(views: [label, recent])
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = 12
    stack.addArrangedSubview(row)

    let alert = NSAlert()
    alert.messageText = local("Project Defaults", "Project Defaults")
    alert.accessoryView = accessory
    alert.addButton(withTitle: local("OK", "OK"))
    alert.addButton(withTitle: local("Cancel", "Cancel"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    defaults.set(defaultCpp.state == .on, forKey: "defaultCpp")
    defaults.set(minimize.state == .on, forKey: "minimizeOnRun")
    defaults.set(Int(recent.titleOfSelectedItem ?? "15") ?? 15, forKey: "recentLimit")
    welcomeScreen()
  }
}
