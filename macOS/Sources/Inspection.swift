// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func inspectHeaders() throws {
    guard let t = selected, try saveAll(), let file = t.url else { return }
    let root = project?.root ?? file.deletingLastPathComponent()
    let plan = try Build(file: file, project: project, syntax: true)
    guard
      let compile = plan.commands.first(where: { $0.args.contains(file.path) })
        ?? plan.commands.first
    else { return }
    let cmd = Command(
      compile.tool, compile.args.filter { $0 != "-fsyntax-only" } + ["-M", "-MT", "devcpp"])
    var dependencies = ""
    let job = Job(cmd, root: root)
    try job.start({ dependencies += $0 }) { status in
      guard status == 0 else {
        self.logs["Compiler"] = dependencies
        self.switchChannel("Compiler")
        return
      }
      let paths = dependencies.replacingOccurrences(of: "\\\n", with: " ").replacingOccurrences(
        of: "\\ ", with: "\u{1f}"
      ).split(whereSeparator: { $0.isWhitespace && $0 != "\u{1f}" })
      self.symbols.headers = paths.dropFirst(2).map {
        URL(fileURLWithPath: $0.replacingOccurrences(of: "\u{1f}", with: " "), relativeTo: root)
          .absoluteURL
      }
      self.symbols.mode = "BrowserViewIncludes"
      self.refreshSide()
    }
    headerJob = job
  }
  func showProjectSource() throws {
    guard var p = project else { throw Problem("Open a project first") }
    let a = NSAlert()
    a.messageText = p.url.lastPathComponent
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 530, height: 375))
    let editor = CodeView(frame: scroll.bounds)
    editor.string = p.document.value
    editor.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
    editor.isRichText = false
    editor.isAutomaticQuoteSubstitutionEnabled = false
    editor.isVerticallyResizable = true
    scroll.documentView = editor
    scroll.hasVerticalScroller = true
    a.accessoryView = scroll
    a.addButton(withTitle: local("Save"))
    a.addButton(withTitle: "Cancel")
    if a.runModal() == .alertFirstButtonReturn {
      p.document.value = editor.string
      guard let count = Int(p.get("UnitCount")), (0...10000).contains(count) else {
        throw Problem("Invalid UnitCount")
      }
      _ = try p.units
      try p.save()
      project = p
      refresh(true)
    }
  }
  func attach() throws {
    guard runner == nil, let value = prompt("LLDB · PID"), let pid = Int32(value), pid > 1,
      pid != getpid()
    else { return }
    let dir = project?.root ?? FileManager.default.homeDirectoryForCurrentUser
    let cmd = Command(NativeTools.debugger, ["--no-lldbinit", "--attach-pid", String(pid)])
    lastBuild = nil
    logs["Debug"] = ""
    switchChannel("Debug")
    try execute(cmd, dir: dir, key: "Debug") { status, _ in
      self.debugMode = false
      self.append("LLDB: \(status)\n", "Debug")
    }
    debugMode = true
    window.makeFirstResponder(input)
  }
}
