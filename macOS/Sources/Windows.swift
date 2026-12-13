// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

extension Build {
  static var windowsBase: URL {
    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/DevCpp63")
  }
  static var windowsInstalled: Bool {
    let fm = FileManager.default
    return fm.fileExists(
      atPath: windowsBase.appendingPathComponent("Windows/TDM-GCC-64/bin/g++.exe").path)
      && fm.isExecutableFile(
        atPath: windowsBase.appendingPathComponent(
          "Wine Stable.app/Contents/Resources/wine/bin/wine"
        ).path)
  }
  static func windowsPath(_ p: String) -> String {
    "Z:" + p.replacingOccurrences(of: "/", with: "\\")
  }
  static func wine(_ tool: String, _ args: [String]) -> Command {
    let bin = windowsBase.appendingPathComponent("Wine Stable.app/Contents/Resources/wine/bin/wine")
      .path
    return Command(
      "/usr/bin/env",
      [
        "WINEPREFIX=\(windowsBase.path)/Prefix", "WINEDEBUG=-all", "MVK_CONFIG_LOG_LEVEL=0", bin,
        tool,
      ] + args)
  }
  static func windowsCommand(_ cmd: Command) -> Command {
    let tdm = "C:\\DevCpp\\TDM-GCC-64\\bin\\"
    let driver =
      [
        "windres": "windres.exe", "gprof": "gprof.exe", "gdb": "gdb64.exe",
        "/usr/bin/libtool": "ar.exe", "mingw32-make": "mingw32-make.exe",
      ][cmd.tool] ?? (cmd.tool.hasSuffix("++") ? "g++.exe" : "gcc.exe")
    var args = cmd.args.map { $0 == "-dynamiclib" ? "-shared" : $0 }
    if driver == "ar.exe" { args = ["rcs"] + Array(args.dropFirst(2)) }
    // GCC 9.2 uses ANSI argv. Resolve existing input and output directories via
    // Wine's 8.3 names. User filenames are positional arguments, never script text.
    let script = #"""
      set -eu
      wine=$1
      tool=$2
      shift 2
      converted=()
      for path in "$@"; do
          if [[ $path == /* ]]; then
              tail=''
              if [[ ! -e $path ]]; then
                  tail="\\${path##*/}"
                  path=${path%/*}
              fi
              short=$("${wine}path" -s "Z:${path//\//\\}")
              path="${short%$'\r'}$tail"
          fi
          converted+=("$path")
      done
      exec "$wine" "$tool" "${converted[@]}"
      """#.components(separatedBy: "\n").map { line -> String in
        let code = line.trim
        return code + (code.hasSuffix("; do") || code.hasSuffix("; then") ? " " : "; ")
      }.joined()
    let w = wine(tdm + driver, args)
    return Command(
      w.tool,
      Array(w.args.prefix(3)) + ["/bin/bash", "-c", script, "devcpp-tdm"]
        + Array(w.args.dropFirst(3)))
  }
  func gdb(_ stops: [URL: Set<Int>], batch: [String]) -> Command {
    var args = ["-nx", "-q", "-ex", "set pagination off"]
    if !batch.isEmpty { args.append("--batch") }
    for (path, lines) in stops {
      for n in lines.sorted() { args += ["-ex", "break \(path.lastPathComponent):\(n)"] }
    }
    if stops.values.allSatisfy({ $0.isEmpty }) { args += ["-ex", "break main"] }
    args += ["-ex", "run"]
    for action in batch { args += ["-ex", action] }
    return Self.windowsCommand(Command("gdb", args + ["--args", output.path] + parameters))
  }
  var profileData: URL { cache.appendingPathComponent("gmon.out") }
  var sampleData: URL { cache.appendingPathComponent("sample.txt") }
  var gprof: Command { Self.windowsCommand(Command("gprof", [output.path, profileData.path])) }
}
