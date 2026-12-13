// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

struct IncludeReference: Equatable {
  let path: String
  let quoted: Bool

  static func at(_ source: String, utf16Offset: Int) -> IncludeReference? {
    let pattern = #"(?m)^[\t ]*#[\t ]*include[\t ]*([<"])([^>"\r\n]+)[>"]"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    for match in regex.matches(in: source, range: source.full) {
      let pathRange = match.range(at: 2)
      guard utf16Offset >= pathRange.location, utf16Offset < NSMaxRange(pathRange) else { continue }
      let marker = source.ns.substring(with: match.range(at: 1))
      return IncludeReference(
        path: source.ns.substring(with: pathRange).trimmingCharacters(in: .whitespaces),
        quoted: marker == "\"")
    }
    return nil
  }
}

enum HeaderNavigation {
  private static let lock = NSLock()
  private static var cachedSearchPaths = [String: [URL]]()
  private static var cachedFrameworkPaths = [String: [URL]]()

  static func resolve(
    _ include: IncludeReference, source: URL, project: DevProject?, compiler: String,
    windows: Bool, extraFlags: String = ""
  ) -> URL? {
    guard !include.path.isEmpty, !include.path.hasPrefix("/") else { return nil }
    let fm = FileManager.default
    var directories = [URL]()
    var frameworkDirectories = [URL]()
    func add(_ path: String, base: URL, framework: Bool = false) {
      guard !path.isEmpty else { return }
      let url = URL(fileURLWithPath: path, relativeTo: base).standardizedFileURL
      if framework { frameworkDirectories.append(url) } else { directories.append(url) }
    }

    if include.quoted { add(".", base: source.deletingLastPathComponent()) }
    if let project {
      for path in (try? project.get("Includes").arguments(list: true)) ?? [] {
        if let url = try? project.path(path) { directories.append(url) }
      }
      let flags = [project.get("Compiler"), project.get("CppCompiler"), extraFlags]
      for text in flags {
        guard let args = try? text.arguments() else { continue }
        var index = 0
        while index < args.count {
          let argument = args[index]
          if ["-I", "-isystem", "-iquote", "-idirafter", "-F"].contains(argument),
            args.indices.contains(index + 1)
          {
            add(args[index + 1], base: project.root, framework: argument == "-F")
            index += 2
          } else if argument.hasPrefix("-I"), argument.count > 2 {
            add(String(argument.dropFirst(2)), base: project.root)
            index += 1
          } else if argument.hasPrefix("-F"), argument.count > 2 {
            add(String(argument.dropFirst(2)), base: project.root, framework: true)
            index += 1
          } else {
            index += 1
          }
        }
      }
    }

    if windows {
      let root = Build.windowsBase.appendingPathComponent("Windows/TDM-GCC-64")
      let gcc = root.appendingPathComponent(
        "lib/gcc/x86_64-w64-mingw32/9.2.0", isDirectory: true)
      directories += [
        gcc.appendingPathComponent("include/c++"),
        gcc.appendingPathComponent("include/c++/x86_64-w64-mingw32"),
        gcc.appendingPathComponent("include/c++/backward"),
        gcc.appendingPathComponent("include"),
        gcc.appendingPathComponent("include-fixed"),
        root.appendingPathComponent("x86_64-w64-mingw32/include"),
        root.appendingPathComponent("include"),
      ]
    } else {
      directories += compilerSearchPaths(compiler)
      frameworkDirectories += compilerFrameworkPaths(compiler)
    }

    var candidates = [URL]()
    if include.quoted { candidates.append(source.deletingLastPathComponent().appendingPathComponent(include.path)) }
    candidates += directories.map { $0.appendingPathComponent(include.path) }
    let parts = include.path.split(separator: "/")
    if parts.count > 1, !parts[0].hasSuffix(".framework") {
      let framework = String(parts[0])
      let rest = parts.dropFirst().joined(separator: "/")
      for directory in frameworkDirectories {
        candidates.append(
          directory.appendingPathComponent("\(framework).framework/Headers/\(rest)"))
        candidates.append(
          directory.appendingPathComponent("\(framework).framework/PrivateHeaders/\(rest)"))
      }
    }
    return candidates.first { fm.fileExists(atPath: $0.path) }
  }

  static func compilerSearchPaths(_ compiler: String) -> [URL] {
    lock.lock()
    if let cached = cachedSearchPaths[compiler] {
      lock.unlock()
      return cached
    }
    lock.unlock()

    let process = Process()
    process.executableURL = URL(fileURLWithPath: compiler)
    process.arguments = ["-E", "-x", "c++", "-", "-v"]
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    let error = Pipe()
    process.standardError = error
    var paths = [URL]()
    var frameworks = [URL]()
    do {
      try process.run()
      let text = String(decoding: error.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
      process.waitUntilExit()
      var inside = false
      for raw in text.components(separatedBy: .newlines) {
        let line = raw.trim
        if line.contains("search starts here:") {
          inside = true
        } else if line == "End of search list." {
          inside = false
        } else if inside {
          let isFramework = line.hasSuffix(" (framework directory)")
          let directory = line.replacingOccurrences(of: " (framework directory)", with: "")
          if FileManager.default.fileExists(atPath: directory) {
            let url = URL(fileURLWithPath: directory, isDirectory: true)
            if isFramework { frameworks.append(url) } else { paths.append(url) }
          }
        }
      }
    } catch {}

    lock.lock()
    cachedSearchPaths[compiler] = paths
    cachedFrameworkPaths[compiler] = frameworks
    lock.unlock()
    return paths
  }

  private static func compilerFrameworkPaths(_ compiler: String) -> [URL] {
    _ = compilerSearchPaths(compiler)
    lock.lock()
    defer { lock.unlock() }
    return cachedFrameworkPaths[compiler] ?? []
  }
}
