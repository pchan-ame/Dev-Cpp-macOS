// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  /// Configure the native tools used by the macOS build, debug, completion,
  /// makefile and profiling commands. Windows/TDM-GCC paths remain managed by
  /// the optional compatibility installation.
  func compilerOptions() {
    let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 620, height: 390))
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 8
    stack.translatesAutoresizingMaskIntoConstraints = false
    accessory.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: accessory.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: accessory.trailingAnchor),
      stack.topAnchor.constraint(equalTo: accessory.topAnchor),
    ])

    func row(_ title: String, _ key: String, _ fallback: String) -> NSTextField {
      let label = NSTextField(labelWithString: local(title, title))
      label.widthAnchor.constraint(equalToConstant: 175).isActive = true
      let field = NSTextField(string: NativeTools.value(key, fallback))
      field.widthAnchor.constraint(equalToConstant: 425).isActive = true
      let line = NSStackView(views: [label, field])
      line.orientation = .horizontal
      line.alignment = .centerY
      line.spacing = 12
      stack.addArrangedSubview(line)
      return field
    }

    let c = row("C compiler", "nativeCCompiler", "/usr/bin/clang")
    let cpp = row("C++ compiler", "nativeCppCompiler", "/usr/bin/clang++")
    let linker = row("Linker (optional)", "nativeLinker", "")
    let make = row("Make", "nativeMake", "/usr/bin/make")
    let debugger = row("Debugger", "nativeDebugger", "/usr/bin/lldb")
    let profiler = row("Profiler", "nativeProfiler", "/usr/bin/sample")
    let clangd = row("Language server", "nativeClangd", "/usr/bin/clangd")
    let flags = row("Additional compiler flags", "flags", "")

    let note = NSTextField(
      labelWithString: local(
        "Use absolute executable paths. Leave Linker empty to select the C or C++ compiler automatically.",
        "Use absolute executable paths. Leave Linker empty to select the C or C++ compiler automatically."))
    note.textColor = .secondaryLabelColor
    note.lineBreakMode = .byWordWrapping
    note.maximumNumberOfLines = 2
    note.widthAnchor.constraint(equalToConstant: 610).isActive = true
    stack.addArrangedSubview(note)

    let alert = NSAlert()
    alert.messageText = local("CompOptions", "Compiler Options")
    alert.informativeText = local(
      "These settings apply to native macOS projects.",
      "These settings apply to native macOS projects.")
    alert.accessoryView = accessory
    alert.addButton(withTitle: local("OK", "OK"))
    alert.addButton(withTitle: local("Cancel", "Cancel"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }

    let values = [
      ("C compiler", "nativeCCompiler", c.stringValue),
      ("C++ compiler", "nativeCppCompiler", cpp.stringValue),
      ("Make", "nativeMake", make.stringValue),
      ("Debugger", "nativeDebugger", debugger.stringValue),
      ("Profiler", "nativeProfiler", profiler.stringValue),
      ("Language server", "nativeClangd", clangd.stringValue),
    ]
    for (title, _, value) in values {
      guard value.trim.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: value.trim)
      else {
        attempt { throw Problem("\(title) must be an executable absolute path.") }
        return
      }
    }
    if !linker.stringValue.trim.isEmpty {
      guard linker.stringValue.trim.hasPrefix("/"),
        FileManager.default.isExecutableFile(atPath: linker.stringValue.trim)
      else {
        attempt { throw Problem("Linker must be an executable absolute path.") }
        return
      }
    }
    defaults.set(c.stringValue.trim, forKey: "nativeCCompiler")
    defaults.set(cpp.stringValue.trim, forKey: "nativeCppCompiler")
    defaults.set(linker.stringValue.trim, forKey: "nativeLinker")
    defaults.set(make.stringValue.trim, forKey: "nativeMake")
    defaults.set(debugger.stringValue.trim, forKey: "nativeDebugger")
    defaults.set(profiler.stringValue.trim, forKey: "nativeProfiler")
    defaults.set(clangd.stringValue.trim, forKey: "nativeClangd")
    defaults.set(flags.stringValue, forKey: "flags")
  }
}
