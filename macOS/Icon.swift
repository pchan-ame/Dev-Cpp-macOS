// SPDX-License-Identifier: GPL-2.0-or-later
// Convert the repository's Dev-C++ ICO artwork into a macOS iconset.
import Foundation

guard CommandLine.arguments.count == 3 else {
  fputs("usage: Icon.swift input.ico output.icns\n", stderr)
  exit(2)
}

let input = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
let output = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
let iconset = output.deletingLastPathComponent().appendingPathComponent("DevCpp.iconset")
let base = output.deletingLastPathComponent().appendingPathComponent("DevCpp.ico.png")
let fm = FileManager.default

if fm.fileExists(atPath: iconset.path) { try fm.removeItem(at: iconset) }
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
if fm.fileExists(atPath: base.path) { try fm.removeItem(at: base) }

func run(_ executable: String, _ arguments: [String]) throws {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: executable)
  process.arguments = arguments
  try process.run()
  process.waitUntilExit()
  guard process.terminationStatus == 0 else {
    throw NSError(
      domain: "DevCppIcon", code: Int(process.terminationStatus),
      userInfo: [NSLocalizedDescriptionKey: "\(executable) failed"])
  }
}

// sips selects the largest PNG entry in the ICO and preserves its alpha.
try run("/usr/bin/sips", ["-s", "format", "png", input.path, "--out", base.path])
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let side = size * scale
    let suffix = scale == 2 ? "@2x" : ""
    let name = "icon_\(size)x\(size)\(suffix).png"
    try run(
      "/usr/bin/sips",
      ["-z", String(side), String(side), base.path, "--out", iconset.appendingPathComponent(name).path])
  }
}

// Build the ICNS container directly. Some macOS releases reject otherwise
// valid iconsets when iconutil is used, while the PNG-based ICNS format is
// stable and supported by Finder and LaunchServices.
func bigEndian(_ value: UInt32) -> [UInt8] {
  [
    UInt8((value >> 24) & 0xff), UInt8((value >> 16) & 0xff),
    UInt8((value >> 8) & 0xff), UInt8(value & 0xff),
  ]
}

let entries: [(String, String)] = [
  ("ic11", "icon_16x16@2x.png"),
  ("ic12", "icon_32x32@2x.png"),
  ("ic07", "icon_128x128.png"),
  ("ic13", "icon_128x128@2x.png"),
  ("ic08", "icon_256x256.png"),
  ("ic14", "icon_256x256@2x.png"),
  ("ic09", "icon_512x512.png"),
  ("ic10", "icon_512x512@2x.png"),
]

var payload = Data()
for (type, name) in entries {
  let png = try Data(contentsOf: iconset.appendingPathComponent(name))
  payload.append(contentsOf: type.utf8)
  payload.append(contentsOf: bigEndian(UInt32(png.count + 8)))
  payload.append(png)
}

var icns = Data("icns".utf8)
icns.append(contentsOf: bigEndian(UInt32(payload.count + 8)))
icns.append(payload)
try icns.write(to: output, options: .atomic)
try fm.removeItem(at: base)
