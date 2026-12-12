// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

extension OutputView {
  func display(_ terminal: AnsiTerminal, interactive: Bool = false) {
    let base = font ?? .monospacedSystemFont(ofSize: 13, weight: .regular)
    let foreground = textColor ?? .textColor
    let background = backgroundColor
    let plain: [NSAttributedString.Key: Any] = [.font: base, .foregroundColor: foreground]
    let result = NSMutableAttributedString(string: "")

    func color(_ terminalColor: TerminalColor?) -> NSColor? {
      guard let terminalColor else { return nil }
      switch terminalColor {
      case .rgb(let r, let g, let b):
        return NSColor(
          srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
      case .indexed(let value):
        let index = min(max(value, 0), 255)
        let basic: [Int] = [
          0x000000, 0xcd3131, 0x0dbc79, 0xe5e510, 0x2472c8, 0xbc3fbc,
          0x11a8cd, 0xe5e5e5, 0x666666, 0xf14c4c, 0x23d18b, 0xf5f543, 0x3b8eea, 0xd670d6,
          0x29b8db, 0xffffff,
        ]
        let rgb: Int
        if index < 16 {
          rgb = basic[index]
        } else if index < 232 {
          let value = index - 16
          let levels = [0, 95, 135, 175, 215, 255]
          rgb = (levels[value / 36] << 16) | (levels[value / 6 % 6] << 8) | levels[value % 6]
        } else {
          let gray = 8 + (index - 232) * 10
          rgb = (gray << 16) | (gray << 8) | gray
        }
        return NSColor(
          srgbRed: CGFloat(rgb >> 16 & 0xff) / 255,
          green: CGFloat(rgb >> 8 & 0xff) / 255,
          blue: CGFloat(rgb & 0xff) / 255, alpha: 1)
      }
    }

    func attributes(_ style: TerminalStyle) -> [NSAttributedString.Key: Any] {
      var fg = color(style.foreground) ?? foreground
      var bg = color(style.background)
      if style.inverse {
        let oldForeground = fg
        fg = bg ?? background
        bg = oldForeground
      }
      if style.dim { fg = fg.withAlphaComponent(0.65) }
      let font = NSFont.monospacedSystemFont(
        ofSize: base.pointSize, weight: style.bold ? .bold : .regular)
      var values: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: fg]
      if style.italic {
        values[.font] = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
      }
      if let bg { values[.backgroundColor] = bg }
      if style.underline { values[.underlineStyle] = NSUnderlineStyle.single.rawValue }
      return values
    }

    for row in terminal.lines.indices {
      let cells = terminal.lines[row]
      let showCursor =
        terminal.cursorVisible && (terminal.alternate || interactive)
        && row == terminal.cursor.row
      let end =
        cells.lastIndex(where: {
          $0.character != " " || $0.style.background != nil || $0.style.inverse
        }).map { $0 + 1 } ?? 0
      var run = ""
      var runStyle: TerminalStyle?
      for column in 0..<max(end, showCursor ? terminal.cursor.column + 1 : 0) {
        var cell =
          column < cells.count
          ? cells[column] : TerminalCell(character: " ", style: TerminalStyle())
        if showCursor && column == terminal.cursor.column { cell.style.inverse.toggle() }
        if let current = runStyle, current != cell.style {
          result.append(NSAttributedString(string: run, attributes: attributes(current)))
          run = ""
        }
        runStyle = cell.style
        run.append(cell.character)
      }
      if let runStyle, !run.isEmpty {
        result.append(NSAttributedString(string: run, attributes: attributes(runStyle)))
      }
      if row + 1 < terminal.lines.count {
        result.append(NSAttributedString(string: "\n", attributes: plain))
      }
    }
    textStorage?.setAttributedString(result)
  }
}
