// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

struct ClassBlueprint {
  var name: String
  var arguments = ""
  var baseName = ""
  var baseHeader = ""
  var access = "public"
  var constructor = false
  var destructor = false
}

enum ClassFileGenerator {
  static func generate(_ blueprint: ClassBlueprint, headerName: String) throws -> (
    header: String, source: String
  ) {
    guard
      blueprint.name.range(of: #"^[A-Za-z_][A-Za-z_0-9]*$"#, options: .regularExpression) != nil,
      blueprint.arguments.rangeOfCharacter(from: .newlines) == nil,
      !blueprint.arguments.contains(where: { ";{}".contains($0) }),
      ["public", "protected", "private"].contains(blueprint.access)
    else { throw Problem("Invalid C++ class definition.") }
    let macroBase = headerName.uppercased().replacingOccurrences(
      of: "[^A-Z0-9_]", with: "_", options: .regularExpression)
    let guardName = "DEVCPP_" + macroBase
    let include = blueprint.baseHeader.trim
    let inheritance = blueprint.baseName.trim
    var header = "#ifndef \(guardName)\n#define \(guardName)\n"
    if !include.isEmpty { header += "\n#include \"\(escape(include))\"\n" }
    header += "\nclass \(blueprint.name)"
    if !inheritance.isEmpty {
      header += " : \(blueprint.access) \(inheritance)"
    }
    header += "\n{\npublic:\n"
    if blueprint.constructor {
      header += "\t\(blueprint.name)(\(blueprint.arguments));\n"
    }
    if blueprint.destructor {
      header += "\t~\(blueprint.name)();\n"
    }
    header += "protected:\n};\n\n#endif  // \(guardName)\n"

    var source = "#include \"\(escape(headerName))\"\n"
    if blueprint.constructor {
      source += "\n\(blueprint.name)::\(blueprint.name)(\(blueprint.arguments))\n{\n}\n"
    }
    if blueprint.destructor {
      source += "\n\(blueprint.name)::~\(blueprint.name)()\n{\n}\n"
    }
    return (header, source)
  }

  private static func escape(_ path: String) -> String {
    path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
  }
}
