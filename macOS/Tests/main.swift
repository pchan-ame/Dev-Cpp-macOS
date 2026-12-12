// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

func check(_ value: Bool, _ message: String) throws {
  if !value { throw Problem(message) }
}
func run(_ cmd: Command, at dir: URL, fails: Bool = false) throws -> String {
  let p = cmd.process(in: dir)
  let pipe = Pipe()
  p.standardOutput = pipe
  p.standardError = pipe
  try p.run()
  let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
  p.waitUntilExit()
  try check((p.terminationStatus != 0) == fails, "\(cmd.display)\n\(text)")
  return text
}
func test() throws {
  let fm = FileManager.default
  let dir = fm.temporaryDirectory.appendingPathComponent("测试 \(UUID())", isDirectory: true)
  try fm.createDirectory(at: dir, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: dir) }
  for i in SourceText.formats.indices {
    var doc = SourceText(i == 5 ? "café\n" : "你好\n")
    doc.format = i
    doc.newline = "\r\n"
    let raw = try doc.data()
    let decoded = try SourceText(data: raw, as: i == 5 ? i : nil)
    try check(try decoded.data() == raw && decoded.value == doc.value, "Encoding \(i)")
  }
  var legacy = SourceText("汉字")
  legacy.format = 5
  do {
    _ = try legacy.data()
    throw Problem("Lossy save")
  } catch let error as Problem where error.localizedDescription.contains("UTF-8") {}
  let sample = try DevProject(URL(fileURLWithPath: "../Source/Tests/Project/TestProject.dev"))
  var hierarchy = sample
  try check(hierarchy.folders.contains("A1/B/C/D"), "Upstream virtual folder")
  hierarchy.set("Folder", "A1/B/C/D", "Unit1")
  try hierarchy.moveFolder("A1/B", to: "A1/新组")
  try check(hierarchy.get("Folder", "Unit1") == "A1/新组/C/D", "Nested folder move")
  try hierarchy.moveFolder("A1/新组", to: "")
  try check(
    hierarchy.get("Folder", "Unit1").isEmpty && hierarchy.folders.contains("E/F/G/H"),
    "Folder removal")
  let fixture = try Build(file: sample.url, project: sample, syntax: true)
  for cmd in fixture.commands { _ = try run(cmd, at: fixture.root) }
  print("PASS: encodings and upstream project")
  let templates = try ProjectTemplate.list(in: URL(fileURLWithPath: "../Templates"))
  for t in templates {
    let folder = dir.appendingPathComponent(t.id, isDirectory: true)
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let demo = try t.create(folder.appendingPathComponent("test.dev"), cpp: true)
    let units = try DevProject(demo.url).units
    try check(units.allSatisfy { fm.fileExists(atPath: $0.file.path) }, "Missing unit in \(t.id)")
    if t.id == "StdThread" || (Build.windowsInstalled && ["WinAnim", "4-DLL"].contains(t.id)) {
      let plan = try Build(file: demo.url, project: demo, windows: t.windows)
      try plan.prepare()
      for cmd in plan.commands { _ = try run(cmd, at: folder) }
      if t.id == "WinAnim" {
        let pe = try Data(contentsOf: plan.output)
        try check(
          pe.range(of: Data("BALLBMP".utf16.flatMap { [UInt8($0), 0] })) != nil,
          "No bitmap resource")
      }
      print("PASS: \(t.id) template built")
    }
  }
  print("PASS: \(templates.count) C++ templates instantiated")
  let url = dir.appendingPathComponent("demo.dev")
  let main = dir.appendingPathComponent("主程序.cpp")
  let lib = dir.appendingPathComponent("lib dir/add.c")
  try fm.createDirectory(at: lib.deletingLastPathComponent(), withIntermediateDirectories: true)
  try "int add(int n) { return n+1; }".write(to: lib, atomically: true, encoding: .utf8)
  try """
  #include <stdio.h>
  extern "C" int add(int);
  int main() {
      int n = add(VALUE);
      printf("answer=%d\\n",n);
      return 0;
  }
  """.write(to: main, atomically: true, encoding: .utf8)
  var project = DevProject(new: url, type: 1, cpp: true)
  try project.add(lib)
  try project.add(main)
  project.set("FileName", "lib dir\\add.c", "Unit1")
  project.set("CppCompiler", "-DVALUE=41")
  project.set("PrivateKey", "ver=2")
  try project.save()
  project = try DevProject(url)
  let build = try Build(file: main, project: project)
  try build.prepare(clean: true)
  for cmd in build.commands { _ = try run(cmd, at: dir) }
  try check(try run(Command(build.output.path, []), at: dir).trim == "answer=42", "Mixed C/C++")
  print("PASS: mixed C/C++, Windows paths, Unicode, spaces")
  if Build.windowsInstalled {
    let win = try Build(file: main, project: project, windows: true, profile: true)
    try win.prepare(clean: true)
    try win.makefile.write(
      to: dir.appendingPathComponent("Makefile.win"), atomically: true, encoding: .utf8)
    _ = try run(Command("/usr/bin/make", ["-f", "Makefile.win"]), at: dir)
    try check(
      try run(Build.wine(Build.windowsPath(win.output.path), []), at: win.cache).trim
        == "answer=42", "Windows PE")
    let winMakeRoot = fm.temporaryDirectory.appendingPathComponent(
      "DevCppMake-\(UUID().uuidString)", isDirectory: true)
    try fm.createDirectory(at: winMakeRoot, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: winMakeRoot) }
    let winCustomMake = winMakeRoot.appendingPathComponent("custom-windows.mk")
    try "all:\n\t@echo windows-custom-make-ok\n"
      .write(to: winCustomMake, atomically: true, encoding: .utf8)
    var windowsMakeProject = DevProject(
      new: winMakeRoot.appendingPathComponent("custom.dev"), type: 1, cpp: true)
    windowsMakeProject.set("UseCustomMakefile", "1")
    windowsMakeProject.set("CustomMakefile", winCustomMake.lastPathComponent)
    let windowsMakeBuild = try Build(
      file: winMakeRoot.appendingPathComponent("main.cpp"), project: windowsMakeProject,
      windows: true)
    try windowsMakeBuild.prepare()
    let windowsMakeResult = try run(windowsMakeBuild.commands[0], at: winMakeRoot)
    try check(windowsMakeResult.contains("windows-custom-make-ok"), windowsMakeResult)
    print("PASS: Windows custom Makefile through TDM MinGW make")
    let report = try run(win.gprof, at: win.cache)
    try check(report.contains("Flat profile"), report)
    let debug = try run(win.debugger([:], batch: ["bt", "continue"]), at: win.cache)
    try check(debug.contains("Breakpoint 1,") && debug.contains("exited normally"), debug)
    print("PASS: TDM-GCC GDB and GPROF")
    print("PASS: TDM-GCC Windows PE + Wine")
  }
  let log = try run(
    build.debugger([main: [5]], batch: ["frame variable n", "next", "continue"]), at: dir)
  try check(
    log.contains("n = 42") && log.contains("answer=42") && log.contains("stop reason = breakpoint"),
    log)
  print("PASS: LLDB break, variable, next, continue")
  try build.prepare(clean: true)
  try build.makefile.write(
    to: dir.appendingPathComponent("Makefile"), atomically: true, encoding: .utf8)
  _ = try run(Command("/usr/bin/make", []), at: dir)
  try check(try run(Command(build.output.path, []), at: dir).contains("42"), "Makefile")
  let layoutURL = dir.appendingPathComponent("layout.dev")
  var layout = DevProject(new: layoutURL, type: 1, cpp: true)
  try layout.add(lib)
  try layout.add(main)
  layout.set("CppCompiler", "-DVALUE=41")
  layout.set("ExeOutput", "bin/out")
  layout.set("ObjectOutput", "obj")
  layout.set("OverrideOutput", "1")
  layout.set("OverrideOutputName", "custom")
  try layout.save()
  let layoutBuild = try Build(file: main, project: layout)
  try check(
    layoutBuild.output.path == dir.appendingPathComponent("bin/out/custom").path,
    "Project output filename")
  try check(
    layoutBuild.objectRoot.path == dir.appendingPathComponent("obj").path,
    "Project object directory")
  try layoutBuild.prepare(clean: true)
  for command in layoutBuild.commands { _ = try run(command, at: dir) }
  try check(
    try run(Command(layoutBuild.output.path, []), at: dir).trim == "answer=42",
    "Project output build")
  let customMake = dir.appendingPathComponent("custom.mk")
  try """
  all:
  \t/usr/bin/clang -c "\(lib.path)" -o "\(dir.appendingPathComponent("add.o").path)"
  \t/usr/bin/clang++ -std=c++17 -DVALUE=41 "\(main.path)" "\(dir.appendingPathComponent("add.o").path)" -o "\(layoutBuild.output.path)"
  """.write(to: customMake, atomically: true, encoding: .utf8)
  layout.set("UseCustomMakefile", "1")
  layout.set("CustomMakefile", "custom.mk")
  try layout.save()
  let customBuild = try Build(file: main, project: layout)
  try check(customBuild.customMakefile?.path == customMake.path, "Custom Makefile path")
  try customBuild.prepare()
  for command in customBuild.commands { _ = try run(command, at: dir) }
  try check(
    try run(Command(layoutBuild.output.path, []), at: dir).trim == "answer=42",
    "Custom Makefile build")
  print("PASS: project output directories, override name and custom Makefile")
  var unitCustom = layout
  unitCustom.set("UseCustomMakefile", "0")
  unitCustom.set("CustomMakefile", "")
  unitCustom.set("OverrideBuildCmd", "1", "Unit1")
  let unitObject = dir.appendingPathComponent("obj/unit0.o").path
  unitCustom.set(
    "BuildCmd", "/usr/bin/clang -c \"\(lib.path)\" -o \"\(unitObject)\"", "Unit1")
  try unitCustom.save()
  let unitBuild = try Build(file: main, project: unitCustom)
  try unitBuild.prepare(clean: true)
  for command in unitBuild.commands { _ = try run(command, at: dir) }
  try check(try run(Command(unitBuild.output.path, []), at: dir).trim == "answer=42", "Custom unit build")
  try unitBuild.prepare(clean: true)
  try check(
    !fm.fileExists(atPath: unitBuild.output.path)
      && !fm.fileExists(atPath: unitObject),
    "Clean configured output and objects")
  print("PASS: per-unit custom build command")
  let dsp = #"""
    # TARGTYPE "Win32 (x86) Console Application" 0x0103
    # ADD CPP /D "VALUE=41" /I "lib dir"
    # Name "Example - Win32 Debug"
    SOURCE="lib dir\add.c"
    SOURCE=主程序.cpp
    """#
  let xml = #"""
    <Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
    <ItemGroup><ProjectConfiguration Include="Debug|x64"/></ItemGroup>
    <ItemDefinitionGroup Condition="'$(Configuration)|$(Platform)'=='Debug|x64'"><ClCompile><PreprocessorDefinitions>VALUE=41;%(PreprocessorDefinitions)</PreprocessorDefinitions></ClCompile></ItemDefinitionGroup>
    <ItemGroup><ClCompile Include="lib dir\add.c"/><ClCompile Include="主程序.cpp"/><ClCompile Include="missing.cpp"><ExcludedFromBuild>true</ExcludedFromBuild></ClCompile></ItemGroup>
    </Project>
    """#
  for (ext, content) in [("dsp", dsp), ("vcxproj", xml)] {
    let file = dir.appendingPathComponent("sample." + ext)
    try content.write(to: file, atomically: true, encoding: .utf8)
    let foreign = try MSProject(file)
    let imported = try foreign.convert(
      dir.appendingPathComponent(ext + ".dev"), configuration: foreign.configurations[0])
    let plan = try Build(file: main, project: imported)
    try plan.prepare()
    for cmd in plan.commands { _ = try run(cmd, at: dir) }
    try check(try run(Command(plan.output.path, []), at: dir).trim == "answer=42", "Import \(ext)")
  }
  print("PASS: .dsp and .vcxproj import, build and execution")
  let cbRoot = dir.appendingPathComponent("CodeBlocks", isDirectory: true)
  let cbMain = cbRoot.appendingPathComponent("src/main.cpp")
  let cbHeader = cbRoot.appendingPathComponent("include dir/value header.h")
  try fm.createDirectory(at: cbMain.deletingLastPathComponent(), withIntermediateDirectories: true)
  try fm.createDirectory(at: cbHeader.deletingLastPathComponent(), withIntermediateDirectories: true)
  try "#ifndef GLOBAL\n#error missing project-level compiler flags\n#endif\n#define CB_VALUE VALUE\n"
    .write(to: cbHeader, atomically: true, encoding: .utf8)
  try """
  #include <stdio.h>
  #include "value header.h"
  int main() { printf("cb=%d\\n", CB_VALUE); return 0; }
  """.write(to: cbMain, atomically: true, encoding: .utf8)
  let cb = cbRoot.appendingPathComponent("sample.cbp")
  try #"""
  <?xml version="1.0" encoding="UTF-8"?>
  <CodeBlocks_project_file>
    <Project>
      <Option title="Imported CB" />
      <Build>
        <Target title="Debug">
          <Option output="bin/Debug/imported" type="1" />
          <Compiler><Add option="-DVALUE=41" /></Compiler>
        </Target>
        <Target title="Release"><Option output="bin/Release/imported" type="1" />
          <Compiler><Add option="-DVALUE=17" /></Compiler>
        </Target>
      </Build>
      <Compiler><Add option="-DGLOBAL=1" /><Add directory="include dir" /></Compiler>
      <Unit filename="src/main.cpp"><Option compilerVar="CPP" virtualFolder="Sources|C++" weight="10" /></Unit>
      <Unit filename="include dir/value header.h"><Option compilerVar="CPP" virtualFolder="Headers" /></Unit>
    </Project>
  </CodeBlocks_project_file>
  """#.write(to: cb, atomically: true, encoding: .utf8)
  let cbIncoming = try CodeBlocksProject(cb)
  try check(cbIncoming.configurations == ["Debug", "Release"], "Code::Blocks configurations")
  let cbImported = try cbIncoming.convert(
    cbRoot.appendingPathComponent("imported.dev"), configuration: "Debug")
  try check(cbImported.name == "Imported CB", "Code::Blocks project title")
  try check(cbImported.get("Folder", "Unit1") == "Sources/C++", "Code::Blocks virtual folder")
  try check(try cbImported.units.count == 2, "Code::Blocks project-level units")
  try check(try !cbImported.units[1].compile && !cbImported.units[1].link, "Code::Blocks header default")
  try check(cbImported.get("Includes").contains("include dir"), "Code::Blocks project include path")
  let cbPlan = try Build(file: cbMain, project: cbImported)
  try cbPlan.prepare(clean: true)
  for command in cbPlan.commands { _ = try run(command, at: cbRoot) }
  try check(
    try run(Command(cbPlan.output.path, []), at: cbRoot).trim == "cb=41",
    "Code::Blocks import build")
  let cbRelease = try cbIncoming.convert(
    cbRoot.appendingPathComponent("release.dev"), configuration: "Release")
  let releasePlan = try Build(file: cbMain, project: cbRelease)
  try releasePlan.prepare(clean: true)
  for command in releasePlan.commands { _ = try run(command, at: cbRoot) }
  try check(
    try run(Command(releasePlan.output.path, []), at: cbRoot).trim == "cb=17",
    "Code::Blocks target-specific options")
  print("PASS: Code::Blocks target, units, folders and build")
  let duplicate = try project.copy(to: dir.appendingPathComponent("lib dir/copy.dev"))
  var independent = try DevProject(duplicate.url)
  try independent.remove(0)
  try independent.save()
  let reloaded = try DevProject(duplicate.url)
  try check(
    try reloaded.units.map { $0.file.path } == [main.path] && reloaded.get("PrivateKey") == "ver=2",
    "Project copy and unit renumber")
  try check(try DevProject(url).units.count == 2, "Original retained")
  print("PASS: virtual folders, project copy, removal and unit renumber")
  try project.remove(1)
  try project.save()
  try check(try DevProject(url).get("PrivateKey") == "ver=2", "INI passthrough")
  for kind in [2, 3] {
    project.set("Type", String(kind))
    let plan = try Build(file: lib, project: project)
    for c in plan.commands { _ = try run(c, at: dir) }
    try check(
      try run(Command("/usr/bin/nm", [plan.output.path]), at: dir).contains("_add"),
      "library symbols")
  }
  try "int main( {".write(to: main, atomically: true, encoding: .utf8)
  let bad = try Build(file: main, syntax: true)
  try check(try run(bad.commands[0], at: dir, fails: true).contains(":1:"), "diagnostic")
  print("PASS: make, static/dynamic libraries, compiler diagnostics")
}
do { try test() } catch {
  print("FAIL: \(error.localizedDescription)")
  exit(1)
}
