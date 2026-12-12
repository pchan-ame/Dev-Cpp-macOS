// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func context(_ ids: [String], index: Int? = nil) -> NSMenu {
    let m = NSMenu()
    for id in ids {
      let item = m.addItem(
        withTitle: local(id, ui.actions[id]?.name), action: #selector(click(_:)), keyEquivalent: "")
      item.target = self
      item.identifier = NSUserInterfaceItemIdentifier(id + (index.map { ":\($0)" } ?? ""))
      item.image = image(id)
    }
    return m
  }
  func treeAction(_ key: String, _ index: Int) throws {
    guard var p = project else { throw Problem("Open a project first.") }
    if key.hasPrefix("Project") {
      let folders = p.folders
      var old = ""
      var new = ""
      if key != "ProjectNewFolder" {
        guard !folders.isEmpty, let i = choose(local(key, ui.actions[key]?.name), folders) else {
          return
        }
        old = folders[i]
      }
      if key != "ProjectRemoveFolder" {
        guard let name = prompt("Folder path (e.g. src/utils)", old), !name.trim.isEmpty else {
          return
        }
        new = name.trim
      }
      try p.moveFolder(old, to: new)
    } else {
      let units = try p.units
      guard units.indices.contains(index) else { return }
      let unit = units[index]
      let file = unit.file
      let tab = tabs.first { $0.url == file }
      switch key {
      case "UnitOpen":
        try open(file)
        return
      case "UnitHeader":
        try open(file)
        performAction("SwapHeaderSource")
        return
      case "UnitClose":
        if let tab { _ = close(tab) }
        return
      case "UnitRemove": try p.remove(index)
      case "UnitFolder":
        guard let i = choose("Move to folder", ["(root)"] + p.folders) else { return }
        p.set("Folder", i == 0 ? "" : p.folders[i - 1], unit.section)
      case "UnitRename":
        guard let name = prompt("Rename file", file.lastPathComponent), !name.isEmpty,
          name != file.lastPathComponent,
          name.ns.lastPathComponent == name, !name.contains("\\"), !name.contains("\n")
        else { return }
        let dest = file.deletingLastPathComponent().appendingPathComponent(name)
        let old = p.get("FileName", unit.section).replacingOccurrences(of: "\\", with: "/")
        p.set(
          "FileName", old.ns.deletingLastPathComponent.ns.appendingPathComponent(name), unit.section
        )
        try FileManager.default.moveItem(at: file, to: dest)
        do { try p.save() } catch {
          try FileManager.default.moveItem(at: dest, to: file)
          throw error
        }
        tab?.url = dest
        project = p
        refresh(true)
        return
      default: return
      }
    }
    try p.save()
    project = p
    refresh(true)
  }
  func watchAction(_ key: String, _ index: Int) throws {
    guard watches.indices.contains(index) else { return }
    switch key {
    case "EditWatch":
      if let name = prompt("Watch", watches[index]), !name.isEmpty { watches[index] = name }
    case "RemoveWatch": watches.remove(at: index)
    case "ModifyWatch":
      let name = watches[index]
      guard name.range(of: #"^[A-Za-z_]\w*$"#, options: .regularExpression) != nil else {
        throw Problem("Select a variable")
      }
      if let value = prompt("Set \(name) to") {
        try debugCommand(
          (lastBuild?.windows == true ? "set variable " : "expression ") + name + " = " + value)
      }
    default: try debugCommand("frame variable " + watches[index])
    }
    refreshSide()
  }
  func reportAction(_ key: String) throws {
    switch key {
    case "MsgCopy": output.copy(nil)
    case "MsgCopyAll":
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(output.string, forType: .string)
    case "MsgSelAll": output.selectAll(nil)
    case "MsgSaveAll":
      if let file = pick(channel + ".txt") {
        try output.string.write(to: file, atomically: true, encoding: .utf8)
      }
    case "MsgClear":
      if channel == "Console" {
        resetConsole()
      } else {
        logs[channel] = ""
        output.string = ""
      }
    default: break
    }
  }
  func export(_ key: String) throws {
    if key == "ExportTex", let t = selected, let file = pick(t.name + ".tex") {
      let text =
        "\\documentclass{article}\n\\begin{document}\n\\begin{verbatim}\n" + t.text.string
        + "\n\\end{verbatim}\n\\end{document}\n"
      try text.write(to: file, atomically: true, encoding: .utf8)
      return
    }
    guard let project, let path = pick(project.name + ".html") else { return }
    func html(_ text: String) -> String {
      text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
    }
    var page = "<!DOCTYPE html><meta charset=utf-8><title>\(html(project.name))</title>"
    for unit in try project.units {
      let text =
        try tabs.first(where: { $0.url == unit.file })?.text.string
        ?? SourceText(data: Data(contentsOf: unit.file)).value
      page += "<h2>\(html(unit.file.lastPathComponent))</h2><pre>\(html(text))</pre>"
    }
    try page.write(to: path, atomically: true, encoding: .utf8)
  }
}
