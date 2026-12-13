// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

enum EditorPreferences {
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
    let last = line.trimmingCharacters(in: .whitespaces).last
    let opensBlock = addIndent && (last == "{" || last == ":")
    guard opensBlock else { return prefix }
    return prefix + (useTabs ? "\t" : String(repeating: " ", count: min(max(tabWidth, 1), 16)))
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
