// SPDX-License-Identifier: GPL-2.0-or-later
// Adapted from ImportMSVCFrm.pas (c) 2004 Bloodshed Software.
import Foundation

struct MSProject {
  let source: URL
  var configurations = [String]()
  private var lines = [String]()
  private var xml: XMLDocument?
  init(_ url: URL) throws {
    source = url
    let data = try Data(contentsOf: url)
    switch url.pathExtension.lowercased() {
    case "dsp":
      lines = try SourceText(data: data).value.components(separatedBy: "\n").map(\.trim)
      configurations = lines.filter { $0.hasPrefix("# Name ") }.map {
        String($0.dropFirst(7)).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
      }
    case "vcxproj":
      xml = try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever])
      configurations = try nodes("ProjectConfiguration").compactMap {
        $0.attribute(forName: "Include")?.stringValue
      }
    default: throw Problem("Choose a Visual C++ .dsp or .vcxproj file")
    }
  }
  private func nodes(_ tag: String) throws -> [XMLElement] {
    try xml?.nodes(forXPath: "//*[local-name()='\(tag)']").compactMap { $0 as? XMLElement } ?? []
  }
  func convert(_ destination: URL, configuration: String) throws -> DevProject {
    var units = [String]()
    var defs = [String]()
    var includes = [String]()
    var type = 1
    if xml != nil {
      func enabled(_ element: XMLElement) -> Bool {
        var node: XMLElement? = element
        while let n = node {
          if let condition = n.attribute(forName: "Condition")?.stringValue,
            condition.contains("$(Configuration)"), !condition.contains(configuration)
          {
            return false
          }
          node = n.parent as? XMLElement
        }
        return true
      }
      for tag in ["ClCompile", "ClInclude", "ResourceCompile"] {
        for item in try nodes(tag) where enabled(item) {
          if item.children?.compactMap({ $0 as? XMLElement }).contains(where: {
            $0.localName == "ExcludedFromBuild" && enabled($0) && $0.stringValue == "true"
          }) == true {
            continue
          }
          if let file = item.attribute(forName: "Include")?.stringValue { units.append(file) }
        }
      }
      func fields(_ name: String) throws -> [String] {
        try nodes(name).filter(enabled).flatMap {
          ($0.stringValue ?? "").components(separatedBy: ";")
        }.filter { !$0.isEmpty && !$0.hasPrefix("%(") }
      }
      defs = try fields("PreprocessorDefinitions")
      includes = try fields("AdditionalIncludeDirectories")
      let kind = try fields("ConfigurationType").first
      type =
        kind == "DynamicLibrary"
        ? 3 : kind == "StaticLibrary" ? 2 : try fields("SubSystem").contains("Windows") ? 0 : 1
    } else {
      var active = true
      for line in lines {
        if line.hasPrefix("# TARGTYPE") {
          type = ["0x0101": 0, "0x0102": 3, "0x0103": 1, "0x0104": 2][String(line.suffix(6))] ?? 1
        }
        if line.hasPrefix("SOURCE=") {
          units.append(
            String(line.dropFirst(7)).trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
        }
        if line.hasPrefix("!IF") || line.hasPrefix("!ELSEIF") {
          active = configuration.isEmpty || line.contains(configuration)
        }
        if line.hasPrefix("!ENDIF") { active = true }
        if active && line.hasPrefix("# ADD CPP ") {
          var args = try line.arguments().makeIterator()
          while let arg = args.next() {
            if arg.hasPrefix("/D") || arg.hasPrefix("/I") {
              let value = arg.count == 2 ? args.next() ?? "" : String(arg.dropFirst(2))
              if arg.hasPrefix("/D") { defs.append(value) } else { includes.append(value) }
            }
          }
        }
      }
    }
    guard !units.isEmpty else { throw Problem("No C/C++ files found in this configuration") }
    var p = DevProject(new: destination, type: type, cpp: true)
    func resolve(_ name: String) throws -> URL {
      let path = name.replacingOccurrences(of: "$(ProjectDir)", with: "./").replacingOccurrences(
        of: "\\", with: "/")
      guard !path.contains("$("), !path.contains("\n"), !path.contains("\r"),
        path.dropFirst().first != ":"
      else { throw Problem("Resolve MSBuild path first: " + name) }
      return URL(fileURLWithPath: path, relativeTo: source.deletingLastPathComponent())
        .standardizedFileURL.absoluteURL
    }
    for unit in units { try p.add(resolve(unit)) }
    let flags = defs.map { "\"-D" + $0 + "\"" }.joined(separator: " ")
    p.set("Compiler", flags)
    p.set("CppCompiler", flags)
    p.set(
      "Includes", try includes.map { "\"" + (try resolve($0).path) + "\"" }.joined(separator: ";"))
    try p.document.data().write(to: destination, options: .withoutOverwriting)
    return p
  }
}
