// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

enum EditorPreferences {
  struct NewlineInsertion {
    let replacementRange: NSRange
    let text: String
    let cursorOffset: Int
  }

  static func bool(_ key: String, default defaultValue: Bool, in defaults: UserDefaults = .standard)
    -> Bool
  {
    defaults.object(forKey: key) == nil ? defaultValue : defaults.bool(forKey: key)
  }

  static func integer(
    _ key: String, default defaultValue: Int, in defaults: UserDefaults = .standard
  )
    -> Int
  {
    defaults.object(forKey: key) == nil ? defaultValue : defaults.integer(forKey: key)
  }

  static func recentLimit(in defaults: UserDefaults = .standard) -> Int {
    min(max(integer("recentLimit", default: 15, in: defaults), 0), 15)
  }

  static func defaultLanguageIndex(in defaults: UserDefaults = .standard) -> Int {
    bool("defaultCpp", default: true, in: defaults) ? 0 : 1
  }

  static func defaultEncodingIndex(in defaults: UserDefaults = .standard) -> Int {
    min(max(integer("defaultEncoding", default: 0, in: defaults), 0), SourceText.formats.count - 1)
  }

  static func autoSaveURL(for file: URL, mode: Int, at date: Date) -> URL? {
    let stamp: String
    switch mode {
    case 1:
      stamp = "\(Int(date.timeIntervalSince1970))"
    case 2:
      let formatter = DateFormatter()
      formatter.locale = Locale(identifier: "en_US_POSIX")
      formatter.timeZone = .current
      formatter.dateFormat = "yyyy MM dd HH mm ss"
      stamp = formatter.string(from: date)
    default:
      return nil
    }
    let stem = file.deletingPathExtension().lastPathComponent
    let suffix = file.pathExtension
    let name = suffix.isEmpty ? "\(stem).\(stamp)" : "\(stem).\(stamp).\(suffix)"
    return file.deletingLastPathComponent().appendingPathComponent(name)
  }

  static func indentation(
    before line: String, autoIndent: Bool, addIndent: Bool, useTabs: Bool, tabWidth: Int
  ) -> String {
    guard autoIndent else { return "" }
    let prefix = String(line.prefix { $0 == " " || $0 == "\t" })
    let last = lastCodeCharacter(in: line)
    let opensBlock = addIndent && (last == "{" || (last == ":" && isLabel(line)))
    guard opensBlock else { return prefix }
    return prefix + indentationUnit(useTabs: useTabs, tabWidth: tabWidth)
  }

  static func newlineInsertion(
    before: String, after: String, autoIndent: Bool, addIndent: Bool, useTabs: Bool,
    tabWidth: Int
  ) -> NewlineInsertion {
    let width = min(max(tabWidth, 1), 16)
    let newline = before.ns.range(of: "\n", options: .backwards)
    let lineStart = newline.location == NSNotFound ? 0 : NSMaxRange(newline)
    let currentLine = before.ns.substring(from: lineStart)
    let baseIndent = autoIndent
      ? String(currentLine.prefix { $0 == " " || $0 == "\t" }) : ""
    let insertionRange = NSRange(location: before.ns.length, length: 0)
    let last = lastCodeCharacter(in: currentLine)
    let next = after.first(where: { !$0.isWhitespace })
    let unit = indentationUnit(useTabs: useTabs, tabWidth: width)
    let innerIndent = autoIndent && addIndent && last == "{" ? baseIndent + unit : baseIndent

    if last == "{", next == "}", autoIndent {
      let text = "\n" + innerIndent + "\n" + baseIndent
      return NewlineInsertion(
        replacementRange: insertionRange, text: text,
        cursorOffset: 1 + innerIndent.utf16.count)
    }

    let indent = autoIndent
      ? indentation(
        before: currentLine, autoIndent: true, addIndent: addIndent, useTabs: useTabs,
        tabWidth: width)
      : ""
    let text = "\n" + indent
    return NewlineInsertion(
      replacementRange: insertionRange, text: text, cursorOffset: text.utf16.count)
  }

  static func dedentedIndentation(_ indent: String, useTabs: Bool, tabWidth: Int) -> String {
    let width = min(max(tabWidth, 1), 16)
    if indent.hasSuffix("\t") { return String(indent.dropLast()) }
    if useTabs {
      let spaces = indent.reversed().prefix { $0 == " " }.count
      return String(indent.dropLast(min(spaces, width)))
    }
    let trailingTabs = indent.reversed().prefix { $0 == "\t" }.count
    if trailingTabs > 0 { return String(indent.dropLast()) }
    let spaces = indent.reversed().prefix { $0 == " " }.count
    return String(indent.dropLast(min(spaces, width)))
  }

  private static func indentationUnit(useTabs: Bool, tabWidth: Int) -> String {
    useTabs ? "\t" : String(repeating: " ", count: min(max(tabWidth, 1), 16))
  }

  private static func isLabel(_ line: String) -> Bool {
    let text = line.trimmingCharacters(in: .whitespaces)
    return text.range(
      of: #"^(?:(?:case\b.*|default|public|protected|private)|[A-Za-z_]\w*)\s*:$"#,
      options: .regularExpression) != nil
  }

  private static func lastCodeCharacter(in line: String) -> Character? {
    let characters = Array(line)
    var index = 0
    var last: Character?
    var quote: Character?
    var escaped = false
    var lineComment = false
    var blockComment = false
    while index < characters.count {
      let character = characters[index]
      let next = index + 1 < characters.count ? characters[index + 1] : nil
      if character == "\n" {
        last = nil
        lineComment = false
        escaped = false
        index += 1
        continue
      }
      if lineComment { index += 1; continue }
      if blockComment {
        if character == "*", next == "/" {
          blockComment = false
          index += 2
        } else {
          index += 1
        }
        continue
      }
      if let activeQuote = quote {
        if escaped {
          escaped = false
        } else if character == "\\" {
          escaped = true
        } else if character == activeQuote {
          quote = nil
        }
        index += 1
        continue
      }
      if character == "/", next == "/" {
        lineComment = true
        index += 2
      } else if character == "/", next == "*" {
        blockComment = true
        index += 2
      } else if character == "\"" || character == "'" {
        quote = character
        index += 1
      } else {
        if !character.isWhitespace { last = character }
        index += 1
      }
    }
    return last
  }

  static func trimTrailingWhitespace(_ text: String) -> String {
    text.components(separatedBy: "\n").map { row in
      let ending = row.hasSuffix("\r") ? "\r" : ""
      let content = ending.isEmpty ? row : String(row.dropLast())
      return content.replacingOccurrences(
        of: "[\\t ]+$", with: "", options: .regularExpression) + ending
    }.joined(separator: "\n")
  }
}
