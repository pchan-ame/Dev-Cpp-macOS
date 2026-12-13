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
  try check(
    EditorPreferences.indentation(
      before: "\tif (ready) {", autoIndent: true, addIndent: true, useTabs: true, tabWidth: 4)
      == "\t\t",
    "Tab-based block indentation")
  let functionBreak = EditorPreferences.newlineInsertion(
    before: "int main(){", after: "}", autoIndent: true, addIndent: true, useTabs: true,
    tabWidth: 4)
  try check(
    functionBreak.text == "\n\t\n" && functionBreak.cursorOffset == 2,
    "Paired main braces put the closing brace at column one")
  let nestedBreak = EditorPreferences.newlineInsertion(
    before: "int main(){\n\tif (ready) {", after: "}", autoIndent: true, addIndent: true,
    useTabs: true, tabWidth: 4)
  try check(nestedBreak.text == "\n\t\t\n\t", "Nested pair indentation and outdent")
  let spacedPair = EditorPreferences.newlineInsertion(
    before: "  for (;;) {", after: "  }", autoIndent: true, addIndent: true,
    useTabs: true, tabWidth: 4)
  try check(
    spacedPair.text == "\n      \n  " && spacedPair.cursorOffset == 7
      && spacedPair.replacementRange.length == 2,
    "Partial indent gains a full level and whitespace inside a brace pair is replaced")
  let multiline = EditorPreferences.newlineInsertion(
    before: "\tif (ok) {", after: "\n\t}", autoIndent: true, addIndent: true,
    useTabs: true, tabWidth: 4)
  try check(
    multiline.text == "\n\t\t" && multiline.replacementRange.length == 0,
    "An existing closing line is not split twice")
  let commentedBrace = EditorPreferences.newlineInsertion(
    before: "void f() { // {", after: "", autoIndent: true, addIndent: true, useTabs: false,
    tabWidth: 2)
  try check(commentedBrace.text == "\n  ", "Braces in comments do not change indentation")
  let quotedBrace = EditorPreferences.newlineInsertion(
    before: "const char *s = \"{\";", after: "", autoIndent: true, addIndent: true,
    useTabs: false, tabWidth: 2)
  try check(quotedBrace.text == "\n", "Braces in strings do not change indentation")
  try check(
    EditorPreferences.indentation(
      before: "  namespace demo {", autoIndent: true, addIndent: true, useTabs: false, tabWidth: 2)
      == "    ",
    "Space-based block indentation")
  try check(
    EditorPreferences.indentation(
      before: "  value;", autoIndent: true, addIndent: true, useTabs: false, tabWidth: 2) == "  ",
    "Preserved indentation")
  try check(
    EditorPreferences.indentation(
      before: "\tvalue {", autoIndent: false, addIndent: true, useTabs: true, tabWidth: 4
    ).isEmpty,
    "Disabled auto indentation")
  try check(
    EditorPreferences.dedentedIndentation("\t\t", useTabs: true, tabWidth: 4) == "\t",
    "Closing brace dedents one tab")
  try check(
    EditorPreferences.trimTrailingWhitespace("a  \r\nb\t\n") == "a\r\nb\n",
    "Trailing whitespace normalization")
  let settingsDomain = "org.dev-cpp.macOS.porting-tests"
  let settings = UserDefaults(suiteName: settingsDomain)!
  settings.removePersistentDomain(forName: settingsDomain)
  try check(
    EditorPreferences.defaultLanguageIndex(in: settings) == 0, "Default C++ project language")
  settings.set(false, forKey: "defaultCpp")
  try check(EditorPreferences.defaultLanguageIndex(in: settings) == 1, "Default C project language")
  settings.set(999, forKey: "defaultEncoding")
  try check(
    EditorPreferences.defaultEncodingIndex(in: settings) == SourceText.formats.count - 1,
    "Default encoding upper limit")
  settings.set(-1, forKey: "defaultEncoding")
  try check(EditorPreferences.defaultEncodingIndex(in: settings) == 0, "Default encoding lower limit")
  settings.set(30, forKey: "recentLimit")
  try check(EditorPreferences.recentLimit(in: settings) == 15, "Recent list upper limit")
  settings.set(-4, forKey: "recentLimit")
  try check(EditorPreferences.recentLimit(in: settings) == 0, "Recent list lower limit")
  let sampleFile = dir.appendingPathComponent("sample.cpp")
  let epoch = Date(timeIntervalSince1970: 0)
  try check(
    EditorPreferences.autoSaveURL(for: sampleFile, mode: 0, at: epoch) == nil,
    "Autosave overwrite mode")
  try check(
    EditorPreferences.autoSaveURL(for: sampleFile, mode: 1, at: epoch)?.lastPathComponent
      == "sample.0.cpp",
    "Unix timestamp autosave path")
  let expectedTimestamp = DateFormatter()
  expectedTimestamp.locale = Locale(identifier: "en_US_POSIX")
  expectedTimestamp.timeZone = .current
  expectedTimestamp.dateFormat = "yyyy MM dd HH mm ss"
  try check(
    EditorPreferences.autoSaveURL(for: sampleFile, mode: 2, at: epoch)?.lastPathComponent
      == "sample.\(expectedTimestamp.string(from: epoch)).cpp",
    "Formatted timestamp autosave path")
  settings.removePersistentDomain(forName: settingsDomain)
  let terminal = AnsiTerminal()
  let runSummary = ConsoleRunSummary.text(elapsed: 0.01359, returnValue: 0)
  try check(
    runSummary.contains(String(repeating: "-", count: 70))
      && runSummary.contains("Process exited after 0.01359 seconds with return value 0")
      && runSummary.contains("Press any key to continue"),
    "Windows-style process summary")
  terminal.feed("state: 0%\rstate: 100%\n")
  try check(terminal.plainText == "state: 100%\n", "Carriage return replaces terminal line")
  terminal.reset()
  terminal.feed("plain \u{1b}[31")
  terminal.feed("mred\u{1b}[0m done\n")
  try check(terminal.plainText == "plain red done\n", "Split ANSI color sequence")
  try check(terminal.lines[0][6].style.foreground == .indexed(1), "ANSI foreground color state")
  terminal.reset()
  terminal.feed("abcdef\u{1b}[3G\u{1b}[Kxy\n")
  try check(terminal.plainText == "abxy\n", "Cursor movement and erase-to-end")
  terminal.reset()
  terminal.feed("x\u{1b}[38;2;1;2;3my\n")
  try check(terminal.lines[0][1].style.foreground == .rgb(1, 2, 3), "ANSI truecolor")
  let generatedClass = try ClassFileGenerator.generate(
    ClassBlueprint(
      name: "Widget", arguments: "int value", baseName: "BaseWidget", baseHeader: "BaseWidget.h",
      access: "protected", constructor: true, destructor: true),
    headerName: "widget class.h")
  try check(
    generatedClass.header.contains("#ifndef DEVCPP_WIDGET_CLASS_H")
      && generatedClass.header.contains("class Widget : protected BaseWidget")
      && generatedClass.header.contains("Widget(int value);")
      && generatedClass.header.contains("~Widget();"),
    "Class wizard header generation")
  try check(
    generatedClass.source.contains("#include \"widget class.h\"")
      && generatedClass.source.contains("Widget::Widget(int value)")
      && generatedClass.source.contains("Widget::~Widget()"),
    "Class wizard source generation")
  let baseHeader = dir.appendingPathComponent("BaseWidget.h")
  let generatedHeader = dir.appendingPathComponent("widget class.h")
  let generatedSource = dir.appendingPathComponent("Widget.cpp")
  try "class BaseWidget { public: virtual ~BaseWidget() = default; };\n".write(
    to: baseHeader, atomically: true, encoding: .utf8)
  try generatedClass.header.write(to: generatedHeader, atomically: true, encoding: .utf8)
  try generatedClass.source.write(to: generatedSource, atomically: true, encoding: .utf8)
  _ = try run(
    Command(
      "/usr/bin/clang++", ["-std=c++17", "-fsyntax-only", "-I", dir.path, generatedSource.path]),
    at: dir)
  print("PASS: class wizard files and inheritance compile")
  let memberHeader = """
    class MemberTarget {
    public:
      virtual ~MemberTarget() = default;
    private:
      int value;
    };
    """
  let blueprint = MemberFunctionBlueprint(
    owner: "MemberTarget", returnType: "int", name: "calculate", arguments: "int input",
    access: "public", isStatic: false, isVirtual: false, isPure: false, isInline: false,
    addTodo: true)
  let memberHeaderWithDeclaration = try CxxMemberEditor.insert(blueprint, into: memberHeader)
  try check(
    memberHeaderWithDeclaration.contains("int calculate(int input);")
      && memberHeaderWithDeclaration.contains("virtual ~MemberTarget"),
    "Member wizard declaration insertion")
  let memberSource = dir.appendingPathComponent("MemberTarget.cpp")
  try memberHeaderWithDeclaration.write(
    to: dir.appendingPathComponent("MemberTarget.h"), atomically: true, encoding: .utf8)
  try ("#include \"MemberTarget.h\"\n" + blueprint.definition).write(
    to: memberSource, atomically: true, encoding: .utf8)
  _ = try run(
    Command(
      "/usr/bin/clang++", ["-std=c++17", "-fsyntax-only", "-I", dir.path, memberSource.path]),
    at: dir)
  let abstractBlueprint = MemberFunctionBlueprint(
    owner: "MemberTarget", returnType: "void", name: "reset", arguments: "", access: "protected",
    isStatic: false, isVirtual: true, isPure: true, isInline: false, addTodo: false)
  let abstractHeader = try CxxMemberEditor.insert(
    abstractBlueprint, into: memberHeaderWithDeclaration)
  try abstractHeader.write(
    to: dir.appendingPathComponent("MemberTarget.h"), atomically: true, encoding: .utf8)
  _ = try run(
    Command(
      "/usr/bin/clang++", ["-std=c++17", "-fsyntax-only", "-I", dir.path, memberSource.path]),
    at: dir)
  print("PASS: member wizard declarations and implementation compile")
  let propertyHeader = dir.appendingPathComponent("PropertyHolder.h")
  let propertySource = dir.appendingPathComponent("PropertyHolder.cpp")
  let propertyBlueprint = MemberVariableBlueprint(
    owner: "PropertyHolder", type: "int", name: "value", access: "private",
    getter: "GetValue", setter: "SetValue", makeGetter: true, inlineGetter: false,
    makeSetter: true, inlineSetter: false)
  let property = try MemberVariableEditor.generate(
    propertyBlueprint,
    header: "class PropertyHolder {\npublic:\n\tvoid reset();\n};\n",
    source: "#include \"PropertyHolder.h\"\n")
  try property.header.write(to: propertyHeader, atomically: true, encoding: .utf8)
  try property.implementation!.write(to: propertySource, atomically: true, encoding: .utf8)
  let propertyMain = dir.appendingPathComponent("property_main.cpp")
  try
    "#include \"PropertyHolder.h\"\nint main(){PropertyHolder h;h.SetValue(23);return h.GetValue()==23?0:1;}\n"
    .write(to: propertyMain, atomically: true, encoding: .utf8)
  let propertyBinary = dir.appendingPathComponent("property-test")
  _ = try run(
    Command(
      "/usr/bin/clang++",
      [
        "-std=c++17", propertySource.path, propertyMain.path,
        "-o", propertyBinary.path,
      ]), at: dir)
  _ = try run(Command(propertyBinary.path, []), at: dir)

  let inlineBlueprint = MemberVariableBlueprint(
    owner: "InlineHolder", type: "unsigned long", name: "count", access: "private",
    getter: "GetCount", setter: "SetCount", makeGetter: true, inlineGetter: true,
    makeSetter: true, inlineSetter: true)
  let inlineProperty = try MemberVariableEditor.generate(
    inlineBlueprint, header: "struct InlineHolder {};\n", source: nil)
  try check(inlineProperty.implementation == nil, "Inline variable accessors need no source")
  let inlineHeader = dir.appendingPathComponent("InlineHolder.h")
  try inlineProperty.header.write(to: inlineHeader, atomically: true, encoding: .utf8)
  let inlineMain = dir.appendingPathComponent("inline_main.cpp")
  try
    "#include \"InlineHolder.h\"\nint main(){InlineHolder h;h.SetCount(9);return h.GetCount()==9?0:1;}\n"
    .write(to: inlineMain, atomically: true, encoding: .utf8)
  let inlineBinary = dir.appendingPathComponent("inline-test")
  _ = try run(
    Command("/usr/bin/clang++", ["-std=c++17", inlineMain.path, "-o", inlineBinary.path]),
    at: dir)
  _ = try run(Command(inlineBinary.path, []), at: dir)
  var rejectedProperty = false
  do {
    _ = try MemberVariableEditor.generate(
      MemberVariableBlueprint(
        owner: "PropertyHolder", type: "int", name: "bad-name", access: "private",
        getter: "GetValue", setter: "SetValue", makeGetter: false, inlineGetter: false,
        makeSetter: false, inlineSetter: false),
      header: property.header, source: nil)
  } catch { rejectedProperty = true }
  try check(rejectedProperty, "Variable wizard rejects invalid identifiers")
  print("PASS: member variable scope, inline and source accessors compile")
  let headerRoot = dir.appendingPathComponent("Header Lookup", isDirectory: true)
  let headerFolder = headerRoot.appendingPathComponent("include dir/nested", isDirectory: true)
  try fm.createDirectory(at: headerFolder, withIntermediateDirectories: true)
  let headerFile = headerFolder.appendingPathComponent("value header.h")
  try "#pragma once\n".write(to: headerFile, atomically: true, encoding: .utf8)
  let headerSource = headerRoot.appendingPathComponent("main.cpp")
  let includeLine = "#include <nested/value header.h>\n"
  try includeLine.write(to: headerSource, atomically: true, encoding: .utf8)
  var headerProject = DevProject(
    new: headerRoot.appendingPathComponent("headers.dev"), type: 1, cpp: true)
  headerProject.set("Includes", "\"include dir\"")
  try headerProject.save()
  headerProject = try DevProject(headerProject.url)
  let clickedName = "value header.h"
  let clickedOffset = includeLine.ns.range(of: clickedName).location + 3
  let includeRef = IncludeReference.at(includeLine, utf16Offset: clickedOffset)
  try check(includeRef == IncludeReference(path: "nested/value header.h", quoted: false), "Shift-click include parsing")
  try check(
    HeaderNavigation.resolve(
      includeRef!, source: headerSource, project: headerProject, compiler: "/usr/bin/clang++",
      windows: false)?.standardizedFileURL == headerFile.standardizedFileURL,
    "Project header include resolution")
  let standardHeader = IncludeReference(path: "iostream", quoted: false)
  try check(
    HeaderNavigation.resolve(
      standardHeader, source: headerSource, project: nil, compiler: "/usr/bin/clang++",
      windows: false) != nil,
    "Compiler system header resolution")
  print("PASS: Shift-click header parsing and include search paths")
  let nestedClassSource = """
    class OuterTarget {
      class InnerTarget {
      public:
        int nested;
      };
    };
    """
  let outerBlueprint = MemberFunctionBlueprint(
    owner: "OuterTarget", returnType: "void", name: "reset", arguments: "", access: "public",
    isStatic: false, isVirtual: false, isPure: false, isInline: true, addTodo: false)
  let nestedResult = try CxxMemberEditor.insert(outerBlueprint, into: nestedClassSource)
  guard let outerMember = nestedResult.range(of: "void reset()"),
    let nestedDeclaration = nestedResult.range(of: "class InnerTarget")
  else { throw Problem("Nested class insertion fixture") }
  try check(outerMember.lowerBound < nestedDeclaration.lowerBound, "Nested class scope isolation")
  let nestedHeader = dir.appendingPathComponent("Nested.h")
  try nestedResult.write(to: nestedHeader, atomically: true, encoding: .utf8)
  let nestedCompile = dir.appendingPathComponent("Nested.cpp")
  try "#include \"Nested.h\"\n".write(to: nestedCompile, atomically: true, encoding: .utf8)
  _ = try run(
    Command(
      "/usr/bin/clang++", ["-std=c++17", "-fsyntax-only", "-I", dir.path, nestedCompile.path]),
    at: dir)
  let encodingSamples = [
    "你好\n", "你好\n", "你好\n", "你好\n", "你好\n", "café\n", "Привет\n", "日本語\n",
    "繁體中文\n", "café\n",
  ]
  for (i, sampleText) in encodingSamples.enumerated() {
    var doc = SourceText(sampleText)
    doc.format = i
    doc.newline = "\r\n"
    let raw = try doc.data()
    let decoded = try SourceText(data: raw, as: i >= 4 ? i : nil)
    try check(try decoded.data() == raw && decoded.value == doc.value, "Encoding \(i)")
  }
  var legacy = SourceText("汉字")
  legacy.format = 5
  do {
    _ = try legacy.data()
    throw Problem("Lossy save")
  } catch let error as Problem where error.localizedDescription.contains("UTF-8") {}
  let sample = try DevProject(URL(fileURLWithPath: "../Source/Tests/Project/TestProject.dev"))
  try check(
    sample.path("<PROJECTPATH>/中文文件.cpp").path
      == sample.root.appendingPathComponent("中文文件.cpp").path,
    "Project path macro expansion")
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
  try check(
    build.output.deletingLastPathComponent().standardizedFileURL == dir.standardizedFileURL,
    "Default native executable is placed in the project/source directory")
  try build.prepare(clean: true)
  for cmd in build.commands { _ = try run(cmd, at: dir) }
  try check(
    try run(Command(build.output.path, []), at: dir).trim == "answer=42",
    "Mixed C/C++ output runs from the project/source directory")
  print("PASS: mixed C/C++, source-directory executable, Windows paths, Unicode, spaces")
  let singleSourceDir = dir.appendingPathComponent("single source with spaces", isDirectory: true)
  try fm.createDirectory(at: singleSourceDir, withIntermediateDirectories: true)
  let singleSource = singleSourceDir.appendingPathComponent("single.cpp")
  try "#include <iostream>\nint main(){std::cout << \"single-file-ok\\n\";}\n".write(
    to: singleSource, atomically: true, encoding: .utf8)
  let singleBuild = try Build(file: singleSource)
  try check(
    singleBuild.output.deletingLastPathComponent().standardizedFileURL
      == singleSourceDir.standardizedFileURL,
    "Single-source executable is beside its CPP file")
  try singleBuild.prepare(clean: true)
  for command in singleBuild.commands { _ = try run(command, at: singleSourceDir) }
  try check(
    try run(Command(singleBuild.output.path, []), at: singleSourceDir).trim == "single-file-ok",
    "Single-source executable runs from its CPP directory")
  print("PASS: single CPP executable beside its source")
  let nestedProjectFile = dir.appendingPathComponent("nested.dev")
  let nestedSourceDir = dir.appendingPathComponent("src", isDirectory: true)
  try fm.createDirectory(at: nestedSourceDir, withIntermediateDirectories: true)
  let nestedMain = nestedSourceDir.appendingPathComponent("nested.cpp")
  try "#include <iostream>\nint main(){std::cout << \"project-source-ok\\n\";}\n".write(
    to: nestedMain, atomically: true, encoding: .utf8)
  var nestedProject = DevProject(new: nestedProjectFile, type: 1, cpp: true)
  try nestedProject.add(nestedMain)
  try nestedProject.save()
  let nestedBuild = try Build(file: nestedMain, project: nestedProject)
  try check(
    nestedBuild.output.deletingLastPathComponent().standardizedFileURL
      == nestedSourceDir.standardizedFileURL,
    "Project executable follows the active CPP source directory")
  try nestedBuild.prepare(clean: true)
  for command in nestedBuild.commands { _ = try run(command, at: dir) }
  try check(
    try run(Command(nestedBuild.output.path, []), at: dir).trim == "project-source-ok",
    "Project executable runs from its CPP directory")
  print("PASS: project executable beside active CPP source")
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
  // Native macOS profiling uses /usr/bin/sample because GNU gprof is a
  // Windows/TDM-GCC tool. Exercise the same long-running process and report
  // path that the GUI Profile action uses.
  let profileSource = dir.appendingPathComponent("profile_target.c")
  try "#include <unistd.h>\nint main(void){ for(;;) sleep(1); }\n".write(
    to: profileSource, atomically: true, encoding: .utf8)
  let profileBinary = dir.appendingPathComponent("profile-target")
  _ = try run(
    Command("/usr/bin/clang", ["-g", "-O0", profileSource.path, "-o", profileBinary.path]), at: dir)
  let target = Process()
  target.executableURL = URL(fileURLWithPath: profileBinary.path)
  target.currentDirectoryURL = dir
  try target.run()
  defer {
    if target.isRunning { target.terminate() }
    target.waitUntilExit()
  }
  let sampler = Process()
  sampler.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
  sampler.currentDirectoryURL = dir
  let sampleReport = dir.appendingPathComponent("sample.txt")
  sampler.arguments = [
    String(target.processIdentifier), "1", "1", "-mayDie", "-fullPaths", "-file", sampleReport.path,
  ]
  try sampler.run()
  sampler.waitUntilExit()
  try check(
    sampler.terminationStatus == 0 && fm.fileExists(atPath: sampleReport.path),
    "Native sample profiler did not produce a report")
  let report = try String(contentsOf: sampleReport, encoding: .utf8)
  try check(report.contains("Analysis of sampling") && report.contains("profile-target"), report)
  print("PASS: native macOS sample profiler")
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
  try check(
    try run(Command(unitBuild.output.path, []), at: dir).trim == "answer=42", "Custom unit build")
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
  try fm.createDirectory(
    at: cbHeader.deletingLastPathComponent(), withIntermediateDirectories: true)
  try
    "#ifndef GLOBAL\n#error missing project-level compiler flags\n#endif\n#define CB_VALUE VALUE\n"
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
  try check(
    try !cbImported.units[1].compile && !cbImported.units[1].link, "Code::Blocks header default")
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
