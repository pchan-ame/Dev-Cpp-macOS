// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

struct MemberVariableBlueprint {
  let owner: String
  let type: String
  let name: String
  let access: String
  let getter: String
  let setter: String
  let makeGetter: Bool
  let inlineGetter: Bool
  let makeSetter: Bool
  let inlineSetter: Bool
}

struct MemberVariableResult {
  let header: String
  let implementation: String?
}

enum MemberVariableEditor {
  static func generate(
    _ member: MemberVariableBlueprint, header: String, source: String?
  ) throws -> MemberVariableResult {
    let identifier = #"^[A-Za-z_]\w*$"#
    guard member.owner.range(of: identifier, options: .regularExpression) != nil,
      member.name.range(of: identifier, options: .regularExpression) != nil,
      !member.type.trim.isEmpty,
      member.type.range(
        of: #"^[A-Za-z_]\w*(?:[\w:]|\s|[<>,*&])*\*?$"#, options: .regularExpression) != nil,
      ["private", "protected", "public"].contains(member.access)
    else { throw Problem("Invalid C++ member variable declaration.") }
    guard
      !member.makeGetter
        || member.getter.range(of: identifier, options: .regularExpression) != nil,
      !member.makeSetter
        || member.setter.range(of: identifier, options: .regularExpression) != nil,
      !(member.makeGetter && member.makeSetter && member.getter == member.setter)
    else { throw Problem("Invalid getter or setter name.") }
    if (member.makeGetter && !member.inlineGetter) || (member.makeSetter && !member.inlineSetter) {
      guard source != nil else {
        throw Problem("A matching source file is required for non-inline accessors.")
      }
    }

    var updated = try CxxMemberEditor.insertDeclaration(
      "\(member.type.trim) \(member.name);", owner: member.owner, access: member.access,
      into: header)
    var definitions = [String]()
    if member.makeGetter {
      let body = "\(member.type.trim) \(member.getter)()"
      let declaration =
        member.inlineGetter
        ? "\(body) {\n\t\t\treturn \(member.name);\n\t\t}"
        : body + ";"
      updated = try CxxMemberEditor.insertDeclaration(
        declaration, owner: member.owner, access: "public", into: updated)
      if !member.inlineGetter {
        definitions.append(
          "\(member.type.trim) \(member.owner)::\(member.getter)()\n{\n\treturn \(member.name);\n}\n"
        )
      }
    }
    if member.makeSetter {
      let body = "void \(member.setter)(\(member.type.trim) x)"
      let declaration =
        member.inlineSetter
        ? "\(body) {\n\t\t\t\(member.name) = x;\n\t\t}"
        : body + ";"
      updated = try CxxMemberEditor.insertDeclaration(
        declaration, owner: member.owner, access: "public", into: updated)
      if !member.inlineSetter {
        definitions.append(
          "void \(member.owner)::\(member.setter)(\(member.type.trim) x)\n{\n\t\(member.name) = x;\n}\n"
        )
      }
    }

    let implementation: String?
    if definitions.isEmpty {
      implementation = nil
    } else {
      var output = source ?? ""
      let newline = output.contains("\r\n") ? "\r\n" : "\n"
      if !output.isEmpty {
        if !output.hasSuffix("\n") && !output.hasSuffix("\r") { output += newline }
        output += newline
      }
      output += definitions.joined(separator: newline)
        .replacingOccurrences(of: "\n", with: newline)
      implementation = output
    }
    return MemberVariableResult(header: updated, implementation: implementation)
  }
}
