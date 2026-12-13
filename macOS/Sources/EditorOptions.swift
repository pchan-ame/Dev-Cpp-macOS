// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func editorOptions() {
    let d = defaults
    let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 590))
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.distribution = .fill
    stack.spacing = 10
    accessory.addSubview(stack)
    stack.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: accessory.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: accessory.trailingAnchor),
      stack.topAnchor.constraint(equalTo: accessory.topAnchor),
    ])

    func checkbox(_ key: String, _ title: String, _ fallback: Bool) -> NSButton {
      let button = NSButton(checkboxWithTitle: local(title, title), target: nil, action: nil)
      button.state = EditorPreferences.bool(key, default: fallback, in: d) ? .on : .off
      button.setContentHuggingPriority(.required, for: .vertical)
      stack.addArrangedSubview(button)
      return button
    }
    func row(_ title: String, _ control: NSView) {
      let label = NSTextField(labelWithString: local(title, title))
      let horizontal = NSStackView(views: [label, control])
      horizontal.orientation = .horizontal
      horizontal.alignment = .centerY
      horizontal.spacing = 14
      label.widthAnchor.constraint(equalToConstant: 130).isActive = true
      control.widthAnchor.constraint(greaterThanOrEqualToConstant: 250).isActive = true
      stack.addArrangedSubview(horizontal)
    }

    let families = NSFontManager.shared.availableFontFamilies.filter { family in
      guard let font = NSFont(name: family, size: 14) else { return false }
      return font.fontDescriptor.symbolicTraits.contains(.monoSpace)
    }.sorted()
    let fontNames = Array(Set(families + ["Menlo", "Monaco", "Courier"])).sorted()
    let fontMenu = NSPopUpButton(frame: .zero, pullsDown: false)
    fontMenu.addItems(withTitles: fontNames)
    let fontName = d.string(forKey: "fontFamily") ?? "Menlo"
    if fontNames.contains(fontName) { fontMenu.selectItem(withTitle: fontName) }
    row("Editor font", fontMenu)

    let fontSize = NSPopUpButton(frame: .zero, pullsDown: false)
    fontSize.addItems(withTitles: (9...48).map(String.init))
    let selectedFontSize = min(max(EditorPreferences.integer("font", default: 14, in: d), 9), 48)
    fontSize.selectItem(withTitle: "\(selectedFontSize)")
    row("Font size", fontSize)

    let tabWidth = NSPopUpButton(frame: .zero, pullsDown: false)
    tabWidth.addItems(withTitles: (1...16).map(String.init))
    let selectedTabWidth = min(max(EditorPreferences.integer("tabWidth", default: 4, in: d), 1), 16)
    tabWidth.selectItem(withTitle: "\(selectedTabWidth)")
    row("Tab width", tabWidth)

    let defaultEncoding = NSPopUpButton(frame: .zero, pullsDown: false)
    defaultEncoding.addItems(withTitles: SourceText.formats.map { $0.0 })
    defaultEncoding.selectItem(at: EditorPreferences.defaultEncodingIndex(in: d))
    row("Default encoding", defaultEncoding)

    stack.addArrangedSubview(NSBox())
    let autoIndent = checkbox("autoIndent", "Auto indent", true)
    let addIndent = checkbox("addIndent", "Indent after brace", true)
    let useTabs = checkbox("useTabs", "Use tab characters", true)
    let gutter = checkbox("showGutter", "Show editor gutter", true)
    let numbers = checkbox("lineNumbers", "Show line numbers", true)
    let trim = checkbox("trimTrailingSpaces", "Trim trailing spaces on save", false)
    let backups = checkbox("backupFiles", "Create file backups", false)

    stack.addArrangedSubview(NSBox())
    let autoSaveEnabled = checkbox("autoSaveEnabled", "Enable editor autosave", false)
    let autoSaveInterval = NSPopUpButton(frame: .zero, pullsDown: false)
    autoSaveInterval.addItems(withTitles: (1...60).map(String.init))
    let interval = min(max(EditorPreferences.integer("autoSaveInterval", default: 1, in: d), 1), 60)
    autoSaveInterval.selectItem(withTitle: "\(interval)")
    row("Autosave interval (minutes)", autoSaveInterval)

    let autoSaveFilter = NSPopUpButton(frame: .zero, pullsDown: false)
    autoSaveFilter.addItems(withTitles: [
      local("Current file", "Current file"), local("All open files", "All open files"),
      local("Project files", "Project files"),
    ])
    autoSaveFilter.selectItem(at: min(max(d.integer(forKey: "autoSaveFilter"), 0), 2))
    row("Autosave files", autoSaveFilter)

    let autoSaveMode = NSPopUpButton(frame: .zero, pullsDown: false)
    autoSaveMode.addItems(withTitles: [
      local("Overwrite original", "Overwrite original"),
      local("Unix timestamp copy", "Unix timestamp copy"),
      local("Date and time copy", "Date and time copy"),
    ])
    autoSaveMode.selectItem(at: min(max(d.integer(forKey: "autoSaveMode"), 0), 2))
    row("Autosave filename mode", autoSaveMode)

    let alert = NSAlert()
    alert.messageText = local("EditorOptions", "Editor Options")
    alert.accessoryView = accessory
    alert.addButton(withTitle: local("OK", "OK"))
    alert.addButton(withTitle: local("Cancel", "Cancel"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }

    d.set(fontMenu.title, forKey: "fontFamily")
    d.set(Int(fontSize.titleOfSelectedItem ?? "14") ?? 14, forKey: "font")
    d.set(Int(tabWidth.titleOfSelectedItem ?? "4") ?? 4, forKey: "tabWidth")
    d.set(defaultEncoding.indexOfSelectedItem, forKey: "defaultEncoding")
    d.set(autoIndent.state == .on, forKey: "autoIndent")
    d.set(addIndent.state == .on, forKey: "addIndent")
    d.set(useTabs.state == .on, forKey: "useTabs")
    d.set(gutter.state == .on, forKey: "showGutter")
    d.set(numbers.state == .on, forKey: "lineNumbers")
    d.set(trim.state == .on, forKey: "trimTrailingSpaces")
    d.set(backups.state == .on, forKey: "backupFiles")
    d.set(autoSaveEnabled.state == .on, forKey: "autoSaveEnabled")
    d.set(Int(autoSaveInterval.titleOfSelectedItem ?? "1") ?? 1, forKey: "autoSaveInterval")
    d.set(autoSaveFilter.indexOfSelectedItem, forKey: "autoSaveFilter")
    d.set(autoSaveMode.indexOfSelectedItem, forKey: "autoSaveMode")
    applyEditorPreferences()
  }

  func applyEditorPreferences() {
    let font = EditorPreferences.font(in: defaults)
    let style = EditorPreferences.paragraphStyle(for: font, in: defaults)
    for tab in tabs {
      tab.text.font = font
      tab.text.defaultParagraphStyle = style
      if tab.text.string.ns.length > 0 {
        tab.text.textStorage?.addAttributes(
          [.font: font, .paragraphStyle: style], range: tab.text.string.full)
      }
      tab.refresh()
      tab.gutter.needsDisplay = true
    }
    configureAutoSave()
    arrange()
  }
}
