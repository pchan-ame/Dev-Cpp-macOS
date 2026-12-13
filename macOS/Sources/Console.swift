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
    resetConsole(
      (key == "CMD" ? "CMD" : key == "PowerShell" ? "PowerShell" : cmd.display) + "\n")
    switchChannel("Console")
    try execute(cmd, dir: root, key: "Console") { status, _ in
      self.append("\nExit: \(status)\n", "Console")
    }
    window.makeFirstResponder(input)
  }
}

extension IDE {
  // Leave ordinary scanf/cin programs in line-edit mode. Raw and cbreak
  // clients need the actual key sequence, with no local echo or extra LF.
  func routeConsoleKey(_ event: NSEvent) -> Bool {
    guard channel == "Console", !bottomHidden,
      input.currentEditor() != nil || window.firstResponder === output,
      !event.modifierFlags.contains(.command),
      let runner, runner.immediateInput,
      let chars = event.charactersIgnoringModifiers, let scalar = chars.unicodeScalars.first
    else { return false }
    let escape = "\u{1b}"
    let prefix = escape + (consoleTerminal.applicationCursor ? "O" : "[")
    let bytes: String
    switch scalar.value {
    case 0xf700...0xf703:
      bytes = prefix + ["A", "B", "D", "C"][Int(scalar.value - 0xf700)]
    case 0xf729: bytes = prefix + "H"
    case 0xf72b: bytes = prefix + "F"
    case 0xf72c: bytes = escape + "[5~"
    case 0xf72d: bytes = escape + "[6~"
    case 0xf727: bytes = escape + "[2~"
    case 0xf728: bytes = escape + "[3~"
    case 0xf704...0xf707: bytes = escape + "O" + ["P", "Q", "R", "S"][Int(scalar.value - 0xf704)]
    case 0xf708...0xf70f:
      if scalar.value == 0xf709 { return false }  // Keep F6 available to stop a job.
      let code = [15, 17, 18, 19, 20, 21, 23, 24][Int(scalar.value - 0xf708)]
      bytes = escape + "[\(code)~"
    case 0xf700...0xf8ff: return false
    case 0x19: bytes = escape + "[Z"
    case 0x03, 0x0d: bytes = "\r"
    default:
      if event.modifierFlags.contains(.control), scalar.isASCII {
        bytes = String(UnicodeScalar(scalar.value & 31)!)
      } else {
        guard let text = event.characters, !text.isEmpty else { return false }
        bytes = text
      }
    }
    runner.write(bytes)
    return true
  }
}
