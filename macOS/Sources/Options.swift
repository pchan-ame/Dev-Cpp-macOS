// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  var tools: [String: [String]] {
    defaults.dictionary(forKey: "externalTools") as? [String: [String]] ?? [:]
  }
  func configureTools() throws {
    var data = tools
    let names = data.keys.sorted()
    guard let i = choose("Tools", ["Add external tool…"] + names.map { "Remove: " + $0 }) else {
      return
    }
    if i == 0 {
      let panel = NSOpenPanel()
      panel.title = "Select executable"
      guard panel.runModal() == .OK, let file = panel.url else { return }
      guard FileManager.default.isExecutableFile(atPath: file.path) else {
        throw Problem("Select an executable file.")
      }
      guard let name = prompt("Tool name", file.lastPathComponent), !name.trim.isEmpty,
        let args = prompt("Arguments · <FILE> <PROJECT> <DIR>", "<FILE>")
      else { return }
      data[name] = [file.path] + (try args.arguments())
    } else {
      data.removeValue(forKey: names[i - 1])
    }
    defaults.set(data, forKey: "externalTools")
    menus()
  }
  func runTool(_ name: String) throws {
    guard let tool = tools[name], let path = tool.first, try saveAll() else { return }
    let dir =
      project?.root ?? selected?.url?.deletingLastPathComponent()
      ?? FileManager.default.homeDirectoryForCurrentUser
    let args = tool.dropFirst().map {
      $0.replacingOccurrences(of: "<FILE>", with: selected?.url?.path ?? "").replacingOccurrences(
        of: "<PROJECT>", with: project?.url.path ?? ""
      ).replacingOccurrences(of: "<DIR>", with: dir.path)
    }
    resetConsole()
    switchChannel("Console")
    try execute(Command(path, args), dir: dir, key: "Console") { status, _ in
      self.append("\nExit: \(status)\n", "Console")
    }
  }
  func shortcut(_ id: String) -> Int {
    (defaults.dictionary(forKey: "keys")?[id] as? Int) ?? ui.actions[id]?.shortcut ?? 0
  }
  func configureKeys() throws {
    let ids = supported.sorted()
    guard
      let i = choose(
        "Keyboard shortcuts", ["Restore defaults"] + ids.map { local($0, ui.actions[$0]?.name) })
    else { return }
    if i == 0 {
      defaults.removeObject(forKey: "keys")
      menus()
      return
    }
    let id = ids[i - 1]
    guard let combo = prompt("F1–F12, Ctrl+letter, Ctrl+Shift+letter or empty")?.uppercased().trim
    else { return }
    var code = 0
    if combo.hasPrefix("F"), let n = Int(combo.dropFirst()), (1...12).contains(n) {
      code = n + 111
    } else if let c = combo.last?.asciiValue, (65...90).contains(c),
      ["CTRL+", "CTRL+SHIFT+"].contains(String(combo.dropLast()))
    {
      code = Int(c) + (combo.contains("SHIFT") ? 24576 : 16384)
    } else if !combo.isEmpty {
      throw Problem("Invalid shortcut")
    }
    var keys = defaults.dictionary(forKey: "keys") ?? [:]
    if code != 0 { for other in ids where shortcut(other) == code { keys[other] = 0 } }
    keys[id] = code
    defaults.set(keys, forKey: "keys")
    menus()
  }
}

extension IDE {
  func packageManager(_ check: Bool) throws {
    let store = PackageStore.shared
    let packages = store.installed
    if check {
      var report = [String]()
      for url in packages {
        let missing = try store.verify(url)
        report.append(
          url.lastPathComponent + ": "
            + (missing.isEmpty ? "OK" : "Missing: " + missing.joined(separator: ", ")))
      }
      logs["Resources"] = report.isEmpty ? "No packages installed" : report.joined(separator: "\n")
      switchChannel("Resources")
      return
    }
    guard
      let i = choose(
        "Package Manager",
        ["Install .DevPak / .DevPackage…", "Verify installed files"]
          + packages.map(\.lastPathComponent))
    else { return }
    if i == 0 {
      let panel = NSOpenPanel()
      guard panel.runModal() == .OK, let url = panel.url else { return }
      let dest = try store.install(url)
      NSWorkspace.shared.open(dest)
    } else if i == 1 {
      try packageManager(true)
    } else {
      let package = packages[i - 2]
      guard
        let op = choose(
          package.lastPathComponent,
          ["Show in Finder", "Add include and library paths to project", "Uninstall"])
      else { return }
      if op == 0 {
        NSWorkspace.shared.open(package)
      } else if op == 1 {
        guard var p = project else { throw Problem("Open a project first.") }
        for (key, folder) in [("Includes", "include"), ("Libs", "lib")] {
          let dir = package.appendingPathComponent(folder).path
          if FileManager.default.fileExists(atPath: dir), !p.get(key).contains(dir) {
            p.set(
              key, [p.get(key), "\"" + dir + "\""].filter { !$0.isEmpty }.joined(separator: ";"))
          }
        }
        try p.save()
        project = p
      } else {
        try store.remove(package)
      }
    }
  }
}
