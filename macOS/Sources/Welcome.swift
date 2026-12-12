// SPDX-License-Identifier: GPL-2.0-or-later
// Layout and button order correspond to LabelWelcome and ButtonNewDocument in main.dfm.
import AppKit

extension IDE {
  var theme: NSColor {
    [paper, rgb(0x1e1e1e), rgb(0x272822), rgb(0x002b36)][
      min(3, max(0, defaults.integer(forKey: "theme")))]
  }
  func environment() {
    guard
      let n = choose(
        local("EnviroOptions"),
        [
          local("Change Theme"), local("Editor Options", "Editor Options"),
          local("Change Language"),
          local("CompOptions"), local("Project Defaults", "Project Defaults"),
        ])
    else { return }
    if n > 0 {
      if n == 4 {
        environmentPreferences()
      } else {
        performAction(["", "EditorOptions", "Language", "CompOptions"][n])
      }
      return
    }
    guard
      let index = choose(
        local("Change Theme"), ["Dev-C++", "Visual Studio Dark", "Monokai", "Solarized Dark"])
    else { return }
    defaults.set(index, forKey: "theme")
    for tab in tabs {
      tab.text.backgroundColor = theme
      tab.scroll.backgroundColor = theme
    }
    welcome.layer?.backgroundColor = theme.cgColor
  }
  func welcomeScreen() {
    welcome.isHidden = selected != nil
    guard selected == nil else { return }
    welcome.subviews.forEach { $0.removeFromSuperview() }
    welcome.layer?.backgroundColor = theme.cgColor
    let files = testing ? [] : NSDocumentController.shared.recentDocumentURLs
    let recentLimit = EditorPreferences.recentLimit(in: defaults)
    let recentFiles = Array(files.prefix(recentLimit))
    let contentHeight = max(315, CGFloat(217 + recentFiles.count * 25))
    let content = Surface(.clear)
    content.frame = NSRect(x: 0, y: 0, width: 720, height: contentHeight)
    welcome.addSubview(content)
    welcome.arrange = { [weak welcome, weak content] in
      guard let welcome, let content else { return }
      content.setFrameOrigin(
        NSPoint(
          x: max(0, (welcome.bounds.width - 720) / 2),
          y: max(0, (welcome.bounds.height - contentHeight) / 2))
      )
    }
    func label(_ text: String, _ y: CGFloat, _ size: CGFloat, _ strong: Bool = false) {
      let l = NSTextField(labelWithString: text)
      l.alignment = .center
      l.font = .systemFont(ofSize: size, weight: strong ? .bold : .regular)
      l.textColor = strong ? ink : mint
      l.frame = NSRect(x: 0, y: y, width: 216, height: size * 1.5)
      content.addSubview(l)
    }
    let logo = NSImageView(image: NSApp.applicationIconImage)
    logo.frame = NSRect(x: 39, y: 24, width: 138, height: 138)
    content.addSubview(logo)
    label(local("WELCOME"), 164, 15, true)
    label("Dev-C++", 186, 28, true)
    label(local("Version") + " 6.3", 232, 13)
    button(content, local("Documentation"), "Help", 20, 253, 176).contentTintColor = rgb(0x86cdeb)
    for (i, cmd) in ["NewSource", "Open", "CompOptions"].enumerated() {
      let x = CGFloat(i * 158 + 245)
      let b = button(
        content, local(["New Document", "Open Document", "Options"][i]), cmd, x, 24, 146)
      b.frame.size.height = 102
      b.layer?.backgroundColor = panelColor.cgColor
      b.layer?.cornerRadius = 4
      let icon = image(cmd)
      icon?.size = NSSize(width: 42, height: 42)
      b.image = icon
      b.imagePosition = .imageAbove
      let extra = button(
        content, local(["Change Theme", "Editor Options", "Change Language"][i]),
        ["EnviroOptions", "EditorOptions", "Language"][i], x, 135, 146)
      extra.layer?.backgroundColor = line.cgColor
    }
    let recent = button(content, local("Recent Files"), "Open", 245, 181, 270)
    recent.alignment = .left
    recent.font = .systemFont(ofSize: 13, weight: .semibold)
    button(content, local("NewProject"), "NewProject", 535, 181, 171).alignment = .right
    for (i, file) in recentFiles.enumerated() {
      let item = button(
        content, file.lastPathComponent, "recent:\(i)", 245, 209 + CGFloat(i * 25), 461)
      item.alignment = .left
      item.toolTip = file.path
      item.contentTintColor = mint
    }
  }
  func tip() throws {
    let path = resources.appendingPathComponent(
      local("File") == "文件" ? "Chinese.tips" : "English.tips")
    let tips = try SourceText(data: Data(contentsOf: path)).value.components(separatedBy: "\n")
      .filter { !$0.trim.isEmpty && !$0.hasPrefix("#") }
    guard let hint = tips.randomElement() else { return }
    let alert = NSAlert()
    alert.messageText = local("ShowTips", "Tip of the day")
    alert.informativeText = hint.replacingOccurrences(of: "<CR>", with: "\n").replacingOccurrences(
      of: "<URL>", with: "\n"
    ).replacingOccurrences(of: "<UDESC>", with: " ")
    alert.runModal()
  }
}
