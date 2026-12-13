// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

enum ConsoleRunSummary {
  static func text(elapsed: TimeInterval, returnValue: Int32) -> String {
    let duration = max(0, elapsed)
    let result = String(
      format: "Process exited after %.5f seconds with return value %d",
      locale: Locale(identifier: "en_US_POSIX"), arguments: [duration, returnValue])
    return "\n" + String(repeating: "-", count: 70) + "\n" + result
      + "\nPress any key to continue . . .\n"
  }
}

enum TerminalColor: Equatable {
  case indexed(Int)
  case rgb(Int, Int, Int)
}

struct TerminalStyle: Equatable {
  var foreground: TerminalColor?
  var background: TerminalColor?
  var bold = false
  var dim = false
  var italic = false
  var underline = false
  var inverse = false
}

struct TerminalCell: Equatable {
  var character: Character
  var style: TerminalStyle
}

final class AnsiTerminal {
  private enum EscapeState { case normal, escape, csi, string, stringEscape, charset, discard }
  private var state = EscapeState.normal
  private var sequence = ""
  private var rows = 24, columns = 80
  private var graphics = false
  private(set) var applicationCursor = false
  private(set) var cursorVisible = true
  var reply: ((String) -> Void)?

  // Row positions are relative to the viewport. Only a full-screen line feed on
  // the primary screen adds to scrollback. Region edits never affect history.
  private final class Screen {
    var lines = [[TerminalCell]()]
    var offset = 0, y = 0, x = 0
    var row: Int { offset + y }
    var top = 0, bottom: Int
    var style = TerminalStyle()
    var saved = (0, 0, TerminalStyle())
    var wrapPending = false, wrap = true, origin = false, insert = false
    init(rows: Int) { bottom = rows - 1 }
    func ensure(_ index: Int) {
      while lines.count <= index { lines.append([]) }
    }
    func trimHistory() {
      let n = max(0, offset - 4000)
      if n > 0 {
        lines.removeFirst(n)
        offset -= n
      }
    }
  }
  private var screen = Screen(rows: 24)
  private var primary: Screen?
  var alternate: Bool { primary != nil }
  var lines: [[TerminalCell]] { screen.lines }
  var cursor: (row: Int, column: Int) { (screen.row, screen.x) }
  private var style: TerminalStyle {
    get { screen.style }
    set { screen.style = newValue }
  }
  private var blank: TerminalCell { TerminalCell(character: " ", style: style) }
  var plainText: String {
    lines.map { line in
      let end = line.lastIndex(where: { $0.character != " " }).map { $0 + 1 } ?? 0
      return String(line.prefix(end).map(\.character))
    }.joined(separator: "\n")
  }

  func resize(rows height: Int, columns width: Int) {
    let height = min(max(1, height), 512)
    let width = min(max(1, width), 1024)
    guard height != rows || width != columns else { return }
    func fit(_ s: Screen, history: Bool) {
      if history {
        let shift = height < rows ? max(0, s.y + 1 - height) : -min(s.offset, height - rows)
        s.offset += shift
        s.y -= shift
      }
      s.y = min(s.y, height - 1)
      s.x = min(s.x, width - 1)
      s.wrapPending = false
      if height != rows {
        s.top = 0
        s.bottom = height - 1
      }
      if s.lines.count > s.offset + height { s.lines.removeSubrange((s.offset + height)...) }
      if width < columns {
        for i in s.offset..<s.lines.count where s.lines[i].count > width {
          s.lines[i].removeSubrange(width...)
        }
      }
      s.trimHistory()
      s.ensure(s.row)
    }
    fit(screen, history: !alternate)
    if let primary { fit(primary, history: true) }
    rows = height
    columns = width
  }

  func reset() {
    screen = Screen(rows: rows)
    primary = nil
    finish()
  }

  func finish() {
    if let primary { screen = primary }
    primary = nil
    state = .normal
    sequence = ""
    graphics = false
    applicationCursor = false
    cursorVisible = true
    screen.wrap = true
    screen.insert = false
    screen.origin = false
    screen.top = 0
    screen.bottom = rows - 1
    style = TerminalStyle()
  }

  func feed(_ text: String, fromPTY: Bool = false) {
    for character in text {
      // Swift treats CR LF as one Character, even though a PTY can also split them.
      if character == "\r\n" {
        consume("\r")
        consume("\n")
      } else {
        if character == "\n" && !fromPTY { consume("\r") }
        consume(character)
      }
    }
  }

  private func consume(_ ch: Character) {
    if ch == "\u{18}" || ch == "\u{1a}" {
      state = .normal
      return
    }
    if ch == "\u{1b}" {
      state = state == .string ? .stringEscape : .escape
      return
    }
    let s = screen
    switch state {
    case .normal:
      switch ch {
      case "\r": move(s.y, 0)
      case "\n", "\u{b}", "\u{c}": index()
      case "\u{8}": move(s.y, s.x - 1)
      case "\t": move(s.y, s.x + 8 - s.x % 8)
      default:
        if ch.unicodeScalars.allSatisfy({ $0.properties.generalCategory != .control }) {
          write(graphics ? Self.lineDrawing[ch] ?? ch : ch)
        }
      }
    case .escape:
      state = .normal
      switch ch {
      case "[":
        sequence = ""
        state = .csi
      case "]", "P", "^", "_": state = .string
      case "(": state = .charset
      case ")", "*", "+", "%", "#": state = .discard
      case "7": saveCursor()
      case "8": restoreCursor()
      case "D": index()
      case "E":
        move(s.y, 0)
        index()
      case "M": index(reverse: true)
      case "c": reset()
      default: break
      }
    case .charset:
      graphics = ch == "0"
      state = .normal
    case .discard: state = .normal
    case .csi:
      let scalar = ch.unicodeScalars.first?.value ?? 0
      if (0x40...0x7e).contains(scalar) {
        executeCSI(sequence, final: ch)
        state = .normal
      } else if (0x20...0x3f).contains(scalar), sequence.utf8.count < 128 {
        sequence.append(ch)
      } else {
        state = .normal
      }
    case .string:
      if ch == "\u{7}" { state = .normal }
    case .stringEscape: state = ch == "\\" ? .normal : .string
    }
  }

  private static let lineDrawing: [Character: Character] = [
    "q": "─", "x": "│", "l": "┌", "k": "┐", "m": "└", "j": "┘",
    "t": "├", "u": "┤", "v": "┴", "w": "┬", "n": "┼", "a": "▒",
  ]

  private func move(_ y: Int, _ x: Int) {
    let s = screen
    s.wrapPending = false
    s.y = min(s.origin ? s.bottom : rows - 1, max(s.origin ? s.top : 0, y))
    s.x = min(columns - 1, max(0, x))
    s.ensure(s.row)
  }
  private func saveCursor() { screen.saved = (screen.y, screen.x, style) }
  private func restoreCursor() {
    let saved = screen.saved
    move(saved.0, saved.1)
    style = saved.2
  }

  private func scroll(start: Int, by amount: Int) {
    let s = screen
    guard start >= s.top && start <= s.bottom else { return }
    let n = min(abs(amount), s.bottom - start + 1)
    let a = s.offset + start
    let b = s.offset + s.bottom + 1
    s.ensure(b - 1)
    let empty = Array(repeating: [TerminalCell](), count: n)
    if amount > 0 {
      s.lines.removeSubrange(a..<(a + n))
      s.lines.insert(contentsOf: empty, at: b - n)
    } else {
      s.lines.removeSubrange((b - n)..<b)
      s.lines.insert(contentsOf: empty, at: a)
    }
  }

  private func index(reverse: Bool = false) {
    let s = screen
    s.wrapPending = false
    if reverse && s.y == s.top {
      scroll(start: s.top, by: -1)
    } else if !reverse && s.y == s.bottom {
      if !alternate && s.top == 0 && s.bottom == rows - 1 {
        s.offset += 1
        s.ensure(s.row)
        s.trimHistory()
      } else {
        scroll(start: s.top, by: 1)
      }
    } else {
      move(s.y + (reverse ? -1 : 1), s.x)
    }
  }

  private func write(_ ch: Character) {
    let s = screen
    if s.wrapPending && s.wrap {
      s.x = 0
      index()
    }
    let i = s.row
    while s.lines[i].count < s.x { s.lines[i].append(blank) }
    let cell = TerminalCell(character: ch, style: style)
    if s.x == s.lines[i].count {
      s.lines[i].append(cell)
    } else if s.insert {
      s.lines[i].insert(cell, at: s.x)
      if s.lines[i].count > columns { s.lines[i].removeLast() }
    } else {
      s.lines[i][s.x] = cell
    }
    s.wrapPending = s.x == columns - 1
    if !s.wrapPending { s.x += 1 }
  }

  private func mode(_ code: Int, enabled: Bool) {
    switch code {
    case 1: applicationCursor = enabled
    case 6:
      screen.origin = enabled
      move(enabled ? screen.top : 0, 0)
    case 7:
      screen.wrap = enabled
      screen.wrapPending = false
    case 25: cursorVisible = enabled
    case 1048: if enabled { saveCursor() } else { restoreCursor() }
    case 47, 1047, 1049:
      if enabled && !alternate {
        primary = screen
        screen = Screen(rows: rows)
      } else if !enabled, let primary {
        screen = primary
        self.primary = nil
      }
    default: break
    }
  }

  private func executeCSI(_ input: String, final: Character) {
    let raw = input.hasPrefix("?") ? input.dropFirst() : input[...]
    guard raw.utf8.allSatisfy({ $0 == 59 || (48...57).contains($0) }) else { return }
    let values = raw.split(separator: ";", omittingEmptySubsequences: false).map {
      min(65535, Int($0) ?? 0)
    }
    if input.hasPrefix("?") {
      if final == "h" || final == "l" {
        for code in values { mode(code, enabled: final == "h") }
      }
      return
    }
    let s = screen
    let first = values.first ?? 0
    let n = max(1, first)
    let second = values.count > 1 ? values[1] : 0
    let origin = s.origin ? s.top : 0
    switch final {
    case "A", "F": move(max(s.y >= s.top ? s.top : 0, s.y - n), final == "A" ? s.x : 0)
    case "B", "E", "e":
      move(min(s.y <= s.bottom ? s.bottom : rows - 1, s.y + n), final == "E" ? 0 : s.x)
    case "C", "a": move(s.y, s.x + n)
    case "D": move(s.y, s.x - n)
    case "G", "\u{60}": move(s.y, n - 1)
    case "H", "f": move(origin + n - 1, max(0, second - 1))
    case "d": move(origin + n - 1, s.x)
    case "J": eraseDisplay(first)
    case "K": eraseLine(first)
    case "X": erase(s.x, min(columns, s.x + n))
    case "@":
      let row = s.row
      if s.x < s.lines[row].count {
        let cells = Array(repeating: blank, count: min(n, columns - s.x))
        s.lines[row].insert(contentsOf: cells, at: s.x)
        if s.lines[row].count > columns { s.lines[row].removeSubrange(columns...) }
      }
    case "P":
      let row = s.row
      if s.x < s.lines[row].count {
        s.lines[row].removeSubrange(s.x..<min(s.x + n, s.lines[row].count))
      }
    case "L", "M": scroll(start: s.y, by: final == "M" ? n : -n)
    case "S", "T": scroll(start: s.top, by: final == "S" ? n : -n)
    case "r":
      let bottom = second == 0 ? rows : second
      if n < bottom && bottom <= rows {
        s.top = n - 1
        s.bottom = bottom - 1
        move(s.origin ? s.top : 0, 0)
      }
    case "h", "l": if first == 4 { s.insert = final == "h" }
    case "m": setStyle(values)
    case "s": saveCursor()
    case "u": restoreCursor()
    case "n":
      if first == 5 { reply?("\u{1b}[0n") }
      if first == 6 { reply?("\u{1b}[\(s.y - origin + 1);\(s.x + 1)R") }
    default: break
    }
  }

  private func erase(_ start: Int, _ end: Int) {
    let s = screen
    let i = screen.row
    s.wrapPending = false
    if end >= s.lines[i].count && style.background == nil {
      if start < s.lines[i].count { s.lines[i].removeSubrange(start...) }
      return
    }
    while s.lines[i].count < end { s.lines[i].append(blank) }
    for column in start..<end { s.lines[i][column] = blank }
  }

  private func eraseLine(_ mode: Int) {
    switch mode {
    case 0: erase(screen.x, columns)
    case 1: erase(0, screen.x + 1)
    case 2: erase(0, columns)
    default: break
    }
  }

  private func eraseDisplay(_ mode: Int) {
    let s = screen
    s.wrapPending = false
    switch mode {
    case 0:
      eraseLine(0)
      if s.row + 1 < s.lines.count { s.lines.removeSubrange((s.row + 1)...) }
    case 1:
      for row in s.offset..<s.row { s.lines[row] = [] }
      eraseLine(1)
    case 2:
      s.lines.removeSubrange(s.offset...)
      s.ensure(s.row)
    case 3:
      s.lines.removeFirst(s.offset)
      s.offset = 0
    default: break
    }
  }
  private func setStyle(_ values: [Int]) {
    let codes = values.isEmpty ? [0] : values
    var index = 0
    while index < codes.count {
      let code = codes[index]
      switch code {
      case 0: style = TerminalStyle()
      case 1: style.bold = true
      case 2: style.dim = true
      case 3: style.italic = true
      case 4: style.underline = true
      case 7: style.inverse = true
      case 22:
        style.bold = false
        style.dim = false
      case 23: style.italic = false
      case 24: style.underline = false
      case 27: style.inverse = false
      case 30...37: style.foreground = .indexed(code - 30)
      case 39: style.foreground = nil
      case 40...47: style.background = .indexed(code - 40)
      case 49: style.background = nil
      case 90...97: style.foreground = .indexed(code - 90 + 8)
      case 100...107: style.background = .indexed(code - 100 + 8)
      case 38, 48:
        guard codes.indices.contains(index + 1) else { break }
        let color: TerminalColor?
        if codes[index + 1] == 5, codes.indices.contains(index + 2) {
          color = .indexed(min(max(codes[index + 2], 0), 255))
          index += 2
        } else if codes[index + 1] == 2, codes.indices.contains(index + 4) {
          color = .rgb(
            min(max(codes[index + 2], 0), 255), min(max(codes[index + 3], 0), 255),
            min(max(codes[index + 4], 0), 255))
          index += 4
        } else {
          color = nil
        }
        if let color {
          if code == 38 { style.foreground = color } else { style.background = color }
        }
      default: break
      }
      index += 1
    }
  }
}
