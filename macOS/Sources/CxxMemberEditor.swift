// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

struct CxxClassLocation: Hashable {
  let name: String
  let isStruct: Bool
}

struct MemberFunctionBlueprint {
  let owner: String
  let returnType: String
  let name: String
  let arguments: String
  let access: String
  let isStatic: Bool
  let isVirtual: Bool
  let isPure: Bool
  let isInline: Bool
  let addTodo: Bool

  var declaration: String {
    let qualifier = isStatic ? "static " : (isVirtual || isPure ? "virtual " : "")
    let inlineBody =
      addTodo
      ? " {\n\t\t\t/* TODO: Define \(owner)::\(name) */\n\t\t}"
      : " {\n\t\t}"
    let suffix = isPure ? " = 0;" : (isInline ? inlineBody : ";")
    return "\t\t\(qualifier)\(returnType) \(name)(\(arguments))\(suffix)"
  }

  var definition: String {
    let todo = addTodo ? "\t/* TODO: Define \(owner)::\(name) */\n" : ""
    return "\n\(returnType) \(owner)::\(name)(\(arguments))\n{\n\(todo)}\n"
  }
}

enum CxxMemberEditor {
  private struct ClassBody {
    let location: CxxClassLocation
    let open: Int
    let close: Int
  }

  private static let classPattern = try! NSRegularExpression(
    pattern: #"\b(class|struct)\s+([A-Za-z_]\w*)[^;{}]*\{"#)
  private static let accessPattern = try! NSRegularExpression(
    pattern: #"(?m)^[\t ]*(public|protected|private)[\t ]*:"#)

  static func classes(in text: String) -> [CxxClassLocation] {
    classBodies(in: text).map(\.location)
  }

  static func insert(_ member: MemberFunctionBlueprint, into text: String) throws -> String {
    guard !member.returnType.trim.isEmpty,
      member.returnType.rangeOfCharacter(from: .newlines) == nil,
      !member.returnType.contains(where: { ";{}".contains($0) }),
      member.name.range(of: #"^[A-Za-z_]\w*$"#, options: .regularExpression) != nil,
      member.arguments.rangeOfCharacter(from: .newlines) == nil,
      !member.arguments.contains(where: { ";{}".contains($0) }),
      ["private", "protected", "public"].contains(member.access)
    else { throw Problem("Invalid member function declaration.") }

    return try insertDeclaration(
      String(member.declaration.dropFirst(2)), owner: member.owner, access: member.access,
      into: text)
  }

  static func insertDeclaration(
    _ declaration: String, owner: String, access: String, into text: String
  ) throws -> String {
    guard ["private", "protected", "public"].contains(access), !declaration.isEmpty
    else { throw Problem("Invalid C++ member declaration.") }
    guard let body = classBodies(in: text).first(where: { $0.location.name == owner }) else {
      throw Problem("Class definition not found in the selected header.")
    }
    let source = text as NSString
    let bodyRange = NSRange(location: body.open + 1, length: body.close - body.open - 1)
    let accessHits = accessPattern.matches(in: text, range: bodyRange).filter {
      braceDepth(in: source, after: body.open, before: $0.range.location) == 0
    }
    let target = accessHits.first { hit in
      source.substring(with: hit.range).trim.hasPrefix(access)
    }
    let newline = text.contains("\r\n") ? "\r\n" : "\n"
    let formatted = declaration.replacingOccurrences(of: "\n", with: newline)
    if let target {
      let following = accessHits.first { $0.range.location > target.range.location }
      let offset = following?.range.location ?? body.close
      return source.replacingCharacters(
        in: NSRange(location: offset, length: 0), with: "\t\t\(formatted)\(newline)")
    }
    let insertion = newline + "\t\(access):\(newline)\t\t\(formatted)\(newline)"
    return source.replacingCharacters(
      in: NSRange(location: body.open + 1, length: 0), with: insertion)
  }

  private static func classBodies(in text: String) -> [ClassBody] {
    let source = text as NSString
    let full = NSRange(location: 0, length: source.length)
    return classPattern.matches(in: text, range: full).compactMap { match in
      guard match.numberOfRanges > 2 else { return nil }
      let brace = NSMaxRange(match.range) - 1
      guard source.character(at: brace) == 123, let close = matchingBrace(in: source, open: brace)
      else {
        return nil
      }
      return ClassBody(
        location: CxxClassLocation(
          name: source.substring(with: match.range(at: 2)),
          isStruct: source.substring(with: match.range(at: 1)) == "struct"),
        open: brace, close: close)
    }
  }

  private static func matchingBrace(in source: NSString, open: Int) -> Int? {
    enum State { case code, lineComment, blockComment, string, character }
    var state = State.code
    var escaped = false
    var depth = 0
    var index = open
    while index < source.length {
      let current = source.character(at: index)
      let next = index + 1 < source.length ? source.character(at: index + 1) : 0
      switch state {
      case .code:
        if current == 47 && next == 47 {
          state = .lineComment
          index += 1
        } else if current == 47 && next == 42 {
          state = .blockComment
          index += 1
        } else if current == 34 {
          state = .string
          escaped = false
        } else if current == 39 {
          state = .character
          escaped = false
        } else if current == 123 {
          depth += 1
        } else if current == 125 {
          depth -= 1
          if depth == 0 { return index }
        }
      case .lineComment:
        if current == 10 { state = .code }
      case .blockComment:
        if current == 42 && next == 47 {
          state = .code
          index += 1
        }
      case .string, .character:
        if escaped {
          escaped = false
        } else if current == 92 {
          escaped = true
        } else if (state == .string && current == 34) || (state == .character && current == 39) {
          state = .code
        }
      }
      index += 1
    }
    return nil
  }

  private static func braceDepth(in source: NSString, after start: Int, before end: Int) -> Int {
    enum State { case code, lineComment, blockComment, string, character }
    var state = State.code
    var escaped = false
    var depth = 0
    var index = start + 1
    while index < end {
      let current = source.character(at: index)
      let next = index + 1 < source.length ? source.character(at: index + 1) : 0
      switch state {
      case .code:
        if current == 47 && next == 47 {
          state = .lineComment
          index += 1
        } else if current == 47 && next == 42 {
          state = .blockComment
          index += 1
        } else if current == 34 {
          state = .string
          escaped = false
        } else if current == 39 {
          state = .character
          escaped = false
        } else if current == 123 {
          depth += 1
        } else if current == 125 {
          depth = max(0, depth - 1)
        }
      case .lineComment:
        if current == 10 { state = .code }
      case .blockComment:
        if current == 42 && next == 47 {
          state = .code
          index += 1
        }
      case .string, .character:
        if escaped {
          escaped = false
        } else if current == 92 {
          escaped = true
        } else if (state == .string && current == 34) || (state == .character && current == 39) {
          state = .code
        }
      }
      index += 1
    }
    return depth
  }
}
