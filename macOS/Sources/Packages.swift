// SPDX-License-Identifier: GPL-2.0-or-later
// Implements the data-only subset of Source/Tools/Packman/File Format.txt.
import Foundation

struct PackageStore {
  let root: URL
  static let shared = PackageStore(root: Build.windowsBase.appendingPathComponent("Packages"))
  private let fm = FileManager.default
  struct Entry: Codable {
    let name, version: String
    let files: [String]
  }
  var installed: [URL] {
    ((try? fm.contentsOfDirectory(
      at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []).filter {
        fm.fileExists(atPath: $0.appendingPathComponent("receipt.json").path)
      }.sorted { $0.path < $1.path }
  }
  func receipt(_ url: URL) throws -> Entry {
    try JSONDecoder().decode(
      Entry.self, from: Data(contentsOf: url.appendingPathComponent("receipt.json")))
  }
  func verify(_ url: URL) throws -> [String] {
    try receipt(url).files.filter { !fm.fileExists(atPath: url.appendingPathComponent($0).path) }
  }
  func remove(_ url: URL) throws {
    guard
      let owned = installed.first(where: {
        $0.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path
      })
    else { throw Problem("Unknown package") }
    try fm.removeItem(at: owned)
  }
  func install(_ url: URL) throws -> URL {
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let scratch = root.appendingPathComponent(".install-" + UUID().uuidString, isDirectory: true)
    let stage = scratch.appendingPathComponent("output", isDirectory: true)
    try fm.createDirectory(at: stage, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: scratch) }
    let manifest: URL
    if url.pathExtension.lowercased() == "devpak" {
      let folder = scratch.appendingPathComponent("archive", isDirectory: true)
      try fm.createDirectory(at: folder, withIntermediateDirectories: true)
      let p = Command(
        "/usr/bin/tar", ["-xf", url.path, "--no-same-owner", "--no-same-permissions"]
      ).process(in: folder)
      try p.run()
      p.waitUntilExit()
      guard p.terminationStatus == 0,
        let files = fm.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects
          as? [URL],
        let found = files.first(where: { $0.pathExtension.lowercased() == "devpackage" }),
        found.resolvingSymlinksInPath().path.hasPrefix(folder.resolvingSymlinksInPath().path + "/")
      else { throw Problem("Invalid DevPak archive") }
      manifest = found
    } else {
      manifest = url
    }
    let source = manifest.deletingLastPathComponent().resolvingSymlinksInPath()
    let data = try SourceText(data: Data(contentsOf: manifest))
    var section = ""
    var setup = [String: String]()
    var rules = [(String, String)]()
    for row in data.value.components(separatedBy: "\n").map(\.trim) {
      if row.hasPrefix("[") {
        section = row.lowercased()
        continue
      }
      guard let split = row.firstIndex(of: "="), !row.hasPrefix(";") else { continue }
      let key = String(row[..<split]).trim
      let value = String(row[row.index(after: split)...]).trim
      if section == "[setup]" { setup[key.lowercased()] = value }
      if section == "[files]" { rules.append((key, value)) }
    }
    guard setup["version"] == "1", let name = setup["appname"], let version = setup["appversion"],
      !rules.isEmpty
    else { throw Problem("Expected DevPackage v1 with [Setup] and [Files].") }
    let id = name + "-" + version
    guard id.range(of: #"^[\p{L}\p{N}_+][\p{L}\p{N} _+.()-]*$"#, options: .regularExpression) != nil
    else { throw Problem("Invalid package name") }
    let destination = root.appendingPathComponent(id, isDirectory: true)
    var files = [String]()
    func relative(_ path: String, base: String) throws -> String {
      var value = path.replacingOccurrences(of: "\\", with: "/")
      if value.lowercased().hasPrefix(base + "/") {
        value = String(value.dropFirst(base.count + 1))
      }
      guard !value.hasPrefix("/"), !value.contains("<"), !value.contains(":"),
        !value.split(separator: "/").contains("..")
      else { throw Problem("Unsupported package path: " + path) }
      return value
    }
    func copy(_ file: URL, _ target: String) throws {
      let src = file.resolvingSymlinksInPath()
      guard src.path.hasPrefix(source.path + "/"),
        try src.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
      else { throw Problem("Only ordinary package files are supported") }
      let dest = stage.appendingPathComponent(target).standardizedFileURL
      guard dest.path.hasPrefix(stage.path + "/"), target != "receipt.json" else {
        throw Problem("Invalid package destination")
      }
      try fm.createDirectory(
        at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
      try fm.copyItem(at: src, to: dest)
      files.append(target)
    }
    for (from, to) in rules {
      let parts = to.components(separatedBy: ";")
      let src = source.appendingPathComponent(try relative(from, base: "<src>"))
      let dir = try relative(parts[0], base: "<app>")
      if try src.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
        guard
          !scratch.resolvingSymlinksInPath().path.hasPrefix(
            src.resolvingSymlinksInPath().path + "/")
        else { throw Problem("Package source contains its own installation directory") }
        let recursive = parts.dropFirst().contains { $0.trim.lowercased() == "recursive" }
        let contents = fm.enumerator(
          at: src, includingPropertiesForKeys: nil,
          options: recursive ? [] : .skipsSubdirectoryDescendants)
        while let file = contents?.nextObject() as? URL {
          if try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
            let canonical = file.resolvingSymlinksInPath().standardizedFileURL.path
            let prefix = src.resolvingSymlinksInPath().standardizedFileURL.path + "/"
            guard canonical.hasPrefix(prefix) else {
              throw Problem("Unexpected source: " + canonical)
            }
            let suffix = String(canonical.dropFirst(prefix.count))
            try copy(file, dir.isEmpty ? suffix : dir.ns.appendingPathComponent(suffix))
          }
        }
      } else {
        try copy(src, dir.isEmpty || dir.hasSuffix("/") ? dir + src.lastPathComponent : dir)
      }
    }
    for key in ["license", "readme"] {
      if let file = setup[key], !file.isEmpty {
        try copy(
          source.appendingPathComponent(try relative(file, base: "<src>")),
          "Notices/" + key + ".txt")
      }
    }
    guard !files.isEmpty else { throw Problem("Empty package") }
    try JSONEncoder().encode(Entry(name: name, version: version, files: files)).write(
      to: stage.appendingPathComponent("receipt.json"), options: .withoutOverwriting)
    try fm.moveItem(at: stage, to: destination)
    return destination
  }
}
