// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

extension DevProject {
  var folders: [String] {
    var result = Set(get("Folders").split(separator: ",").map { String($0).trim })
    for u in (try? units) ?? [] { result.insert(get("Folder", u.section)) }
    for path in result {
      var parent = path.ns.deletingLastPathComponent
      while !parent.isEmpty && parent != "/" && !result.contains(parent) {
        result.insert(parent)
        parent = parent.ns.deletingLastPathComponent
      }
    }
    result.remove("")
    return result.sorted()
  }
  mutating func moveFolder(_ old: String, to new: String) throws {
    let all = folders
    guard !new.contains(","), !new.contains("\\"), !new.contains("//"), !new.hasPrefix("/"),
      !new.hasSuffix("/"),
      !new.contains("\n"), !new.contains("\r"), new.isEmpty || !all.contains(new),
      old.isEmpty || !new.hasPrefix(old + "/")
    else { throw Problem("Invalid or duplicate folder name") }
    func update(_ path: String) -> String {
      guard !old.isEmpty, path == old || path.hasPrefix(old + "/") else { return path }
      return new.isEmpty ? "" : new + path.dropFirst(old.count)
    }
    var paths = Set(all.map(update))
    paths.insert(new)
    paths.remove("")
    if !old.isEmpty {
      for u in try units {
        let folder = get("Folder", u.section)
        if update(folder) != folder { set("Folder", update(folder), u.section) }
      }
    }
    set("Folders", paths.sorted().joined(separator: ","))
  }
  func copy(to url: URL) throws -> DevProject {
    var copy = DevProject(new: url, type: 1, cpp: true)
    copy.document = document
    copy.set("FileName", url.lastPathComponent)
    copy.set("Name", copy.name)
    if root != copy.root {
      for unit in try units { copy.set("FileName", unit.file.path, unit.section) }
      for key in ["Includes", "Libs", "ObjFiles", "MakeIncludes", "ResourceIncludes"]
      where !get(key).isEmpty {
        let paths = try get(key).arguments(list: true).map { "\"" + (try path($0).path) + "\"" }
        copy.set(key, paths.joined(separator: ";"))
      }
    }
    try copy.save()
    return copy
  }
}
