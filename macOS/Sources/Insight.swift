// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func insight(_ key: String, _ tab: Tab) throws {
    let method =
      [
        "CodeCompletion": "completion", "GotoDeclEditor": "declaration",
        "GotoImplEditor": "definition", "Insight": "hover",
      ][key] ?? "definition"
    let dir =
      project?.root ?? tab.url?.deletingLastPathComponent()
      ?? FileManager.default.temporaryDirectory
    let file = tab.url ?? dir.appendingPathComponent("Untitled.cpp")
    let text = tab.text.string
    let pos = tab.text.selectedRange().location
    let line = tab.currentLine - 1
    var flags = try (defaults.string(forKey: "flags") ?? "").arguments()
    if let p = project {
      for path in try p.get("Includes").arguments(list: true) {
        flags += ["-I", try p.path(path).path]
      }
      flags += try p.get(file.pathExtension == "c" ? "Compiler" : "CppCompiler").arguments()
    }
    status.stringValue = "clangd…"
    language.query(
      method, root: dir, file: file, text: text, line: line, column: pos - tab.lineStarts[line],
      options: flags
    ) { [weak self, weak tab] response in
      guard let self, let tab, self.selected === tab, tab.text.string == text,
        tab.text.selectedRange().location == pos
      else { return }
      typealias JSON = LanguageServer.JSON
      self.refresh(false)
      switch method {
      case "completion":
        let result = try? response.get()
        let items = (result as? JSON)?["items"] as? [JSON] ?? result as? [JSON] ?? []
        tab.text.semantic = items.compactMap {
          $0["filterText"] as? String ?? $0["insertText"] as? String
        }
        tab.text.complete(nil)
        tab.text.semantic.removeAll()
      case "hover":
        let result = (try? response.get()) as? JSON
        let info =
          (result?["contents"] as? JSON)?["value"] as? String ?? result?["contents"] as? String
        self.logs["Find Results"] = info ?? "No type information here."
        self.switchChannel("Find Results")
      default:
        self.attempt {
          let result = try response.get()
          guard let item = (result as? [JSON])?.first ?? result as? JSON,
            let uri = item["uri"] as? String, let url = URL(string: uri), url.isFileURL,
            let range = item["range"] as? JSON, let start = range["start"] as? [String: Int],
            let row = start["line"], let column = start["character"]
          else {
            throw Problem("No matching " + method)
          }
          try self.open(url)
          self.selected?.goto(row + 1, column: column + 1)
        }
      }
    }
  }
}
