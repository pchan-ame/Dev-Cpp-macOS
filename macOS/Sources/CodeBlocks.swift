// SPDX-License-Identifier: GPL-2.0-or-later
// macOS adaptation of ImportCBFrm.pas (c) 2004 Bloodshed Software.
//
// Code::Blocks project files are XML.  The Windows importer only copied the
// <Unit> file names; this importer keeps the selected target, virtual folders,
// compile/link switches and the common compiler/linker directory and option
// entries while refusing unsafe unresolved paths.
import Foundation

struct CodeBlocksProject {
  let source: URL
  private let xml: XMLDocument
  let configurations: [String]

  init(_ url: URL) throws {
    source = url.standardizedFileURL
    guard url.pathExtension.lowercased() == "cbp" else {
      throw Problem("Choose a Code::Blocks .cbp project")
    }
    xml = try XMLDocument(data: Data(contentsOf: url), options: [.nodeLoadExternalEntitiesNever])
    let targets = try xml.nodes(forXPath: "//*[local-name()='Target']")
      .compactMap { $0 as? XMLElement }
    configurations = targets.compactMap { $0.attribute(forName: "title")?.stringValue }
  }

  private func elements(_ node: XMLNode, _ name: String) throws -> [XMLElement] {
    try node.nodes(forXPath: ".//*[local-name()='\(name)']").compactMap { $0 as? XMLElement }
  }

  private func direct(_ node: XMLNode?, _ name: String) -> [XMLElement] {
    node?.children?.compactMap { $0 as? XMLElement }.filter {
      ($0.localName ?? $0.name) == name
    } ?? []
  }

  private func first(_ node: XMLNode, _ name: String) throws -> XMLElement? {
    try elements(node, name).first
  }

  private func text(_ node: XMLElement?, _ attribute: String) -> String? {
    node?.attribute(forName: attribute)?.stringValue?.trim
  }

  private func target(named name: String) throws -> XMLElement {
    let targets = try xml.nodes(forXPath: "//*[local-name()='Target']")
      .compactMap { $0 as? XMLElement }
    guard let selected = targets.first(where: { text($0, "title") == name }) ?? targets.first else {
      throw Problem("Code::Blocks project contains no build target")
    }
    return selected
  }

  private func resolve(_ raw: String) throws -> URL {
    let normalized = raw.replacingOccurrences(of: "\\", with: "/").trim
    guard !normalized.isEmpty, !normalized.contains("\n"), !normalized.contains("\r"),
      !normalized.hasPrefix("//"), normalized.dropFirst().first != ":"
    else {
      throw Problem("Resolve this Code::Blocks path first: \(raw)")
    }
    return URL(fileURLWithPath: normalized, relativeTo: source.deletingLastPathComponent())
      .standardizedFileURL.absoluteURL
  }

  private func relativePath(_ raw: String) throws -> String {
    let url = try resolve(raw)
    let base = source.deletingLastPathComponent().standardizedFileURL
    let prefix = base.path.hasSuffix("/") ? base.path : base.path + "/"
    if url.path.hasPrefix(prefix) {
      return String(url.path.dropFirst(prefix.count))
    }
    return url.path
  }

  private func values(
    _ node: XMLNode, name: String, attribute: String
  ) throws -> [String] {
    try elements(node, name).compactMap { text($0, attribute) }.filter { !$0.isEmpty }
  }

  private func options(_ node: XMLNode) throws -> [String] {
    try values(node, name: "Add", attribute: "option")
      + values(node, name: "Add", attribute: "command")
  }

  private func directories(_ node: XMLNode) throws -> [String] {
    try values(node, name: "Add", attribute: "directory")
      + values(node, name: "Add", attribute: "dir")
  }

  private func libraries(_ node: XMLNode) throws -> [String] {
    try values(node, name: "Add", attribute: "library")
  }

  private func quotedList(_ values: [String]) -> String {
    values.map { "\"" + $0.replacingOccurrences(of: "\"", with: "") + "\"" }
      .joined(separator: ";")
  }

  func convert(_ destination: URL, configuration: String) throws -> DevProject {
    let selected = try target(named: configuration)
    let projectNode =
      try xml.nodes(forXPath: "//*[local-name()='Project']").compactMap { $0 as? XMLElement }.first
    let projectOption = direct(projectNode, "Option").first
    let title = text(projectOption, "title") ?? destination.deletingPathExtension().lastPathComponent

    var compiler = [String]()
    var cppCompiler = [String]()
    var linker = [String]()
    var includes = [String]()
    let compilerNodes = direct(selected, "Compiler")
    for node in compilerNodes {
      let values = try options(node)
      compiler += values
      cppCompiler += values
      includes += try directories(node).map { try resolve($0).path }
    }
    let linkerNodes = direct(selected, "Linker")
    for node in linkerNodes {
      linker += try options(node)
      linker += try directories(node).map { "-L" + (try resolve($0).path) }
      linker += try libraries(node).map { $0.hasPrefix("-l") ? $0 : "-l\($0)" }
    }
    // Project-level compiler entries are inherited by targets in Code::Blocks.
    if let projectNode {
      for node in direct(projectNode, "Compiler") {
        let values = try options(node)
        compiler += values
        cppCompiler += values
        includes += try directories(node).map { try resolve($0).path }
      }
      for node in direct(projectNode, "Linker") {
        linker += try options(node)
        linker += try directories(node).map { "-L" + (try resolve($0).path) }
        linker += try libraries(node).map { $0.hasPrefix("-l") ? $0 : "-l\($0)" }
      }
    }
    func unique(_ values: [String]) -> [String] {
      var seen = Set<String>()
      return values.filter { seen.insert($0).inserted }
    }
    compiler = unique(compiler)
    cppCompiler = unique(cppCompiler)
    linker = unique(linker)
    includes = unique(includes)

    let projectUnits = direct(projectNode, "Unit")
    let targetUnits = direct(selected, "Unit")
    let inputUnits = projectUnits.isEmpty ? targetUnits : projectUnits
    var units = [(url: URL, cpp: Bool, compile: Bool, link: Bool, folder: String, priority: Int)]()
    for unit in inputUnits {
      guard let raw = text(unit, "filename") else { continue }
      let file = try resolve(raw)
      let options = direct(unit, "Option")
      let option = options.first(where: { text($0, "target") == configuration })
        ?? options.first(where: { text($0, "target") == nil })
      if !options.isEmpty, option == nil { continue }
      let ext = file.pathExtension.lowercased()
      let sourceExtensions = ["c", "cc", "cpp", "cxx", "c++", "m", "mm", "rc"]
      let defaultCompile = sourceExtensions.contains(ext)
      let compile = text(option, "compile").map { $0 != "0" } ?? defaultCompile
      let link = text(option, "link").map { $0 != "0" } ?? defaultCompile
      let compileAs = text(option, "compileAs")?.lowercased()
      let cpp =
        compileAs == "c"
        ? false
        : compileAs == "cpp" || compileAs == "c++"
        ? true
        : !["c", "m", "rc"].contains(ext)
      let folder = (text(option, "virtualFolder") ?? "")
        .replacingOccurrences(of: "|", with: "/")
        .replacingOccurrences(of: "\\", with: "/")
        .split(separator: "/", omittingEmptySubsequences: true)
        .map(String.init).joined(separator: "/")
      let priority = Int(text(option, "weight") ?? "1000") ?? 1000
      units.append((file, cpp, compile, link, folder, priority))
    }
    guard !units.isEmpty else { throw Problem("No Code::Blocks source units found") }

    func targetOption(_ key: String) -> String? {
      direct(selected, "Option").first.flatMap { text($0, key) }
    }
    let type: Int
    switch (targetOption("type") ?? "").lowercased() {
    case "0", "gui", "windows": type = 0
    case "2", "static", "staticlib": type = 2
    case "3", "dynamic", "shared": type = 3
    default: type = 1
    }
    var p = DevProject(new: destination, type: type, cpp: units.contains { $0.cpp })
    p.set("Name", title)
    p.set("Compiler", compiler.map { "\"\($0.replacingOccurrences(of: "\"", with: ""))\"" }.joined(separator: " "))
    p.set(
      "CppCompiler",
      cppCompiler.map { "\"\($0.replacingOccurrences(of: "\"", with: ""))\"" }.joined(separator: " "))
    p.set("Linker", linker.map { "\"\($0.replacingOccurrences(of: "\"", with: ""))\"" }.joined(separator: " "))
    p.set("Includes", quotedList(includes))
    p.set("Libs", "")
    p.set("ResourceIncludes", "")

    for unit in units {
      try p.add(unit.url)
      let section = "Unit\(try p.units.count)"
      let raw = try relativePath(unit.url.path)
      p.set("FileName", raw, section)
      p.set("CompileCpp", unit.cpp ? "1" : "0", section)
      p.set("Compile", unit.compile ? "1" : "0", section)
      p.set("Link", unit.link ? "1" : "0", section)
      p.set("Priority", String(unit.priority), section)
      if !unit.folder.isEmpty {
        p.set("Folder", unit.folder, section)
      }
    }
    let folders = units.map(\.folder).filter { !$0.isEmpty }
    if !folders.isEmpty { p.set("Folders", Array(Set(folders)).sorted().joined(separator: ",")) }

    if let output = targetOption("output"), !output.isEmpty {
      let outputURL = try resolve(output)
      let projectRoot = source.deletingLastPathComponent().standardizedFileURL.path
      let directory = outputURL.deletingLastPathComponent().path
      let relativeDirectory =
        directory.hasPrefix(projectRoot + "/")
        ? String(directory.dropFirst(projectRoot.count + 1))
        : directory
      p.set("ExeOutput", relativeDirectory == "." ? "" : relativeDirectory)
      p.set("OverrideOutput", "1")
      p.set("OverrideOutputName", outputURL.lastPathComponent)
    }
    try p.save()
    return p
  }
}
