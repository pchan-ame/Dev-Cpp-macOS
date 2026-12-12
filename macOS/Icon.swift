// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit

func color(_ n: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(n >> 16) / 255, green: CGFloat(n >> 8 & 255) / 255,
    blue: CGFloat(n & 255) / 255, alpha: 1)
}
func draw(_ size: Int) -> Data {
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  let scale = CGFloat(size) / 1024
  NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
  func tile(_ i: CGFloat) -> NSBezierPath {
    NSBezierPath(
      roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824).insetBy(dx: i, dy: i),
      xRadius: 190 - i, yRadius: 190 - i)
  }
  func shadow(_ offset: CGFloat, _ blur: CGFloat, _ tint: NSColor) {
    let s = NSShadow()
    s.shadowOffset = NSSize(width: 0, height: offset)
    s.shadowColor = tint
    s.shadowBlurRadius = blur * scale
    s.set()
  }
  NSGraphicsContext.saveGraphicsState()
  shadow(-18, 26, .black.withAlphaComponent(0.33))
  color(0x8a0d23).setFill()
  tile(0).fill()
  NSGraphicsContext.restoreGraphicsState()
  NSGradient(starting: color(0x9a0019), ending: color(0xff9b81))!.draw(in: tile(2), angle: 90)
  NSGradient(colors: [color(0xb00728), color(0xed1731), color(0xff583e)])!.draw(
    in: tile(9), angle: 72)
  let mark = NSBezierPath()
  let center = NSPoint(x: 466, y: 512)
  mark.appendArc(withCenter: center, radius: 278, startAngle: 39, endAngle: 321)
  mark.appendArc(withCenter: center, radius: 153, startAngle: 321, endAngle: 39, clockwise: true)
  mark.close()
  for x: CGFloat in [538, 734] {
    let bar: CGFloat = size <= 32 ? 60 : 51
    mark.appendRoundedRect(
      NSRect(x: x - 84, y: 512 - bar / 2, width: 168, height: bar), xRadius: 9, yRadius: 9)
    mark.appendRoundedRect(
      NSRect(x: x - bar / 2, y: 428, width: bar, height: 168), xRadius: 9, yRadius: 9)
  }
  NSGraphicsContext.saveGraphicsState()
  shadow(-12, 13, color(0x79001e).withAlphaComponent(0.6))
  color(0xffc3b9).setFill()
  mark.fill()
  NSGraphicsContext.restoreGraphicsState()
  var shift = AffineTransform()
  shift.translate(x: 0, y: 6)
  mark.transform(using: shift)
  NSGradient(starting: color(0xffebe4), ending: .white)!.draw(in: mark, angle: 90)
  NSGraphicsContext.restoreGraphicsState()
  return bitmap.representation(using: .png, properties: [:])!
}
let path = URL(fileURLWithPath: "build/DevCpp.iconset")
try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
for n in [16, 32, 128, 256, 512] {
  for factor in [1, 2] {
    try draw(n * factor).write(
      to: path.appendingPathComponent("icon_\(n)x\(n)\(factor == 2 ? "@2x" : "").png"))
  }
}
