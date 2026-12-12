// SPDX-License-Identifier: GPL-2.0-or-later
// Based on the template format in Templates.pas and Project.pas.
import Foundation

struct ProjectTemplate {
  let ini: DevProject
  var id: String { ini.name }
  var title: String { ini.get("Name", "Template", id) }
  var type: Int { Int(ini.get("Type")) ?? 1 }
  var windows: Bool { type == 0 || ["4-DLL", "OpenMP", "Jackpot"].contains(id) }
  static var userFolder: URL {
    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/DevCpp63/Templates")
  }
  static func list(in dir: URL) throws -> [Self] {
    let items = try FileManager.default.contentsOfDirectory(
      at: dir, includingPropertiesForKeys: nil)
    return try items.filter { $0.pathExtension == "template" }.sorted { $0.path < $1.path }.map {
      Self(ini: try DevProject($0))
    }
  }
  func create(_ dest: URL, cpp: Bool) throws -> DevProject {
    var p = DevProject(new: dest, type: type, cpp: cpp)
    let files = try FileManager.default.contentsOfDirectory(
      at: ini.root, includingPropertiesForKeys: nil)
    var writes = [(URL, Data)]()
    func read(_ name: String) throws -> Data {
      guard let src = files.first(where: { $0.lastPathComponent.lowercased() == name.lowercased() })
      else { throw Problem("Missing template file: \(name)") }
      return try Data(contentsOf: src)
    }
    for key in [
      "Compiler", "CppCompiler", "Linker", "Includes", "Libs", "ResourceIncludes", "IsCpp",
    ] where !ini.get(key).isEmpty { p.set(key, ini.get(key)) }
    let key = cpp ? "Cpp" : "C"
    for n in 0..<(Int(ini.get("UnitCount")) ?? 0) {
      let section = "Unit\(n)"
      let name = ini.get(key + "Name", section)
      let src = ini.get(key, section)
      if name.isEmpty { continue }
      guard name.ns.lastPathComponent == name, name != "..", name != "." else {
        throw Problem("Invalid template filename")
      }
      let unit = p.root.appendingPathComponent(name)
      var bytes = src.isEmpty ? Data() : try read(src)
      if id == "StdThread" {
        // Fix the upstream example's missing return, nonportable thread id and leaked buffer.
        var s = String(decoding: bytes, as: UTF8.self)
        s = s.replacingOccurrences(of: "void* ThreadFunction", with: "void ThreadFunction")
          .replacingOccurrences(of: "thread ID %d", with: "thread ID %zu").replacingOccurrences(
            of: "std::this_thread::get_id());",
            with: "std::hash<std::thread::id>{}(std::this_thread::get_id()));")
        bytes = Data(
          ("#include <functional>\n"
            + s.replacingOccurrences(
              of: "printf(\"%s\\n\",threadlist[i].result);",
              with: "printf(\"%s\\n\",threadlist[i].result);\n\t\tdelete[] threadlist[i].result;"))
            .utf8)
      }
      try p.add(unit)
      writes.append((unit, bytes))
    }
    if id == "WinAnim" {
      for bmp in ["ball.bmp", "ballmask.bmp"] {
        writes.append((p.root.appendingPathComponent(bmp), try read(bmp)))
      }
    }
    try Self.writeNew(writes + [(dest, try p.document.data())])
    return p
  }
  static func writeNew(_ items: [(URL, Data)]) throws {
    var created = [URL]()
    do {
      for (file, data) in items {
        try data.write(to: file, options: .withoutOverwriting)
        created.append(file)
      }
    } catch {
      for file in created.reversed() { try? FileManager.default.removeItem(at: file) }
      throw error
    }
  }
  static func store(_ project: DevProject, name: String) throws {
    guard name.range(of: #"^[\p{L}\p{N} _-]+$"#, options: .regularExpression) != nil else {
      throw Problem("Invalid template name")
    }
    try FileManager.default.createDirectory(at: userFolder, withIntermediateDirectories: true)
    let units = try project.units
    var text =
      "[Template]\nver=1\nName=\(name)\nCategory=Custom\n\n[Project]\nUnitCount=\(units.count)\n"
    for key in [
      "Type", "Compiler", "CppCompiler", "Linker", "Includes", "Libs", "ResourceIncludes", "IsCpp",
    ] { text += "\(key)=\(project.get(key))\n" }
    var writes = [(URL, Data)]()
    for (i, u) in units.enumerated() {
      let file = u.file.lastPathComponent
      let data = "\(name)_\(i).txt"
      text += "\n[Unit\(i)]\nCName=\(file)\nCppName=\(file)\nC=\(data)\nCpp=\(data)\n"
      writes.append((userFolder.appendingPathComponent(data), try Data(contentsOf: u.file)))
    }
    try writeNew(
      writes + [(userFolder.appendingPathComponent(name + ".template"), Data(text.utf8))])
  }
}
