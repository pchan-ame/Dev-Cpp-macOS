// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

@main struct PackageTest {
  static func main() {
    do { try run() } catch {
      print(error)
      exit(1)
    }
  }
  static func run() throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let src = dir.appendingPathComponent("src", isDirectory: true)
    let db = PackageStore(root: dir.appendingPathComponent("store", isDirectory: true))
    try fm.createDirectory(
      at: src.appendingPathComponent("headers/sub"), withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: dir) }
    let manifest = src.appendingPathComponent("test.DevPackage")
    let body = #"""
      [Setup]
      Version=1
      AppName=Hello
      AppVersion=1.0
      MenuName=Hello
      AppVerName=Hello 1.0
      License=COPYING
      [Files]
      headers=<app>\include\;recursive
      """#
    try body.write(to: manifest, atomically: true, encoding: .utf8)
    try "#define OK 42".write(
      to: src.appendingPathComponent("headers/sub/test.h"), atomically: true, encoding: .utf8)
    try "sample notice".write(
      to: src.appendingPathComponent("COPYING"), atomically: true, encoding: .utf8)
    let archive = dir.appendingPathComponent("Hello.DevPak")
    let tar = Command("/usr/bin/tar", ["-cjf", archive.path, "."]).process(in: src)
    try tar.run()
    tar.waitUntilExit()
    let item = try db.install(archive)
    guard try db.verify(item).isEmpty,
      try String(contentsOf: item.appendingPathComponent("Notices/license.txt"), encoding: .utf8)
        == "sample notice"
    else { throw Problem("Missing notice") }
    print(try db.receipt(item).files)
    try fm.removeItem(at: item.appendingPathComponent("include/sub/test.h"))
    guard try db.verify(item) == ["include/sub/test.h"] else { throw Problem("Verification") }
    try db.remove(item)
    try body.replacingOccurrences(of: "include", with: "../outside").write(
      to: manifest, atomically: true, encoding: .utf8)
    do {
      _ = try db.install(manifest)
      throw Problem("Invalid path accepted")
    } catch let e as Problem where e.localizedDescription.contains("Unsupported package path") {}
    guard db.installed.isEmpty else { throw Problem("Partial install") }
    print("PASS: DevPak, recursive copy, licenses, verification, removal, path containment")
  }
}
