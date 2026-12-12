// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

struct SymbolIndex {
  struct Entry {
    let file: URL?
    let name: String
    let line: Int
  }
  private struct Cached {
    let date: Date
    let entries: [Entry]
  }
  private var cache = [URL: Cached]()
  var mode = "BrowserViewCurrent"
  var headers = [URL]()
  var inherited = false
  var entries = [Entry]()
  mutating func update(_ tabs: [Tab], selected: Tab?, project: DevProject?) {
    entries.removeAll(keepingCapacity: true)
    if mode == "BrowserViewIncludes" {
      entries = headers.map { Entry(file: $0, name: $0.lastPathComponent, line: 1) }
      return
    }
    let units = (try? project?.units) ?? []
    let files = Set(units.map(\.file))
    for tab in tabs {
      if mode == "BrowserViewCurrent" && tab !== selected { continue }
      if mode == "BrowserViewProject" && tab.url.map(files.contains) != true { continue }
      if inherited {
        for item in ClassMembers.parse(tab.text.string) {
          entries.append(
            Entry(
              file: tab.url, name: item.owner + " ← " + item.base + "::" + item.member,
              line: item.line))
        }
      }
      entries += tab.symbols.map { Entry(file: tab.url, name: $0.0, line: $0.1) }
    }
    guard mode != "BrowserViewCurrent" else { return }
    let open = Set(tabs.compactMap(\.url))
    for file in units.map(\.file) where !open.contains(file) {
      guard
        let stamp = try? file.resourceValues(forKeys: [.contentModificationDateKey])
          .contentModificationDate
      else { continue }
      if let saved = cache[file], saved.date == stamp {
        entries += saved.entries
        continue
      }
      guard let text = try? SourceText(data: Data(contentsOf: file)).value else { continue }
      let indexed = symbolPattern.matches(in: text, range: text.full).map { m in
        let r = m.range(at: m.range(at: 1).location == NSNotFound ? 2 : 1)
        let line = text.ns.substring(to: r.location).reduce(1) { $0 + ($1 == "\n" ? 1 : 0) }
        return Entry(file: file, name: text.ns.substring(with: r), line: line)
      }
      cache[file] = Cached(date: stamp, entries: indexed)
      entries += indexed
    }
  }
}

extension IDE {
  func browserAction(_ key: String) throws {
    sidebar = "Classes"
    sideHidden = false
    arrange()
    switch key {
    case "BrowserViewIncludes": try inspectHeaders()
    case "BrowserShowInherited": symbols.inherited.toggle()
    case "BrowserNewClass": performAction("NewClass")
    case "BrowserNewVar", "BrowserNewMember":
      guard let t = selected, let type = prompt("Type", "int"), let name = prompt("Name"),
        !name.isEmpty
      else { return }
      var text = type + " " + name
      if key == "BrowserNewMember" {
        guard let args = prompt("Parameters") else { return }
        text += "(" + args + ")"
      }
      t.text.insertText(text + ";\n", replacementRange: t.text.selectedRange())
    case "BrowserGotoDeclaration", "BrowserGotoDefinition":
      if let t = selected {
        try insight(key == "BrowserGotoDeclaration" ? "GotoDeclEditor" : "GotoImplEditor", t)
      }
    default: symbols.mode = key
    }
    refreshSide()
  }
}
