// SPDX-License-Identifier: GPL-2.0-or-later
// macOS counterpart of Compiler.pas, (c) 2004 Bloodshed Software.
import Foundation

enum NativeTools {
  static func value(_ key: String, _ fallback: String) -> String {
    let value = UserDefaults.standard.string(forKey: key)?.trim ?? ""
    return value.isEmpty ? fallback : value
  }
  static var cCompiler: String { value("nativeCCompiler", "/usr/bin/clang") }
  static var cppCompiler: String { value("nativeCppCompiler", "/usr/bin/clang++") }
  static var linker: String { value("nativeLinker", "") }
  static var make: String { value("nativeMake", "/usr/bin/make") }
  static var debugger: String { value("nativeDebugger", "/usr/bin/lldb") }
  static var profiler: String { value("nativeProfiler", "/usr/bin/sample") }
  static var clangd: String { value("nativeClangd", "/usr/bin/clangd") }
}

struct Command {
  let tool: String
  let args: [String]
  init(_ tool: String, _ args: [String]) {
    self.tool = tool
    self.args = args
  }
  var display: String {
    ([tool] + args).map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(
      separator: " ")
  }
  func process(in root: URL) -> Process {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: tool)
    p.currentDirectoryURL = root
    p.arguments = args
    return p
  }
}

struct BuildMacros {
  let root: URL
  let project: DevProject?
  let source: URL
  let executable: URL
  let sourceList: [URL]

  private var values: [String: String] {
    let projectName = project?.name ?? source.deletingPathExtension().lastPathComponent
    let projectFile = project?.url.path ?? ""
    let projectPath = project?.root.path ?? root.path
    let executablePath = executable.path
    let date = DateFormatter()
    date.locale = .current
    date.dateStyle = .short
    let dateTime = DateFormatter()
    dateTime.locale = .current
    dateTime.dateStyle = .short
    dateTime.timeStyle = .short
    return [
      "<DEFAULT>": FileManager.default.homeDirectoryForCurrentUser.path,
      "<DEVCPP>": Bundle.main.bundleURL.path,
      "<DEVCPPVERSION>": "6.3",
      "<EXECPATH>": Bundle.main.executableURL?.deletingLastPathComponent().path ?? "",
      "<DATE>": date.string(from: Date()),
      "<DATETIME>": dateTime.string(from: Date()),
      "<INCLUDE>": "/usr/local/include",
      "<LIB>": "/usr/local/lib",
      "<EXENAME>": executablePath,
      "<PROJECTNAME>": projectName,
      "<PROJECTFILE>": projectFile,
      "<PROJECTPATH>": projectPath,
      "<SOURCESPCLIST>": sourceList.map { "\"\($0.path)\"" }.joined(separator: " "),
      "<SOURCENAME>": source.path,
      "<WORDXY>": "",
    ]
  }

  func expand(_ input: String, source currentSource: URL? = nil) -> String {
    var result = input
    var replacements = values
    if let currentSource { replacements["<SOURCENAME>"] = currentSource.path }
    for (key, value) in replacements {
      result = result.replacingOccurrences(of: key, with: value)
    }
    guard let regex = try? NSRegularExpression(pattern: #"%([A-Za-z_][A-Za-z0-9_]*)%"#) else {
      return result
    }
    for match in regex.matches(in: result, range: result.full).reversed() {
      let key = result.ns.substring(with: match.range(at: 1))
      let value = ProcessInfo.processInfo.environment[key] ?? ""
      result = result.ns.replacingCharacters(in: match.range, with: value)
    }
    return result
  }
}

struct Build {
  let root, output, cache, objectRoot: URL
  let kind: Int
  let windows: Bool
  let customMakefile: URL?
  let makeIncludes: [String]
  var commands: [Command] = []
  var parameters: [String] = []
  var warnings = [String]()
  private var objectFiles = [URL]()
  private var unitMakefiles = [URL: String]()
  private var generatedFiles = [URL: Data]()
  private var generatedCopies = [(source: URL, destination: URL)]()
  init(
    file: URL, project: DevProject? = nil, debug: Bool = true, syntax: Bool = false,
    flags: String = "", windows: Bool = false, profile: Bool = false
  ) throws {
    self.windows = windows
    let dir = project?.root ?? file.deletingLastPathComponent()
    self.root = dir
    let target = project?.name ?? file.deletingPathExtension().lastPathComponent
    let buildCache = dir.appendingPathComponent(".devcpp-mac", isDirectory: true).appendingPathComponent(
      (windows ? "win-" : "mac-") + target, isDirectory: true)
    self.cache = buildCache
    self.kind = Int(project?.get("Type") ?? "1") ?? 1
    guard [1, 2, 3].contains(kind) || (kind == 0 && windows) else {
      throw Problem("Windows GUI projects require the Windows toolchain.")
    }
    let filename = kind == 2 ? "lib\(target).a" : (kind == 3 ? "lib\(target).dylib" : target)
    let winName = target.utf8.allSatisfy { $0 < 128 } ? target : "program"
    // Native executables sit beside the active source file, matching the
    // expected Dev-C++ workflow. Keep intermediates isolated in buildCache.
    var outputDirectory = !windows && kind == 1 ? file.deletingLastPathComponent() : buildCache
    var objectsDirectory = buildCache
    var outputName = windows
      ? winName + (kind == 3 ? ".dll" : kind == 2 ? ".a" : ".exe") : filename
    var custom: URL?
    var includesForMakefile = [String]()
    var warningList = [String]()
    if let p = project {
      if !p.get("ExeOutput").trim.isEmpty {
        outputDirectory = try p.path(p.get("ExeOutput"))
        warningList.append("Using project executable output directory: \(outputDirectory.path)")
      }
      if !p.get("ObjectOutput").trim.isEmpty {
        objectsDirectory = try p.path(p.get("ObjectOutput"))
        warningList.append("Using project object output directory: \(objectsDirectory.path)")
      }
      if p.get("OverrideOutput") == "1", !p.get("OverrideOutputName").trim.isEmpty {
        let name = p.get("OverrideOutputName").trim
        guard name.ns.lastPathComponent == name, !name.contains("\n"), !name.contains("\r") else {
          throw Problem("Invalid output filename")
        }
        outputName = name
      }
      if p.get("UseCustomMakefile") == "1", !p.get("CustomMakefile").trim.isEmpty {
        custom = try p.path(p.get("CustomMakefile"))
      }
      includesForMakefile = try p.get("MakeIncludes").arguments(list: true).map { try p.path($0).path }
    }
    let macroSources = (try? project?.units.map { $0.file }) ?? [file]
    let macros = BuildMacros(
      root: dir, project: project, source: file,
      executable: outputDirectory.appendingPathComponent(outputName), sourceList: macroSources)
    if let p = project {
      includesForMakefile = try macros.expand(p.get("MakeIncludes")).arguments(list: true).map {
        try p.path($0).path
      }
    }
    self.output = outputDirectory.appendingPathComponent(outputName)
    self.objectRoot = objectsDirectory
    self.customMakefile = custom
    self.makeIncludes = includesForMakefile
    self.warnings = warningList
    defer { if windows { commands = commands.map(Self.windowsCommand) } }
    var sources = [
      DevProject.Unit(
        file: file, cpp: file.pathExtension != "c", compile: true, link: true, priority: 1000,
        overrideBuild: false, buildCommand: "", section: "")
    ]
    if let p = project { sources = try p.units.sorted { $0.priority < $1.priority } }
    var shared = try macros.expand(flags).arguments()
    var ld = [String]()
    var objects = [String]()
    var plannedObjects = [URL]()
    if let p = project {
      parameters = try macros.expand(p.get("CommandLine")).arguments()
      for key in ["Includes", "Libs", "ObjFiles"] {
        for path in try macros.expand(p.get(key)).arguments(list: true) {
          let full = try p.path(path).path
          if key == "Includes" {
            shared += ["-I", full]
          } else if key == "Libs" {
            ld += ["-L", full]
          } else {
            objects.append(full)
          }
        }
      }
      ld += try macros.expand(p.get("Linker")).arguments()
      if p.get("CompilerSettings").contains(where: { $0 != "0" }) {
        warnings.append("Windows compiler set ignored; configure Clang flags in Tools.")
      }
    }
    if let custom {
      commands = [
        Command(windows ? "mingw32-make" : NativeTools.make, ["-f", custom.path])
      ]
      objectFiles = plannedObjects
      return
    }
    if profile {
      if windows {
        guard kind == 1 else { throw Problem("GPROF requires a TDM-GCC console target.") }
        shared.append("-pg")
        ld.append("-pg")
      } else {
        // macOS does not ship GNU gprof. Keep debug symbols in the native
        // executable and let Runner use the configured macOS profiler while it is running.
        // The report is presented in the same Debug pane as the Windows
        // gprof report, so the Profile action remains useful on both hosts.
        guard kind == 1 else {
          throw Problem("macOS profiling requires a console executable.")
        }
      }
    }
    if windows, let project {
      let iconValue = project.get("Icon").trim
      let hasVersion = project.get("IncludeVersionInfo") == "1"
      let hasManifest = project.get("SupportXPThemes") == "1"
      if !iconValue.isEmpty || hasVersion || hasManifest {
        var iconName: String?
        if !iconValue.isEmpty {
          let icon = try project.path(iconValue)
          guard FileManager.default.fileExists(atPath: icon.path) else {
            throw Problem("Project icon does not exist: \(iconValue)")
          }
          let staged = buildCache.appendingPathComponent("DevCppProjectIcon.ico")
          generatedCopies.append((icon, staged))
          iconName = staged.lastPathComponent
        }
        let manifestURL = buildCache.appendingPathComponent("DevCppProject.manifest")
        let manifestName = hasManifest ? manifestURL.lastPathComponent : nil
        if hasManifest {
          generatedFiles[manifestURL] = Data(
            WindowsResourceScript.manifest(name: target).utf8)
        }
        let version = hasVersion
          ? WindowsVersionResource(project: project, outputName: outputName, kind: kind) : nil
        let resource = buildCache.appendingPathComponent("DevCppProject_private.rc")
        let resourceObject = objectRoot.appendingPathComponent("project_resource.o")
        generatedFiles[resource] = Data(
          WindowsResourceScript.make(
            icon: iconName, version: version, manifest: manifestName,
            includeVersionHeader: hasVersion).utf8)
        var args = ["-I", buildCache.path]
        for path in try macros.expand(project.get("ResourceIncludes")).arguments(list: true) {
          args += ["-I", try project.path(path).path]
        }
        commands.append(
          Command("windres", args + ["-i", resource.path, "-O", "coff", "-o", resourceObject.path]))
        objects.append(resourceObject.path)
        plannedObjects.append(resourceObject)
      } else if !project.get("PrivateResource").trim.isEmpty {
        let privateResource = try project.path(project.get("PrivateResource"))
        if FileManager.default.fileExists(atPath: privateResource.path),
          let contents = try? String(contentsOf: privateResource, encoding: .utf8),
          !contents.contains("THIS FILE WILL BE OVERWRITTEN BY DEV-C++")
        {
          let resourceObject = objectRoot.appendingPathComponent("project_resource.o")
          var args = ["-I", privateResource.deletingLastPathComponent().path]
          for path in try macros.expand(project.get("ResourceIncludes")).arguments(list: true) {
            args += ["-I", try project.path(path).path]
          }
          commands.append(
            Command(
              "windres", args + ["-i", privateResource.path, "-O", "coff", "-o", resourceObject.path]))
          objects.append(resourceObject.path)
          plannedObjects.append(resourceObject)
        }
      }
    }
    shared += debug ? ["-g", "-O0", "-D__DEBUG__"] : ["-O2"]
    for (i, u) in sources.enumerated() where u.compile {
      if u.file.pathExtension.lowercased() == "rc" {
        guard windows else { throw Problem("Select TDM-GCC for Win32 .rc files.") }
        let obj = objectRoot.appendingPathComponent("unit\(i).o").path
        plannedObjects.append(URL(fileURLWithPath: obj))
        var args = ["-I", u.file.deletingLastPathComponent().path]
        if let p = project {
          for path in try macros.expand(p.get("ResourceIncludes")).arguments(list: true) {
            args += ["-I", try p.path(path).path]
          }
        }
        commands.append(Command("windres", args + ["-i", u.file.path, "-O", "coff", "-o", obj]))
        if u.link { objects.append(obj) }
        continue
      }
      guard ["c", "cc", "cpp", "cxx", "c++", "m", "mm"].contains(u.file.pathExtension.lowercased())
      else { throw Problem("Unsupported source: \(u.file.lastPathComponent)") }
      let obj = objectRoot.appendingPathComponent("unit\(i).o").path
      plannedObjects.append(URL(fileURLWithPath: obj))
      let language = ["m", "mm"].contains(u.file.pathExtension) ? [] : ["-x", u.cpp ? "c++" : "c"]
      var args = shared + language
      if u.cpp { args.append("-std=c++17") }
      args += try macros.expand(project?.get(u.cpp ? "CppCompiler" : "Compiler") ?? "", source: u.file).arguments()
      if u.overrideBuild, !u.buildCommand.trim.isEmpty {
        guard !windows else {
          throw Problem("Custom unit build commands require a Makefile for TDM-GCC builds.")
        }
        let recipeURL = buildCache.appendingPathComponent("unit\(i).mk")
        func makePath(_ value: String) -> String {
          value.replacingOccurrences(of: "$", with: "$$")
            .replacingOccurrences(of: "#", with: "\\#")
            .replacingOccurrences(of: " ", with: "\\ ")
        }
        func makeArgs(_ values: [String]) -> String {
          values.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }
            .joined(separator: " ")
        }
        let allObjects = (objects + (u.link ? [obj] : [])).map(makePath).joined(separator: " ")
        let cFlags = shared + ["-x", "c"]
          + (try macros.expand(project?.get("Compiler") ?? "", source: u.file).arguments())
        let recipe = """
        .PHONY: all
        CPP := '\(NativeTools.cppCompiler)'
        CC := '\(NativeTools.cCompiler)'
        BIN := \(makePath(output.path))
        OBJ := \(makePath(obj))
        INPUT := \(makePath(u.file.path))
        SOURCE := \(makePath(u.file.path))
        LINKOBJ := \(allObjects)
        LIBS := \(makeArgs(ld))
        CXXFLAGS := \(makeArgs(args))
        CFLAGS := \(makeArgs(cFlags))
        all:
        \(macros.expand(u.buildCommand, source: u.file).split(separator: "\n", omittingEmptySubsequences: false).map { "\t" + $0 }.joined(separator: "\n"))
        """
        unitMakefiles[recipeURL] = recipe
        commands.append(Command(NativeTools.make, ["-f", recipeURL.path]))
        if u.link { objects.append(obj) }
        continue
      }
      args += syntax ? ["-fsyntax-only", u.file.path] : ["-c", u.file.path, "-o", obj]
      commands.append(Command(u.cpp ? NativeTools.cppCompiler : NativeTools.cCompiler, args))
      if u.link { objects.append(obj) }
    }
    objectFiles = plannedObjects
    guard !commands.isEmpty else { throw Problem("No compilable sources") }
    if syntax { return }
    guard !objects.isEmpty else { throw Problem("No units enabled for linking") }
    if kind == 2 {
      commands.append(Command("/usr/bin/libtool", ["-static", "-o", output.path] + objects))
    } else {
      if kind == 0 { ld.append("-mwindows") }
      if kind == 3 { ld += ["-dynamiclib"] }
      commands.append(
        Command(
          NativeTools.linker.isEmpty
            ? (sources.contains(where: { $0.cpp }) ? NativeTools.cppCompiler : NativeTools.cCompiler)
            : NativeTools.linker,
          objects + ld + ["-o", output.path]))
    }
  }
  var makefile: String {
    let setup = Command("/bin/mkdir", ["-p", cache.path, objectRoot.path, output.deletingLastPathComponent().path])
    var result = ".PHONY: all\nall:\n"
      + ([setup] + commands).map {
        "\t" + $0.display.replacingOccurrences(of: "$", with: "$$") + "\n"
      }.joined()
    if !makeIncludes.isEmpty {
      result += makeIncludes.map { "include " + $0 + "\n" }.joined()
    }
    return result
  }
  func prepare(clean: Bool = false) throws {
    let fm = FileManager.default
    try fm.createDirectory(at: cache, withIntermediateDirectories: true)
    try fm.createDirectory(at: objectRoot, withIntermediateDirectories: true)
    try fm.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
    for (file, content) in unitMakefiles {
      try content.write(to: file, atomically: true, encoding: .utf8)
    }
    if clean {
      if fm.fileExists(atPath: output.path) {
        try fm.removeItem(at: output)
      }
      let outputLivesInCache =
        output.deletingLastPathComponent().standardizedFileURL.path
        == cache.standardizedFileURL.path
      for file in objectFiles where fm.fileExists(atPath: file.path) {
        try fm.removeItem(at: file)
      }
      for f in try fm.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil)
      where (outputLivesInCache && f.lastPathComponent == output.lastPathComponent)
        || f.lastPathComponent.range(of: #"^unit[0-9]+\.o$"#, options: .regularExpression) != nil
      {
        if try f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
          try fm.removeItem(at: f)
        }
      }
    }
    for (source, destination) in generatedCopies {
      if FileManager.default.fileExists(atPath: destination.path) {
        try FileManager.default.removeItem(at: destination)
      }
      try FileManager.default.copyItem(at: source, to: destination)
    }
    for (file, data) in generatedFiles {
      try data.write(to: file, options: .atomic)
    }
  }
  func debugger(_ stops: [URL: Set<Int>], batch: [String] = []) -> Command {
    if windows { return gdb(stops, batch: batch) }
    var args = ["--no-lldbinit"]
    if !batch.isEmpty { args += ["--batch"] }
    func quoted(_ text: String) -> String {
      "\""
        + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(
          of: "\"", with: "\\\"") + "\""
    }
    for (path, lines) in stops {
      for line in lines.sorted() {
        args += ["-o", "breakpoint set --file \(quoted(path.path)) --line \(line)"]
      }
    }
    if stops.values.allSatisfy({ $0.isEmpty }) { args += ["-o", "breakpoint set --name main"] }
    args += ["-o", "run"]
    for action in batch { args += ["-o", action] }
    return Command(NativeTools.debugger, args + ["--", output.path] + parameters)
  }
}
