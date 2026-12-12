// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

@main
struct TerminalTests {
  static func main() {
    let t = AnsiTerminal()
    func expect(_ expected: String, line: UInt = #line) {
      precondition(
        t.plainText == expected,
        "Line \(line): expected \(expected.debugDescription), got \(t.plainText.debugDescription)")
    }
    let esc = "\u{1b}"
    let c = esc + "["
    t.resize(rows: 5, columns: 8)
    t.feed("A\r\nB\r", fromPTY: true)
    t.feed("\nC\nD", fromPTY: true)
    expect("A\nB\nC\n D")
    t.reset()
    t.feed("H\n1\n2\n3\nF")
    t.feed(c + "2;4r" + c + "4;2H" + esc + "D4")
    expect("H\n2\n3\n 4\nF")
    t.feed(c + "2;1H" + esc + "M1")
    expect("H\n1\n2\n3\nF")
    t.feed(c + "3;1H" + c + "Lx")
    expect("H\n1\nx\n2\nF")
    t.feed(c + "3;1H" + c + "M")
    expect("H\n1\n2\n\nF")
    t.feed(c + "99T" + c + "?6ha" + c + "20;1Hz")
    expect("H\na\n\nz\nF")
    t.feed(c + "S")
    expect("H\n\nz\n\nF")
    var response = ""
    t.reply = { response += $0 }
    t.feed(c + "6n")
    precondition(response == c + "3;2R")
    t.reset()
    t.feed("kept" + c + "31m" + c + "?10")
    t.feed("49h" + c + "?1h" + c + "?25l" + esc + "(0lqqk" + esc + "(B")
    precondition(t.alternate && t.applicationCursor && !t.cursorVisible)
    expect("┌──┐")
    t.feed(c + "5;1Hend\nnext")
    expect("\n\n\nend\nnext")
    t.resize(rows: 2, columns: 6)
    t.feed(c + "?1049l" + c + "?1l" + c + "?25h!")
    precondition(!t.alternate && !t.applicationCursor && t.cursorVisible)
    expect("kept!")
    precondition(t.lines[0][4].style.foreground == .indexed(1))
    t.feed(c + "?1049hdiscard")
    t.finish()
    expect("kept!")
    t.reset()
    t.feed("1\n2\n3" + c + "H*")
    expect("1\n*\n3")
    t.feed(c + "2J" + "A")
    expect("1\n A")
    t.feed(c + "3J")
    expect(" A")
    t.reset()
    t.feed("1234567")
    expect("123456\n7")
    t.feed(c + "?7l" + "8901234")
    expect("123456\n789014")
    t.feed(c + "999999999999999999;999999999999999999H" + c + "900000000000000000@")
    precondition(t.cursor.row == 1 && t.cursor.column == 5 && t.lines[1].count <= 6)
    t.resize(rows: 1, columns: 1)
    t.reset()
    t.feed(String(repeating: "x", count: 4200))
    precondition(t.lines.count == 4001 && t.cursor.row == 4000)
    t.feed(c + "?1049h" + "a\nb")
    expect("b")
    t.reset()
    t.resize(rows: 24, columns: 80)
    let stream = "one\r\ntwo" + c + "?1049h" + c + "Htemporary" + c + "?1049l\r\nthree"
    for i in 0...stream.utf8.count {
      t.reset()
      t.feed(String(decoding: stream.utf8.prefix(i), as: UTF8.self), fromPTY: true)
      t.feed(String(decoding: stream.utf8.dropFirst(i), as: UTF8.self), fromPTY: true)
      expect("one\ntwo\nthree")
    }
    print(
      "PASS: PTY CRLF, regions, insert/delete, origin, alternate screen, resize, scrollback and wrap"
    )
  }
}
