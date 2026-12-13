// SPDX-License-Identifier: GPL-2.0-or-later
// macOS adaptation of Dev-C++ Project.pas / Editor.pas, (c) 2004 Bloodshed Software.
import Foundation

struct Problem: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

struct SourceText {
  static let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(0x0632))
  static let windowsCyrillic = String.Encoding(
    rawValue: CFStringConvertEncodingToNSStringEncoding(0x0502))
  static let shiftJIS = String.Encoding(
    rawValue: CFStringConvertEncodingToNSStringEncoding(0x0A01))
  static let big5 = String.Encoding(
    rawValue: CFStringConvertEncodingToNSStringEncoding(0x0A03))
  static let latin1 = String.Encoding(
    rawValue: CFStringConvertEncodingToNSStringEncoding(0x0201))
  static let formats: [(String, String.Encoding, [UInt8])] = [
    ("UTF-8", .utf8, []), ("UTF-8 BOM", .utf8, [239, 187, 191]),
    ("UTF-16 LE", .utf16LittleEndian, [255, 254]), ("UTF-16 BE", .utf16BigEndian, [254, 255]),
    ("GB18030", gb, []), ("Windows-1252", .windowsCP1252, []),
    ("Windows-1251", windowsCyrillic, []), ("Shift-JIS", shiftJIS, []),
    ("Big5", big5, []), ("ISO-8859-1", latin1, []),
  ]
  var value = ""
  var format = 0
  var newline = "\n"
  init(_ text: String = "") { value = text }
  init(data: Data, as forced: Int? = nil) throws {
    let bom = (1...3).first { data.starts(with: Self.formats[$0].2) }
    let fallback = [0] + Array(4..<Self.formats.count)
    for index in forced.map({ [$0] }) ?? bom.map({ [$0] }) ?? fallback {
      let (_, encoding, prefix) = Self.formats[index]
      let bytes = data.dropFirst(data.starts(with: prefix) ? prefix.count : 0)
      guard let s = String(data: bytes, encoding: encoding), s.data(using: encoding) == bytes else {
        continue
      }
      format = index
      newline = s.contains("\r\n") ? "\r\n" : (s.contains("\r") ? "\r" : "\n")
      value = s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(
        of: "\r", with: "\n")
      return
    }
    throw Problem("Cannot decode this file losslessly. Select another encoding.")
  }
  func data() throws -> Data {
    let (name, encoding, prefix) = Self.formats[format]
    let content = value.replacingOccurrences(of: "\n", with: newline)
    guard let bytes = content.data(using: encoding),
      String(data: bytes, encoding: encoding) == content
    else {
      throw Problem("Some characters cannot be saved as \(name). Choose UTF-8.")
    }
    return Data(prefix) + bytes
  }
}

extension String {
  var trim: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  var ns: NSString { self as NSString }
  var full: NSRange { NSRange(location: 0, length: ns.length) }
  func arguments(list: Bool = false) throws -> [String] {
    var result = [String]()
    var token = ""
    var quote: Character?
    var started = false
    for c in replacingOccurrences(of: "_@@_", with: " ") {
      if c == quote {
        quote = nil
      } else if quote == nil && (c == "\"" || (!list && c == "'")) {
        quote = c
        started = true
      } else if quote == nil && (c.isWhitespace || (list && (c == "," || c == ";"))) {
        if started {
          result.append(token)
          token = ""
          started = false
        }
      } else {
        token.append(c)
        started = true
      }
    }
    if quote != nil { throw Problem("Unclosed quote: \(self)") }
    if started { result.append(token) }
    return result
  }
}

struct DevProject {
  struct Unit {
    let file: URL
    let cpp, compile, link: Bool
    let priority: Int
    let overrideBuild: Bool
    let buildCommand: String
    let section: String
  }
  let url: URL
  // Keep the original lines for lossless edits, but index each INI only once per change.
  private var settings = [String: String]()
  private var sections = [String: Range<Int>]()
  var document: SourceText { didSet { reindex() } }
  private mutating func reindex() {
    settings.removeAll(keepingCapacity: true)
    sections.removeAll(keepingCapacity: true)
    var current = ""
    var start = 0
    let rows = lines
    for (i, row) in rows.enumerated() {
      let text = row.trim
      if text.hasPrefix("["), text.hasSuffix("]") {
        sections[current] = start..<i
        current = String(text.dropFirst().dropLast()).lowercased()
        start = i + 1
      } else if let split = text.firstIndex(of: "=") {
        let key = String(text[..<split]).trim.lowercased()
        settings[current + "/" + key] = String(text[text.index(after: split)...]).trim
      }
    }
    sections[current] = start..<rows.count
  }
  var root: URL { url.deletingLastPathComponent() }
  var name: String {
    let configured = get("Name").trim
    return configured.isEmpty ? url.deletingPathExtension().lastPathComponent : configured
  }
  var lines: [String] { document.value.components(separatedBy: "\n") }
  init(_ url: URL) throws {
    self.url = url.standardizedFileURL
    document = try SourceText(data: Data(contentsOf: url))
    reindex()
    guard let n = Int(get("UnitCount")), (0...10000).contains(n) else {
      throw Problem("Invalid project UnitCount")
    }
  }
  init(new url: URL, type: Int, cpp: Bool) {
    self.url = url
    document = SourceText(
      "[Project]\nFileName=\(url.lastPathComponent)\nName=\(url.deletingPathExtension().lastPathComponent)\nType=\(type)\nVer=2\nIsCpp=\(cpp ? 1 : 0)\nUnitCount=0\n"
    )
    document.newline = "\r\n"
    reindex()
  }
  func section(_ title: String) -> Range<Int> {
    sections[title.lowercased()] ?? lines.count..<lines.count
  }
  func get(_ key: String, _ title: String = "Project", _ fallback: String = "") -> String {
    settings[title.lowercased() + "/" + key.lowercased()] ?? fallback
  }
  mutating func set(_ key: String, _ value: String, _ title: String = "Project") {
    var rows = lines
    let range = section(title)
    let field = "\(key)=\(value)"
    if let index = rows[range].lastIndex(where: {
      $0.split(separator: "=", maxSplits: 1).first.map { String($0).trim.lowercased() }
        == key.lowercased()
    }) {
      rows[index] = field
    } else {
      rows.insert(field, at: range.lowerBound)
    }
    document.value = rows.joined(separator: "\n")
  }
  func path(_ raw: String) throws -> URL {
    let p = expandPath(raw)
    guard !p.isEmpty, !p.hasPrefix("//"), p.dropFirst().first != ":" else {
      throw Problem("Remap this Windows path in the project: \(raw)")
    }
    return URL(fileURLWithPath: p, relativeTo: root).standardizedFileURL.absoluteURL
  }
  var units: [Unit] {
    get throws {
      try (0..<(Int(get("UnitCount")) ?? 0)).map { index in
        let s = "Unit\(index+1)"
        let f = try path(get("FileName", s))
        let ext = f.pathExtension.lowercased()
        let cpp = get("CompileCpp", s, "2")
        return Unit(
          file: f,
          cpp: cpp == "2" ? get("IsCpp", "Project", ext == "c" ? "0" : "1") == "1" : cpp == "1",
          compile: get("Compile", s, ["c", "cpp", "cxx", "cc", "rc"].contains(ext) ? "1" : "0")
            == "1",
          link: get("Link", s, "1") == "1",
          priority: Int(get("Priority", s, "1000")) ?? 1000,
          overrideBuild: get("OverrideBuildCmd", s) == "1",
          buildCommand: get("BuildCmd", s).replacingOccurrences(of: "<CRTAB>", with: "\n"),
          section: s)
      }
    }
  }
  mutating func add(_ file: URL) throws {
    let current = try units
    guard !current.contains(where: { $0.file.path == file.path }) else { return }
    let n = current.count + 1
    let path =
      file.path.hasPrefix(root.path + "/")
      ? String(file.path.dropFirst(root.path.count + 1)) : file.path
    let compile = ["c", "cpp", "cc", "cxx", "rc"].contains(file.pathExtension.lowercased()) ? 1 : 0
    set("UnitCount", String(n))
    document.value +=
      "\n[Unit\(n)]\nFileName=\(path)\nCompileCpp=\(file.pathExtension == "c" ? 0 : 1)\nCompile=\(compile)\nLink=\(compile)\nPriority=1000\n"
  }
  mutating func remove(_ index: Int) throws {
    let current = try units
    guard current.indices.contains(index) else { return }
    var rows = lines
    for j in current.indices.reversed() where j >= index {
      let range = section(current[j].section)
      if j == index {
        rows.removeSubrange((range.lowerBound - 1)..<range.upperBound)
      } else {
        rows[range.lowerBound - 1] = "[Unit\(j)]"
      }
    }
    document.value = rows.joined(separator: "\n")
    set("UnitCount", String(current.count - 1))
  }
  private func expandPath(_ raw: String) -> String {
    var value = raw.replacingOccurrences(of: "\\", with: "/")
    let replacements = [
      "<PROJECTPATH>": root.path,
      "<PROJECTFILE>": url.path,
      "<PROJECTNAME>": name,
      "<EXENAME>": root.appendingPathComponent(name).path,
      "<DEFAULT>": FileManager.default.homeDirectoryForCurrentUser.path,
    ]
    for (macro, replacement) in replacements {
      value = value.replacingOccurrences(of: macro, with: replacement)
    }
    value = String((value as NSString).expandingTildeInPath)
    if let regex = try? NSRegularExpression(pattern: #"%([A-Za-z_][A-Za-z0-9_]*)%"#) {
      let range = value.full
      for match in regex.matches(in: value, range: range).reversed() {
        let key = value.ns.substring(with: match.range(at: 1))
        let replacement = ProcessInfo.processInfo.environment[key] ?? ""
        value = value.ns.replacingCharacters(in: match.range, with: replacement) as String
      }
    }
    return value
  }
  func save() throws { try document.data().write(to: url, options: .atomic) }
}
