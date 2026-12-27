// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension EditorPreferences {
  static func font(in defaults: UserDefaults = .standard) -> NSFont {
    let size = min(max(integer("font", default: 14, in: defaults), 9), 48)
    let name = defaults.string(forKey: "fontFamily") ?? "Menlo"
    return NSFont(name: name, size: CGFloat(size))
      ?? .monospacedSystemFont(ofSize: CGFloat(size), weight: .regular)
  }

  static func paragraphStyle(for font: NSFont, in defaults: UserDefaults = .standard)
    -> NSParagraphStyle
  {
    let style = NSMutableParagraphStyle()
    let spaceWidth = (" " as NSString).size(withAttributes: [.font: font]).width
    style.defaultTabInterval =
      max(spaceWidth, 1)
      * CGFloat(
        min(max(integer("tabWidth", default: 4, in: defaults), 1), 16))
    style.tabStops = []
    return style
  }
}

func rgb(_ n: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(n >> 16) / 255, green: CGFloat(n >> 8 & 255) / 255,
    blue: CGFloat(n & 255) / 255, alpha: 1)
}
let paper = rgb(0x282f32)
let panelColor = rgb(0x37474f)
let line = rgb(0x243238)
let ink = rgb(0xdce7e8)
let mint = rgb(0xbadbd1)
let keywords =
  "alignas alignof and asm auto bool break case catch char class const constexpr consteval constinit continue default delete do double else enum explicit export extern false float for friend goto if inline int long mutable namespace new noexcept nullptr operator private protected public register reinterpret_cast return short signed sizeof static static_cast struct switch template this throw true try typedef typename union unsigned using virtual void volatile while override final requires concept co_await co_return include define"
  .components(separatedBy: " ")
let tokens = try! NSRegularExpression(
  pattern: #"(?m)(//.*|/\*[\s\S]*?\*/)|("(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')|(^\s*#\s*\w+)|\b("#
    + keywords.joined(separator: "|") + #")\b|\b(0x[\da-fA-F]+|\d+(?:\.\d+)?)\b|(\b\w+)(?=\s*\()"#)
let symbolPattern = try! NSRegularExpression(
  pattern:
    #"(?m)^\s*(?:(?:class|struct|enum|namespace)\s+([\w:]+)|(?:[\w:<>,*&~]+[ \t]+)+([\w:~]+)\s*\([^;{}]*\)\s*(?:const\s*)?(?:\{|$))"#
)

class CodeView: NSTextView {
  var semantic = [String]()
  var openShiftClickedInclude: ((IncludeReference) -> Void)?
  var zoomFont: ((Int) -> Void)?
  private var magnificationRemainder: CGFloat = 0

  func applyTextStyle(font: NSFont, paragraph: NSParagraphStyle) {
    self.font = font
    defaultParagraphStyle = paragraph
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: paragraph]
    if let storage = textStorage, storage.length > 0 {
      storage.addAttributes(attributes, range: NSRange(location: 0, length: storage.length))
    }
    // Plain NSTextView otherwise uses the system tab stops for newly typed lines.
    typingAttributes.merge(attributes) { _, new in new }
  }

  private let pairs: [Character: Character] = [
    "{": "}", "[": "]", "(": ")", "\"": "\"", "'": "'",
  ]

  private func effectiveRange(_ requested: NSRange) -> NSRange {
    requested.location == NSNotFound ? selectedRange() : requested
  }

  override func keyDown(with event: NSEvent) {
    let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
    if modifiers == .shift, isEditable, !hasMarkedText(), selectedRange().length > 0,
      event.characters(byApplyingModifiers: []) == "/" || event.charactersIgnoringModifiers == "/"
        || (event.keyCode == 44 && ["?", "？"].contains(event.characters ?? ""))
    {
      if !event.isARepeat { commentLines() }
      return
    }
    super.keyDown(with: event)
  }

  // A mixed selection gets one new layer, including lines that were already comments.
  // Toggling again removes just that layer and restores the original indentation.
  func commentLines(uncomment: Bool? = nil) {
    guard isEditable else { return }
    let source = string.ns
    let range = source.lineRange(for: selectedRange())
    let lines = source.substring(with: range).components(separatedBy: "\n")
    let remove = uncomment ?? lines.allSatisfy { line in
      let body = line.drop(while: { $0 == " " || $0 == "\t" })
      return body.isEmpty || body.hasPrefix("//")
    }
    let replacement = lines.map { line -> String in
      let indent = line.prefix { $0 == " " || $0 == "\t" }
      let body = line[indent.endIndex...]
      if body.isEmpty { return line }
      if !remove { return String(indent) + "// " + body }
      guard body.hasPrefix("//") else { return line }
      return String(indent) + body.dropFirst(body.hasPrefix("// ") ? 3 : 2)
    }.joined(separator: "\n")
    guard replacement != source.substring(with: range) else { return }
    // Bypass delimiter pairing even if uncommenting leaves just a single brace.
    super.insertText(replacement, replacementRange: range)
    setSelectedRange(NSRange(location: range.location, length: replacement.utf16.count))
  }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.shift), let openShiftClickedInclude {
      let point = convert(event.locationInWindow, from: nil)
      let offset = characterIndexForInsertion(at: point)
      if let reference = IncludeReference.at(string, utf16Offset: offset) {
        openShiftClickedInclude(reference)
        return
      }
    }
    super.mouseDown(with: event)
  }

  override func insertNewline(_ sender: Any?) {
    let r = effectiveRange(selectedRange())
    let s = string.ns
    let before = s.substring(to: r.location)
    let after = s.substring(from: NSMaxRange(r))
    let defaults = UserDefaults.standard
    let edit = EditorPreferences.newlineInsertion(
      before: before, after: after,
      autoIndent: EditorPreferences.bool("autoIndent", default: true, in: defaults),
      addIndent: EditorPreferences.bool("addIndent", default: true, in: defaults),
      useTabs: EditorPreferences.bool("useTabs", default: true, in: defaults),
      tabWidth: EditorPreferences.integer("tabWidth", default: 4, in: defaults))
    var replacement = edit.replacementRange
    replacement.length += r.length
    super.insertText(edit.text, replacementRange: replacement)
    setSelectedRange(NSRange(
      location: replacement.location + edit.cursorOffset, length: 0))
  }

  override func insertText(_ inserted: Any, replacementRange requested: NSRange) {
    guard let text = inserted as? String, text.count == 1, let character = text.first else {
      super.insertText(inserted, replacementRange: requested)
      return
    }
    let range = effectiveRange(requested)
    let source = string.ns
    if range.length == 0, [")", "]", "}", "\"", "'"].contains(character),
      range.location < source.length,
      source.substring(with: NSRange(location: range.location, length: 1)) == text
    {
      setSelectedRange(NSRange(location: range.location + 1, length: 0))
      return
    }

    if character == "}", range.length == 0,
      EditorPreferences.bool("autoIndent", default: true, in: UserDefaults.standard)
    {
      let lineStart = source.lineRange(for: NSRange(location: range.location, length: 0)).location
      let leading = source.substring(
        with: NSRange(location: lineStart, length: range.location - lineStart))
      if leading.allSatisfy({ $0 == " " || $0 == "\t" }) {
        let defaults = UserDefaults.standard
        let indent = EditorPreferences.dedentedIndentation(
          leading,
          useTabs: EditorPreferences.bool("useTabs", default: true, in: defaults),
          tabWidth: EditorPreferences.integer("tabWidth", default: 4, in: defaults))
        super.insertText(
          indent + text,
          replacementRange: NSRange(location: lineStart, length: range.location - lineStart))
        return
      }
    }

    guard let closing = pairs[character] else {
      super.insertText(inserted, replacementRange: range)
      return
    }
    if character == "\"" || character == "'" {
      let prefix = source.substring(to: range.location)
      let backslashes = prefix.reversed().prefix { $0 == "\\" }.count
      if backslashes % 2 == 1 {
        super.insertText(inserted, replacementRange: range)
        return
      }
    }
    if range.length > 0 {
      let selected = source.substring(with: range)
      super.insertText(String(character) + selected + String(closing), replacementRange: range)
      setSelectedRange(NSRange(location: range.location + 1, length: selected.ns.length))
    } else {
      super.insertText(String(character) + String(closing), replacementRange: range)
      setSelectedRange(NSRange(location: range.location + 1, length: 0))
    }
  }

  override func scrollWheel(with event: NSEvent) {
    if event.modifierFlags.contains(.shift) {
      let delta = event.scrollingDeltaY != 0 ? event.scrollingDeltaY : event.deltaY
      if zoomFromShiftScroll(deltaY: delta) { return }
    }
    super.scrollWheel(with: event)
  }

  override func magnify(with event: NSEvent) {
    accumulateMagnification(event.magnification)
  }

  @discardableResult func zoomFromShiftScroll(deltaY: CGFloat) -> Bool {
    guard deltaY != 0 else { return false }
    zoomFont?(deltaY > 0 ? 1 : -1)
    return true
  }

  func accumulateMagnification(_ delta: CGFloat) {
    magnificationRemainder += delta
    while magnificationRemainder >= 0.07 {
      magnificationRemainder -= 0.07
      zoomFont?(1)
    }
    while magnificationRemainder <= -0.07 {
      magnificationRemainder += 0.07
      zoomFont?(-1)
    }
  }
  override func insertTab(_ sender: Any?) {
    let defaults = UserDefaults.standard
    if EditorPreferences.bool("useTabs", default: true, in: defaults) {
      insertText("\t", replacementRange: selectedRange())
      return
    }
    let width = min(max(EditorPreferences.integer("tabWidth", default: 4, in: defaults), 1), 16)
    let range = selectedRange()
    let start = string.ns.lineRange(for: NSRange(location: range.location, length: 0)).location
    let prefix = string.ns.substring(with: NSRange(location: start, length: range.location - start))
    let column = prefix.reduce(into: 0) { count, character in
      count = character == "\t" ? count + width - count % width : count + 1
    }
    let spaces = width - column % width
    insertText(String(repeating: " ", count: spaces), replacementRange: range)
  }
  override func completions(
    forPartialWordRange r: NSRange, indexOfSelectedItem index: UnsafeMutablePointer<Int>?
  ) -> [String] {
    let prefix = string.ns.substring(with: r)
    if !semantic.isEmpty { return semantic.filter { $0.hasPrefix(prefix) } }
    let words = string.split { !$0.isLetter && !$0.isNumber && $0 != "_" }.map(String.init)
    return Set(
      words + keywords + [
        "std", "cout", "cin", "endl", "vector", "string", "printf", "scanf", "iostream", "size_t",
      ]
    ).filter { $0.hasPrefix(prefix) && $0 != prefix }.sorted()
  }
}

class Gutter: NSView {
  weak var doc: Tab?
  override var isFlipped: Bool { true }
  var rows = [(Int, CGFloat)]()
  override func draw(_ dirty: NSRect) {
    line.setFill()
    bounds.fill()
    rows.removeAll()
    guard let d = doc, let lm = d.text.layoutManager, let tc = d.text.textContainer else { return }
    let visible = d.scroll.contentView.bounds
    let glyphs = lm.glyphRange(forBoundingRect: visible, in: tc)

    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular),
      .foregroundColor: rgb(0x83a1ab),
    ]
    lm.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, range, _ in
      let num = d.lineNumber(lm.characterIndexForGlyph(at: range.location))
      let y = rect.minY + d.text.textContainerOrigin.y - visible.minY
      self.rows.append((num, y))
      let str = "\(num)" as NSString
      if d.stops.contains(num) {
        rgb(0xf24748).setFill()
        NSBezierPath(ovalIn: NSRect(x: 3, y: y + 3, width: 11, height: 11)).fill()
      }
      if EditorPreferences.bool("lineNumbers", default: true) {
        str.draw(
          at: NSPoint(x: self.bounds.width - 6 - str.size(withAttributes: attrs).width, y: y + 1),
          withAttributes: attrs)
      }

    }
  }
  override func mouseDown(with event: NSEvent) {
    let y = convert(event.locationInWindow, from: nil).y
    if let (n, _) = rows.last(where: { $0.1 <= y }) { doc?.toggle(n) }
  }
}

class Tab: NSObject, NSTextViewDelegate {
  var url: URL?, doc: SourceText, dirty = false, stops = Set<Int>(), bookmarks = Set<Int>()
  var name: String { (dirty ? "*" : "") + (url?.lastPathComponent ?? "Untitled.cpp") }
  let scroll = NSScrollView(), gutter = Gutter(), text = CodeView()
  let folding = Folding()
  var changed: ((Bool) -> Void)?
  var symbols = [(String, Int)]()
  var lineStarts = [0]
  var currentLine: Int { lineNumber(text.selectedRange().location) }
  func lineNumber(_ offset: Int) -> Int {
    var lo = 0
    var hi = lineStarts.count
    while lo < hi {
      let i = (lo + hi) / 2
      if lineStarts[i] <= offset { lo = i + 1 } else { hi = i }
    }
    return max(lo, 1)
  }
  func toggle(_ n: Int) {
    if stops.remove(n) == nil { stops.insert(n) }
    gutter.needsDisplay = true
    changed?(false)
  }
  func goto(_ n: Int, column: Int = 1) {
    if !folding.spans.isEmpty { folding.set(false, in: self) }
    guard n > 0, n <= lineStarts.count else { return }
    let end = n == lineStarts.count ? text.string.ns.length : lineStarts[n] - 1
    let r = NSRange(location: min(end, lineStarts[n - 1] + max(column - 1, 0)), length: 0)
    text.setSelectedRange(r)
    text.scrollRangeToVisible(r)
    text.window?.makeFirstResponder(text)
    text.showFindIndicator(for: text.string.ns.lineRange(for: r))
  }
  init(_ source: SourceText, _ file: URL?) {
    url = file
    doc = source
    super.init()
    text.isRichText = false
    text.allowsUndo = true
    text.usesFindBar = true
    text.isIncrementalSearchingEnabled = true
    text.isAutomaticQuoteSubstitutionEnabled = false
    text.isAutomaticDashSubstitutionEnabled = false
    text.isAutomaticTextReplacementEnabled = false
    text.isAutomaticSpellingCorrectionEnabled = false
    text.isContinuousSpellCheckingEnabled = false
    text.isAutomaticLinkDetectionEnabled = false
    text.backgroundColor = paper
    text.insertionPointColor = .white
    text.textColor = ink
    text.textContainerInset = NSSize(width: 4, height: 6)
    text.isHorizontallyResizable = true
    text.isVerticallyResizable = true
    text.maxSize = NSSize(width: 1_000_000, height: 10_000_000)
    text.textContainer?.widthTracksTextView = false
    text.textContainer?.containerSize = text.maxSize
    text.autoresizingMask = [.width]
    text.string = source.value
    let font = EditorPreferences.font()
    text.applyTextStyle(font: font, paragraph: EditorPreferences.paragraphStyle(for: font))
    scroll.hasVerticalScroller = true
    scroll.hasHorizontalScroller = true
    scroll.documentView = text
    scroll.backgroundColor = paper
    scroll.contentView.postsBoundsChangedNotifications = true
    gutter.doc = self
    NotificationCenter.default.addObserver(
      self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification,
      object: scroll.contentView)
    text.layoutManager?.delegate = folding
    text.delegate = self
    refresh()
  }
  @objc func scrolled() { gutter.needsDisplay = true }
  func textDidChange(_ notification: Notification) {
    dirty = true
    if !folding.spans.isEmpty { folding.set(false, in: self) }
    refresh()
    changed?(true)
  }
  func textViewDidChangeSelection(_ notification: Notification) { changed?(false) }
  func refresh() {
    let s = text.string
    let range = s.full
    lineStarts = [0] + s.utf16.enumerated().compactMap { $1 == 10 ? $0 + 1 : nil }
    scrolled()
    guard let lm = text.layoutManager else { return }
    lm.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
    let colors = [0x7c949e, 0xc3e88d, 0x82aaff, 0x70b8ef, 0xf5a175, 0xffcb79].map(rgb)
    tokens.enumerateMatches(in: s, range: range) { hit, _, _ in
      guard let hit else { return }
      for i in 1..<hit.numberOfRanges where hit.range(at: i).location != NSNotFound {
        lm.addTemporaryAttribute(
          .foregroundColor, value: colors[i - 1], forCharacterRange: hit.range(at: i))
      }
    }
    symbols = symbolPattern.matches(in: s, range: range).map { m in
      let name = s.ns.substring(with: m.range(at: m.range(at: 1).location != NSNotFound ? 1 : 2))
      return (name, lineNumber(m.range.location + m.range.length - 1))
    }
  }
}
