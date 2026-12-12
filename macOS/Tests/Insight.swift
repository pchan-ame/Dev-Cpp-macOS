// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

@main struct CheckInsight {
  static let service = LanguageServer()
  static let root = FileManager.default.temporaryDirectory
  static let code = "struct Point { int height; };\nint main(){ Point p; return p.height; }"
  static func main() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 25) {
      print("clangd timeout")
      exit(1)
    }
    test(0)
    dispatchMain()
  }
  static func test(_ n: Int) {
    if n == 4 {
      print("PASS: clangd member completion, declaration, definition, hover")
      exit(0)
    }
    let method = ["completion", "declaration", "definition", "hover"][n]
    let offset =
      (code.ns.range(of: "p.height").location + 2) - code.ns.range(of: "int main").location
    let text = n == 0 ? code.replacingOccurrences(of: "p.height", with: "p.he") : code
    service.query(
      method, root: root, file: root.appendingPathComponent("insight-中文.cpp"), text: text, line: 1,
      column: offset + 2, options: []
    ) { response in
      do {
        typealias JSON = LanguageServer.JSON
        let result = try response.get()
        let obj = result as? JSON
        if method == "completion" {
          let choices = obj?["items"] as? [JSON] ?? []
          if !choices.contains(where: {
            $0["filterText"] as? String == "height" || $0["insertText"] as? String == "height"
          }) {
            throw Problem("No member: \(result)")
          }
        } else if method == "hover" {
          if !String(describing: obj?["contents"]).contains("height") {
            throw Problem("Bad hover: \(result)")
          }
        } else {
          let range = (result as? [JSON])?.first?["range"] as? JSON
          guard let start = range?["start"] as? [String: Int], start["line"] == 0,
            start["character"] == 19
          else { throw Problem("Incorrect \(method): \(result)") }
        }
        test(n + 1)
      } catch {
        print(error.localizedDescription)
        exit(1)
      }
    }
  }
}
