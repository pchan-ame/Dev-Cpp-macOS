// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func console(_ key: String) throws {
    let root =
      project?.root ?? selected?.url?.deletingLastPathComponent()
      ?? FileManager.default.homeDirectoryForCurrentUser
    let ids = ["Generic1CMD", "Generic2CMD", "Generic3CMD"]
    let generic = defaults.dictionary(forKey: "customConsole") as? [String: String] ?? [:]
    func locate(_ name: String) throws -> String {
      let paths = [
        Build.windowsBase.appendingPathComponent("PowerShell/" + name).path,
        "/usr/local/bin/" + name, "/opt/homebrew/bin/" + name, "/usr/bin/" + name, "/bin/" + name,
      ]
      guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
        throw Problem("Install " + name + " first.")
      }
      return path
    }
    let cmd: Command
    switch key {
    case "CMD":
      guard Build.windowsInstalled else {
        throw Problem("Install the optional Windows toolchain first.")
      }
      cmd = Build.wine("cmd.exe", ["/d", "/q"])
    case "PowerShell": cmd = Command(try locate("pwsh"), ["-NoProfile", "-Command", "-"])
    case "CVS":
      guard let args = prompt("cvs · " + root.path, "status") else { return }
      cmd = Command(try locate("cvs"), try args.arguments())
    case "GenericSet":
      guard let index = choose("Console", ids.map { local($0, ui.actions[$0]?.name) }) else {
        return
      }
      let id = ids[index]
      if let line = prompt("Executable and arguments", generic[id] ?? "/bin/zsh -i") {
        var settings = generic
        settings[id] = line
        defaults.set(settings, forKey: "customConsole")
      }
      return
    default:
      guard let line = generic[key], !line.isEmpty else {
        try console("GenericSet")
        return
      }
      let args = try line.arguments()
      guard let path = args.first else { return }
      cmd = Command(path.hasPrefix("/") ? path : try locate(path), Array(args.dropFirst()))
    }
    guard runner == nil else { throw Problem("Stop the current task first (F6).") }
    logs["Console"] =
      (key == "CMD" ? "CMD" : key == "PowerShell" ? "PowerShell" : cmd.display) + "\n"
    switchChannel("Console")
    try execute(cmd, dir: root, key: "Console") { self.append("\nExit: \($0)\n", "Console") }
    window.makeFirstResponder(input)
  }
}
