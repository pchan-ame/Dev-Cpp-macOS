// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension IDE {
  func smoke() {
    attempt {
      let url = URL(fileURLWithPath: CommandLine.arguments.last!)
      window.displayIfNeeded()
      let welcomeImage = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
      root.cacheDisplay(in: root.bounds, to: welcomeImage)
      try welcomeImage.representation(using: .png, properties: [:])!.write(
        to: url.deletingLastPathComponent().appendingPathComponent("welcome.png"))
      guard
        let newButton = welcome.subviews.first?.subviews.first(where: {
          $0.identifier?.rawValue == "NewSource"
        }) as? NSButton
      else { throw Problem("Welcome screen") }
      newButton.performClick(nil)
      guard selected != nil && welcome.isHidden else { throw Problem("Welcome → editor") }
      performAction("Close")
      guard !welcome.isHidden else { throw Problem("Editor → welcome") }
      print("PASS: welcome, create, close")
      try open(url)
      guard let tab = selected, tab.url != nil else { throw Problem("No editor") }
      try projectOptionsSmoke()
      try splitterSmoke()
      guard NSApp.mainMenu?.items[1].title == local("File"), !local("Compile").isEmpty else {
        throw Problem("Menu resources")
      }
      performAction("NewSource")
      guard let scratch = selected, scratch !== tab else { throw Problem("New tab") }
      scratch.text.insertText("// 你好\n", replacementRange: NSRange(location: 0, length: 0))
      guard scratch.dirty, scratch.lineStarts.count == 2 else { throw Problem("Edit event") }
      scratch.text.insertText(
        "struct Base { int height; };\nstruct Child : public Base {};",
        replacementRange: scratch.text.string.full)
      performAction("BrowserShowInherited")
      guard symbols.entries.contains(where: { $0.name.contains("Base::height") }) else {
        throw Problem("Inherited field missing")
      }
      performAction("BrowserShowInherited")
      performAction("SwapEditor")
      guard
        tab.scroll.superview != nil && scratch.scroll.superview != nil
          && scratch.scroll.frame.minX > tab.scroll.frame.maxX
      else { throw Problem("Split editor") }
      scratch.dirty = false
      performAction("Close")
      guard selected === tab else { throw Problem("Tab switch") }
      let before = tab.text.string
      performAction("Collapse")
      guard !tab.folding.spans.isEmpty && tab.text.string == before && !tab.dirty else {
        throw Problem("Folding changed text")
      }
      performAction("UnCollapse")
      print("PASS: split editor and non-destructive folding")
      performAction("BrowserViewProject")
      guard symbols.entries.contains(where: { $0.name == "main" }) else {
        throw Problem("Project symbol not indexed")
      }
      performAction("side:Project")
      tab.goto(4)
      performAction("BreakPoint")
      guard tab.stops.contains(4), image("Compile") != nil else {
        throw Problem("Missing UI resources or breakpoint")
      }
      window.displayIfNeeded()
      let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
      root.cacheDisplay(in: root.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])!.write(
        to: url.deletingLastPathComponent().appendingPathComponent("window.png"))
      DispatchQueue.main.asyncAfter(deadline: .now() + 90) {
        self.runner?.stop()
        print("FAIL: timeout", self.logs)
        exit(1)
      }
      guard
        let compile = bar.subviews.first(where: { $0.identifier?.rawValue == "CompRun" })
          as? NSButton
      else { throw Problem("Missing compile and run button") }
      compile.performClick(nil)
    }
  }
  func testDebugger() {
    let log = logs["Debug"] ?? ""
    if testPhase == 1 && log.contains("stop reason = breakpoint") {
      testPhase = 2
      performAction("StepOver")
    }
    if testPhase == 2 && log.contains("exited with status = 0") && log.contains("Hello world!") {
      testPhase = 3
      runner?.write("quit\n")
    }
  }
  func smokeDone(_ status: Int32) {
    if status != 0 || logs["Console"]?.contains("Hello world!") != true {
      print(logs)
      exit(1)
    }
    if testPhase == 0 {
      print("PASS: native window, SVG, breakpoint, build, console")
      testPhase = 1
      performAction("Debug")
      return
    }
    if testPhase == 3 {
      print("PASS: GUI LLDB launch, stop, continue, exit")
      testPhase = 4
      attempt {
        guard (logs["Console"] ?? "").contains("Hello world!") else {
          throw Problem("Console stdout capture")
        }
        guard let root = project?.root, closeAll() else { throw Problem("Project close") }
        let src = root.appendingPathComponent("devcpp-smoke-input.c")
        try
          "#include <stdio.h>\n#include <unistd.h>\nint main(void){ if(!isatty(0)||!isatty(1))return 2; printf(\"Enter value: \" ); int n; if(scanf(\"%d\",&n)!=1)return 1; printf(\"Hello world! %d\\n\",n+1); return 0; }"
          .write(to: src, atomically: true, encoding: .utf8)
        try open(src)
        performAction("CompRun")
      }
      return
    }
    guard testPhase == 4, let console = logs["Console"],
      console.contains("Enter value: "), console.contains("Hello world! 42") else {
      print("FAIL: stdin", logs)
      exit(1)
    }
    print("PASS: C single-file compile, stdin and stdout")
    NSApp.terminate(nil)
  }
}
