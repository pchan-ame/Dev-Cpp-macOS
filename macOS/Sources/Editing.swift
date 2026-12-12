// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func edit(_ key: String, _ t: Tab) throws {
    let view = t.text
    let s = view.string.ns
    let selection = view.selectedRange()
    let n = t.currentLine
    let range = s.lineRange(for: selection)
    let lines = s.substring(with: range)
    func replace(_ str: String, _ r: NSRange) { view.insertText(str, replacementRange: r) }
    func find(_ action: NSTextFinder.Action) {
      let item = NSMenuItem()
      item.tag = action.rawValue
      window.makeFirstResponder(view)
      view.performTextFinderAction(item)
    }
    switch key {
    case "Undo": window.firstResponder?.undoManager?.undo()
    case "Redo": window.firstResponder?.undoManager?.redo()
    case "Cut", "Paste", "Copy", "SelectAll":
      let cmd = ["Cut": "cut:", "Copy": "copy:", "Paste": "paste:", "SelectAll": "selectAll:"][key]!
      NSApp.sendAction(NSSelectorFromString(cmd), to: nil, from: self)
    case "Print": view.printView(nil)
    case "ExportRTF", "ExportHTML":
      let html = key == "ExportHTML"
      if let url = pick(t.name + (html ? ".html" : ".rtf")) {
        let data = try view.attributedString().data(
          from: view.string.full,
          documentAttributes: [.documentType: html ? NSAttributedString.DocumentType.html : .rtf])
        try data.write(to: url, options: .atomic)
      }
    case "FileProperties":
      let a = NSAlert()
      a.messageText = t.url?.path ?? t.name
      a.informativeText = status.stringValue
      a.runModal()
    case "EOL":
      if let i = choose("Line endings", ["LF", "CRLF", "CR"]) {
        t.doc.newline = ["\n", "\r\n", "\r"][i]
        t.dirty = true
        refresh(true)
      }
    case "Reopen":
      guard !t.dirty else { throw Problem("Save your changes first.") }
      if let url = t.url, let i = choose("Reopen with Encoding", SourceText.formats.map { $0.0 }) {
        let data = try SourceText(data: Data(contentsOf: url), as: i)
        _ = close(t)
        newTab(data, file: url)
      }
    case "Find", "Incremental": find(.showFindInterface)
    case "Replace", "ReplaceAll": find(.showReplaceInterface)
    case "SearchAgain": find(.nextMatch)
    case "RevSearchAgain": find(.previousMatch)
    case "FindAll", "ViewToDoList":
      guard
        let term = key == "ViewToDoList"
          ? "TODO" : prompt("Find in project and open files", s.substring(with: selection)),
        !term.isEmpty
      else { return }
      var sources = [(String, String)]()
      for tab in tabs { sources.append((tab.url?.path ?? tab.name, tab.text.string)) }
      for u in try project?.units ?? [] where !tabs.contains(where: { $0.url == u.file }) {
        if let text = try? SourceText(data: Data(contentsOf: u.file)) {
          sources.append((u.file.path, text.value))
        }
      }
      var results = [String]()
      for (name, src) in sources {
        for (i, line) in src.components(separatedBy: "\n").enumerated()
        where line.localizedCaseInsensitiveContains(term) {
          results.append("\(name):\(i+1): \(line)")
        }
      }
      logs["Find Results"] = results.joined(separator: "\n") + "\n\(results.count) matches\n"
      switchChannel("Find Results")
    case "AddToDo": if let what = prompt("TODO") { replace("// TODO: \(what)\n", selection) }
    case "GotoFunction": functions.performClick(nil)
    case "GotoLine": if let l = prompt("Go to line"), let i = Int(l) { t.goto(i) }
    case "BreakPoint": t.toggle(n)
    case "GotoBreakPoint":
      sidebar = "Debug"
      sideHidden = false
      refreshSide()
      arrange()
    case "Insert": if let text = prompt("Insert code") { replace(text, selection) }
    case "Toggle":
      if t.bookmarks.remove(n) == nil { t.bookmarks.insert(n) }
      status.stringValue += "    Bookmarks: \(t.bookmarks.sorted())"
    case "Goto":
      if let dest = t.bookmarks.sorted().first(where: { $0 > n }) ?? t.bookmarks.min() {
        t.goto(dest)
      }
    case "DeleteLine": replace("", range)
    case "DuplicateLine": replace(lines + (lines.hasSuffix("\n") ? "" : "\n") + lines, range)
    case "MoveSelUp", "MoveSelDown":
      var rows = view.string.components(separatedBy: "\n")
      let first = t.lineNumber(range.location) - 1
      let last = t.lineNumber(max(range.location, NSMaxRange(range) - 1)) - 1
      if key == "MoveSelUp", first > 0 {
        rows.insert(rows.remove(at: first - 1), at: last)
      } else if key == "MoveSelDown", last + 1 < rows.count {
        rows.insert(rows.remove(at: last + 1), at: first)
      } else {
        return
      }
      replace(rows.joined(separator: "\n"), view.string.full)
      t.goto(n + (key == "MoveSelUp" ? -1 : 1))
    case "ToggleCommentInline":
      let str = s.substring(with: selection)
      replace(
        str.hasPrefix("/*") && str.hasSuffix("*/")
          ? String(str.dropFirst(2).dropLast(2)) : "/*\(str)*/", selection)
    case "Comment", "Uncomment", "ToggleComment", "Indent", "Unindent":
      let uncomment = key == "Uncomment" || (key == "ToggleComment" && lines.trim.hasPrefix("//"))
      let str = lines.components(separatedBy: "\n").map { row -> String in
        if row.isEmpty { return row }
        if key == "Indent" { return "\t" + row }
        if key == "Unindent" {
          return String(
            row.dropFirst(
              row.hasPrefix("\t") ? 1 : row.prefix(4).prefix(while: { $0 == " " }).count))
        }
        if uncomment {
          return row.replacingOccurrences(
            of: #"^(\s*)// ?"#, with: "$1", options: .regularExpression)
        }
        return "// " + row
      }.joined(separator: "\n")
      replace(str, range)
      view.setSelectedRange(NSRange(location: range.location, length: str.ns.length))
    case "SwapHeaderSource":
      guard let file = t.url else { return }
      for ext
        in (["h", "hpp", "hh"].contains(file.pathExtension)
        ? ["cpp", "cc", "c", "cxx"] : ["h", "hpp", "hh"])
      {
        let pair = file.deletingPathExtension().appendingPathExtension(ext)
        if FileManager.default.fileExists(atPath: pair.path) {
          try open(pair)
          return
        }
      }
      throw Problem("No matching file in this directory.")
    default: break
    }
  }
}
