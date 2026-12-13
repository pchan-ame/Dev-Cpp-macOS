// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import Darwin

/// Drain output before advancing the build queue; preserve UTF-8 split across reads.
final class Job {
  let process: Process, input = Pipe(), output = Pipe()
  private let ptyMaster: FileHandle?
  private var ptySlaves = [FileHandle]()
  private var ptyRows: UInt16
  private var ptyColumns: UInt16
  init(_ cmd: Command, root: URL, pty: Bool = false, rows: UInt16 = 24, columns: UInt16 = 80) {
    ptyRows = rows
    ptyColumns = columns
    process = cmd.process(in: root)
    var master: Int32 = -1
    var slave: Int32 = -1
    var size = winsize()
    size.ws_row = rows
    size.ws_col = columns
    if pty, openpty(&master, &slave, nil, nil, &size) == 0 {
      // Keep canonical input (so Return and Ctrl+D behave like a terminal),
      // but disable the slave's echo because the IDE displays submitted text.
      var term = termios()
      if tcgetattr(slave, &term) == 0 {
        term.c_lflag &= ~tcflag_t(ECHO)
        _ = tcsetattr(slave, TCSANOW, &term)
      }
      let inFD = dup(slave)
      let outFD = dup(slave)
      let errFD = dup(slave)
      close(slave)
      if inFD >= 0, outFD >= 0, errFD >= 0 {
        let inputHandle = FileHandle(fileDescriptor: inFD, closeOnDealloc: true)
        let outputHandle = FileHandle(fileDescriptor: outFD, closeOnDealloc: true)
        let errorHandle = FileHandle(fileDescriptor: errFD, closeOnDealloc: true)
        process.standardInput = inputHandle
        process.standardOutput = outputHandle
        process.standardError = errorHandle
        ptySlaves = [inputHandle, outputHandle, errorHandle]
        ptyMaster = FileHandle(fileDescriptor: master, closeOnDealloc: true)
      } else {
        if inFD >= 0 { close(inFD) }
        if outFD >= 0 { close(outFD) }
        if errFD >= 0 { close(errFD) }
        close(master)
        ptyMaster = nil
        process.standardInput = input
        process.standardOutput = output
        process.standardError = output
      }
    } else {
      ptyMaster = nil
      process.standardInput = input
      process.standardOutput = output
      process.standardError = output
      if slave >= 0 { close(slave) }
      if master >= 0 { close(master) }
    }
  }
  var usesPTY: Bool { ptyMaster != nil }
  var immediateInput: Bool {
    guard let ptyMaster, process.isRunning else { return false }
    var term = termios()
    return tcgetattr(ptyMaster.fileDescriptor, &term) == 0 && term.c_lflag & tcflag_t(ICANON) == 0
  }
  func start(_ read: @escaping (String) -> Void, done: @escaping (Int32) -> Void) throws {
    if usesPTY {
      var environment = process.environment ?? ProcessInfo.processInfo.environment
      environment["TERM"] = "xterm-256color"
      process.environment = environment
    }
    try process.run()
    // Process has duplicated the descriptors into the child. Keeping these
    // parent-side handles open would prevent the master from seeing EOF.
    for handle in ptySlaves { handle.closeFile() }
    ptySlaves.removeAll()
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      var pending = Data()
      var buffer = [UInt8](repeating: 0, count: 4096)
      let master = ptyMaster?.fileDescriptor
      while true {
        let bytes: Data
        if let master {
          // A short read can be the prompt for the next key. Never wait for
          // an entire 4 KiB block before forwarding it to the window.
          let count = Darwin.read(master, &buffer, 4096)
          if count < 0 && errno == EINTR { continue }
          bytes = Data(buffer.prefix(max(0, count)))
        } else {
          bytes = output.fileHandleForReading.availableData
        }
        pending.append(bytes)
        var end = pending.endIndex
        if !bytes.isEmpty, let start = pending.lastIndex(where: { $0 & 0xc0 != 0x80 }) {
          let count = pending[start].leadingZeroBitCount  // ASCII bytes require no buffering.
          if count == 0 {
            let width = (~pending[start]).leadingZeroBitCount
            if width <= 4 && end - start < width { end = start }
          }
        }
        let s = String(decoding: pending[..<end], as: UTF8.self)
        pending.removeSubrange(..<end)
        if !s.isEmpty { DispatchQueue.main.async { read(s) } }
        if bytes.isEmpty { break }
      }
      process.waitUntilExit()
      DispatchQueue.main.async {
        self.ptyMaster?.closeFile()
        done(self.process.terminationStatus)
      }
    }
  }
  func write(_ s: String) {
    if let ptyMaster {
      try? ptyMaster.write(contentsOf: Data(s.utf8))
    } else {
      try? input.fileHandleForWriting.write(contentsOf: Data(s.utf8))
    }
  }
  func eof() {
    if let ptyMaster {
      // In canonical mode this is the terminal's EOF key (Ctrl+D).
      try? ptyMaster.write(contentsOf: Data([4]))
    } else {
      try? input.fileHandleForWriting.close()
    }
  }
  func resize(rows: UInt16, columns: UInt16) {
    guard let ptyMaster, rows > 0, columns > 0,
      rows != ptyRows || columns != ptyColumns
    else { return }
    ptyRows = rows
    ptyColumns = columns
    var size = winsize()
    size.ws_row = rows
    size.ws_col = columns
    _ = ioctl(ptyMaster.fileDescriptor, TIOCSWINSZ, &size)
    if process.isRunning { _ = kill(process.processIdentifier, SIGWINCH) }
  }
  func stop() {
    eof()
    if process.isRunning {
      process.terminate()
      DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        ptyMaster?.closeFile()
      }
    }
  }
}

extension IDE {
  func execute(
    _ cmd: Command, dir: URL, key: String,
    finished: @escaping (Int32, TimeInterval) -> Void
  ) throws {
    guard runner == nil else { throw Problem("Stop the current task first (F6).") }
    // LLDB/GDB use a machine-readable line protocol on stdin/stdout.  Keep
    // their channels as pipes; program and shell consoles get a real PTY.
    let size = terminalDimensions()
    let job = Job(cmd, root: dir, pty: key == "Console", rows: size.rows, columns: size.columns)
    if job.usesPTY {
      consoleTerminal.resize(rows: Int(size.rows), columns: Int(size.columns))
      consoleTerminal.reply = { [weak job] response in
        if job?.immediateInput == true { job?.write(response) }
      }
    }
    let startedAt = ProcessInfo.processInfo.systemUptime
    try job.start(
      { [weak self] s in
        guard let self else { return }
        self.append(s, key, fromPTY: self.runner?.usesPTY == true)
        if self.testing && key == "Console" { self.testConsoleOutput() }
        if self.testing && key == "Debug" { self.testDebugger() }
        if key == "Compile Log" { self.append(s, "Compiler") }
        if key == "Debug", s.contains("stop reason") || s.contains("Breakpoint ") {
          for name in self.watches
          where name.range(of: #"^[a-zA-Z_]\w*$"#, options: .regularExpression) != nil {
            self.runner?.write(
              (self.lastBuild?.windows == true ? "print " : "frame variable ") + name + "\n")
          }
          for entry in s.components(separatedBy: "\n") where entry.contains(" at ") {
            self.navigate(entry)
            break
          }
        }
      },
      done: { [weak self] status in
        guard let self else { return }
        if key == "Console" {
          self.consoleTerminal.reply = nil
          self.consoleTerminal.finish()
          if self.channel == key { self.output.display(self.consoleTerminal) }
        }
        self.runner = nil
        self.refresh(false)
        finished(status, ProcessInfo.processInfo.systemUptime - startedAt)
      })
    runner = job
    refresh(false)
  }
  func navigate(_ row: String) {
    let regex = try! NSRegularExpression(pattern: #"^(.+?):(\d+)(?::(\d+))?(?::|\s|$)"#)
    let s = (row.components(separatedBy: " at ").last ?? row).trim
    guard let m = regex.firstMatch(in: s, range: s.full) else { return }
    let path = s.ns.substring(with: m.range(at: 1))
    let n = Int(s.ns.substring(with: m.range(at: 2))) ?? 1
    let col =
      m.range(at: 3).location == NSNotFound ? 1 : Int(s.ns.substring(with: m.range(at: 3))) ?? 1
    let file =
      tabs.first { $0.url?.lastPathComponent == path }?.url
      ?? URL(fileURLWithPath: path, relativeTo: lastBuild?.root)
    if FileManager.default.fileExists(atPath: file.path) {
      attempt {
        try open(file)
        selected?.goto(n, column: col)
      }
    }
  }
  @objc func sendInput() {
    guard let runner else { return }
    let s = input.stringValue + "\n"
    input.stringValue = ""
    append(s, channel)
    runner.write(s)
  }
  func debugCommand(_ command: String) throws {
    guard debugMode, let runner else { throw Problem("Start debugging with F5.") }
    let text =
      lastBuild?.windows == true
      ? command.replacingOccurrences(of: "frame variable ", with: "print ") : command
    switchChannel("Debug")
    append(text + "\n", "Debug")
    runner.write(text + "\n")
  }
  func launch(_ b: Build, debug: Bool) throws {
    guard b.kind == 1 || b.kind == 0 else { throw Problem("Library built: \(b.output.path)") }
    guard FileManager.default.fileExists(atPath: b.output.path) else {
      throw Problem("Compile first (F9).")
    }
    let key = debug ? "Debug" : "Console"
    if key == "Console" { resetConsole() } else { logs[key] = "" }
    switchChannel(key)
    var stops = [URL: Set<Int>]()
    for t in tabs { if let file = t.url { stops[file] = t.stops } }
    if debug {
      sidebar = "Debug"
      refreshSide()
    }
    let program =
      b.windows
      ? Build.wine(Build.windowsPath(b.output.path), b.parameters)
      : Command(b.output.path, b.parameters)
    try execute(debug ? b.debugger(stops) : program, dir: b.root, key: key) { status, elapsed in
      self.debugMode = false
      if debug {
        self.append("\nProcess exited with code \(status)\n", key)
      } else {
        self.append(ConsoleRunSummary.text(elapsed: elapsed, returnValue: status), "Console")
      }
      if self.testing { self.smokeDone(status) }
    }
    debugMode = debug
    if !debug && EditorPreferences.bool("minimizeOnRun", default: false, in: defaults) {
      window.miniaturize(nil)
    }
    window.makeFirstResponder(input)

  }
  // An untitled tab needs a destination only when it is itself the build target.
  private func saveBuildInputs(for target: DevProject?) throws -> URL? {
    guard let target else {
      guard let tab = selected else { throw Problem("Open a file or project.") }
      if tab.dirty || tab.url == nil {
        guard try save(tab) else { return nil }
      }
      return tab.url
    }
    let members = Set(try target.units.map { $0.file.standardizedFileURL.path })
    for tab in tabs where tab.dirty {
      guard let path = tab.url?.standardizedFileURL.path, members.contains(path) else { continue }
      guard try save(tab) else { return nil }
    }
    if let file = selected?.url, members.contains(file.standardizedFileURL.path) { return file }
    return target.url
  }

  func build(_ action: String) throws {
    if action == "Debug" && debugMode {
      try debugCommand("continue")
      return
    }
    guard runner == nil else { throw Problem("Stop the current task first (F6).") }
    let target = action == "SyntaxCheckFile" ? nil : project
    guard let file = try saveBuildInputs(for: target) else { return }
    let windows = compiler.indexOfSelectedItem >= 2

    var b = try Build(
      file: file, project: target,
      debug: action == "Debug" || compiler.indexOfSelectedItem % 2 == 0,
      syntax: action.hasPrefix("SyntaxCheck"), flags: defaults.string(forKey: "flags") ?? "",
      windows: windows, profile: action == "Profile")
    if let args = runArguments { b.parameters = try args.arguments() }
    lastBuild = b
    if action == "DeleteProfile" {
      if FileManager.default.fileExists(atPath: b.profileData.path) {
        try FileManager.default.removeItem(at: b.profileData)
      }
      if FileManager.default.fileExists(atPath: b.sampleData.path) {
        try FileManager.default.removeItem(at: b.sampleData)
      }
      logs["Debug"] = ""
      switchChannel("Debug")
      return
    }
    if action == "Run" {
      try launch(b, debug: false)
      return
    }
    if action == "ProjectMakeFile" {
      if let custom = b.customMakefile {
        try open(custom)
      } else if let dest = pick("Makefile.macos") {
        // Per-unit override commands are emitted as small recipe files under
        // the safe build cache; create them before exposing the generated file.
        try b.prepare()
        try b.makefile.write(to: dest, atomically: true, encoding: .utf8)
        try open(dest)
      }
      return
    }
    try b.prepare(clean: action == "Clean" || action == "Rebuild")
    logs["Compiler"] = ""
    logs["Compile Log"] = ""
    switchChannel("Compiler")
    if action == "Clean" {
      append("Cleaned \(b.cache.path)\n", "Compiler")
      return
    }
    for warning in b.warnings { append(warning + "\n", "Compiler") }
    compile(b, action, 0)
  }
  func compile(_ b: Build, _ action: String, _ index: Int) {
    attempt {
      if index == b.commands.count {
        append(
          action.hasPrefix("SyntaxCheck") ? "Syntax OK\n" : "Build succeeded: \(b.output.path)\n",
          "Compiler")
        if action == "Profile" {
          try profile(b)
          return
        }
        if ["CompRun", "Debug"].contains(action) { try launch(b, debug: action == "Debug") }
        return
      }
      let cmd = b.commands[index]
      let label = b.windows ? cmd.args.dropFirst(8).joined(separator: " ") : cmd.display
      let display =
        defaults.bool(forKey: "shortPaths")
        ? label.replacingOccurrences(of: b.root.path + "/", with: "") : label
      append(display + "\n", "Compile Log")
      let resource = cmd.args.contains(where: { $0.hasSuffix("windres.exe") })
      if resource { append(label + "\n", "Resources") }
      try execute(cmd, dir: b.root, key: "Compile Log") { status, _ in
        if resource { self.append("windres exit: \(status)\n", "Resources") }
        if status == 0 {
          self.compile(b, action, index + 1)
        } else {
          self.append("Build failed (\(status))\n", "Compiler")
          self.switchChannel("Compiler")
          if self.testing {
            print(self.logs["Compiler"] ?? "")
            exit(1)
          }
        }
      }
    }
  }
  func profile(_ b: Build) throws {
    if !b.windows {
      guard b.kind == 1 else { throw Problem("macOS profiling requires a console executable.") }
      let report = b.sampleData
      if FileManager.default.fileExists(atPath: report.path) {
        try FileManager.default.removeItem(at: report)
      }
      resetConsole()
      switchChannel("Console")
      let program = Command(b.output.path, b.parameters)
      try execute(program, dir: b.root, key: "Console") { status, _ in
        self.sampleProcess?.terminate()
        self.sampleProcess = nil
        self.debugMode = false
        self.append("\nProcess exited with code \(status)\n", "Console")
        if let text = try? String(contentsOf: report, encoding: .utf8), !text.trim.isEmpty {
          self.logs["Debug"] = text
          self.switchChannel("Debug")
        } else {
          self.logs["Debug"] =
            "No sample report was produced. Keep the program running longer and try Profile again.\n"
          self.switchChannel("Debug")
        }
        if self.testing { self.smokeDone(status) }
      }
      // Give the child a moment to publish its PID after Process.run(). A
      // short-lived program may finish before sampling begins, which is
      // reported clearly in the Debug pane instead of being mistaken for a
      // successful profile.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
        guard let self, let job = self.runner, job.process.isRunning else { return }
        let sampler = Process()
        sampler.executableURL = URL(fileURLWithPath: NativeTools.profiler)
        sampler.currentDirectoryURL = b.root
        sampler.arguments = [
          String(job.process.processIdentifier), "5", "1", "-mayDie", "-fullPaths", "-file",
          report.path,
        ]
        do {
          try sampler.run()
          self.sampleProcess = sampler
          DispatchQueue.global(qos: .utility).async {
            sampler.waitUntilExit()
            DispatchQueue.main.async {
              if self.sampleProcess === sampler { self.sampleProcess = nil }
              if sampler.terminationStatus == 0,
                let text = try? String(contentsOf: report, encoding: .utf8), !text.trim.isEmpty
              {
                self.logs["Debug"] = text
                if self.channel == "Debug" { self.output.string = text }
              }
              // A profile session is a bounded sampling run. Stop the target
              // after the report is written so Profile returns to the IDE and
              // does not leave an otherwise non-terminating console process
              // attached to the workspace.
              if sampler.terminationStatus == 0 { self.runner?.stop() }
            }
          }
        } catch {
          self.logs["Debug"] =
            "Unable to start \(NativeTools.profiler): \(error.localizedDescription)\n"
          self.switchChannel("Debug")
        }
      }
      window.makeFirstResponder(input)
      return
    }
    if FileManager.default.fileExists(atPath: b.profileData.path) {
      try FileManager.default.removeItem(at: b.profileData)
    }
    resetConsole()
    switchChannel("Console")
    try execute(
      Build.wine(Build.windowsPath(b.output.path), b.parameters), dir: b.cache, key: "Console"
    ) { status, _ in
      self.attempt {
        guard status == 0 else { throw Problem("Profiling target failed: \(status)") }
        self.logs["Debug"] = ""
        self.switchChannel("Debug")
        try self.execute(b.gprof, dir: b.cache, key: "Debug") { status, _ in
          self.append("\nGPROF: \(status)\n", "Debug")
        }
      }
    }
    window.makeFirstResponder(input)
  }
  func external(_ key: String) throws {
    guard try saveAll() else { return }
    let root =
      project?.root ?? selected?.url?.deletingLastPathComponent()
      ?? FileManager.default.homeDirectoryForCurrentUser
    var cmd: Command
    if key == "Make" {
      let p = NSOpenPanel()
      p.directoryURL = root
      guard p.runModal() == .OK, let path = p.url else { return }
      cmd = Command(
        NativeTools.make, ["-C", path.deletingLastPathComponent().path, "-f", path.path])
    } else if key == "FormatCurrentFile" {
      guard let t = selected else { return }
      guard
        let path = ["/opt/homebrew/bin/astyle", "/usr/local/bin/astyle"].first(
          where: FileManager.default.isExecutableFile(atPath:))
      else { throw Problem("Install Artistic Style: brew install astyle") }
      let temp = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString + ".cpp")
      defer { try? FileManager.default.removeItem(at: temp) }
      try t.text.string.write(to: temp, atomically: true, encoding: .utf8)
      let args = try (defaults.string(forKey: "style") ?? "--style=java").arguments()
      let p = Command(path, args + ["--suffix=none", temp.path]).process(in: root)
      try p.run()
      p.waitUntilExit()
      guard p.terminationStatus == 0 else { throw Problem("AStyle failed. Check format options.") }
      t.text.insertText(
        try String(contentsOf: temp, encoding: .utf8), replacementRange: t.text.string.full)
      return
    } else {
      cmd = Command("/bin/zsh", ["-i"])
    }
    resetConsole()
    switchChannel("Console")
    try execute(cmd, dir: root, key: "Console") { status, _ in
      self.append("\nExit: \(status)\n", "Console")
    }
    window.makeFirstResponder(input)
  }
}
