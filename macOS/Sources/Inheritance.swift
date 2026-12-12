// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

/// Lightweight class-browser fallback for named bases in the current translation unit.
struct ClassMembers {
  struct Inherited {
    let owner, base, member: String
    let line: Int
  }
  private static let declaration = try! NSRegularExpression(
    pattern: #"\b(?:class|struct)\s+(\w+)(?:\s*:\s*([^{};]+))?\s*\{"#)
  private static let member = try! NSRegularExpression(
    pattern: #"(?m)(?:^|[;}:])\s*(?:virtual\s+|static\s+)?(?:[\w:<>,*&]+[ \t]+)+(\w+)\s*(?=\(|;|=)"#
  )
  static func parse(_ text: String) -> [Inherited] {
    let source = text.ns
    var bases = [String: [String]]()
    var members = [String: [(String, Int)]]()
    for match in declaration.matches(in: text, range: text.full) {
      let name = source.substring(with: match.range(at: 1))
      let start = NSMaxRange(match.range)
      if match.range(at: 2).location != NSNotFound {
        bases[name] = source.substring(with: match.range(at: 2)).split(separator: ",").compactMap {
          $0.split(whereSeparator: \.isWhitespace).last.map(String.init)
        }
      }
      var end = start
      var depth = 1
      while depth > 0 && end < source.length {
        let c = source.character(at: end)
        if c == 123 { depth += 1 }
        if c == 125 { depth -= 1 }
        end += 1
      }
      guard depth == 0 else { continue }
      let body = source.substring(with: NSRange(location: start, length: end - start - 1))
      for m in member.matches(in: body, range: body.full) {
        let r = m.range(at: 1)
        let line = source.substring(to: start + r.location).components(separatedBy: "\n").count
        members[name, default: []].append((body.ns.substring(with: r), line))
      }
    }
    var result = [Inherited]()
    for owner in bases.keys.sorted() {
      var todo = bases[owner] ?? []
      var visited: Set<String> = [owner]
      while let base = todo.popLast() {
        guard visited.insert(base).inserted else { continue }
        for (member, line) in members[base] ?? [] {
          result.append(Inherited(owner: owner, base: base, member: member, line: line))
        }
        todo += bases[base] ?? []
      }
    }
    return result
  }
}
