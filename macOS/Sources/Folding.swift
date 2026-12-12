// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

/// Hide complete brace bodies using layout glyphs. The editor's backing text, undo
/// history, original line coordinates and data written to disk remain unchanged.
final class Folding: NSObject, NSLayoutManagerDelegate {
  var spans = IndexSet()
  func set(_ collapse: Bool, in tab: Tab) {
    let text = tab.text.string
    spans.removeAll()
    if collapse {
      var skip = IndexSet()
      tokens.enumerateMatches(in: text, range: text.full) { m, _, _ in
        if let m, m.range(at: 1).location != NSNotFound || m.range(at: 2).location != NSNotFound {
          skip.insert(integersIn: m.range.location..<NSMaxRange(m.range))
        }
      }
      var depth = 0
      var start = 0
      for (index, ch) in text.utf16.enumerated() where !skip.contains(index) {
        if ch == 123 {
          if depth == 0 { start = index + 1 }
          depth += 1
        }
        if ch == 125 && depth > 0 {
          depth -= 1
          if depth == 0 && tab.lineNumber(index) > tab.lineNumber(start) {
            spans.insert(integersIn: start..<index)
          }
        }
      }
    }
    if let lm = tab.text.layoutManager {
      lm.invalidateGlyphs(
        forCharacterRange: text.full, changeInLength: 0, actualCharacterRange: nil)
      lm.invalidateLayout(forCharacterRange: text.full, actualCharacterRange: nil)
      if let tc = tab.text.textContainer { lm.ensureLayout(for: tc) }
    }
    tab.text.needsDisplay = true
    tab.gutter.needsDisplay = true
  }
  func layoutManager(
    _ layoutManager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
    properties props: UnsafePointer<NSLayoutManager.GlyphProperty>,
    characterIndexes indices: UnsafePointer<Int>, font: NSFont, forGlyphRange range: NSRange
  ) -> Int {
    guard !spans.isEmpty else { return 0 }
    var flags = Array(UnsafeBufferPointer(start: props, count: range.length))
    for i in flags.indices where spans.contains(indices[i]) { flags[i] = .null }
    layoutManager.setGlyphs(
      glyphs, properties: flags, characterIndexes: indices, font: font, forGlyphRange: range)
    return range.length
  }
}
