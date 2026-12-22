import AppKit

_ = NSApplication.shared
let target = CommandLine.arguments[1]
let root = URL(fileURLWithPath: CommandLine.arguments[2])
func gray(_ v: CGFloat, _ alpha: CGFloat = 1) -> NSColor { NSColor(white: v, alpha: alpha) }
func label(
  _ string: String, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat, _ color: NSColor,
  _ weight: NSFont.Weight = .regular
) {
  let text = NSAttributedString(
    string: string,
    attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
  text.draw(at: NSPoint(x: x - text.size().width / 2, y: y - text.size().height / 2))
}
func line(_ points: [NSPoint], _ color: NSColor, _ width: CGFloat) {
  let p = NSBezierPath()
  p.move(to: points.first!)
  for point in points.dropFirst() { p.line(to: point) }
  p.lineWidth = width
  p.lineCapStyle = .round
  p.lineJoinStyle = .round
  color.setStroke()
  p.stroke()
}
func render(_ name: String, _ w: Int, _ h: Int, _ draw: () -> Void) throws {
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: w * 2, pixelsHigh: h * 2, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
    bitsPerPixel: 0)!
  let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
  NSGraphicsContext.current = ctx
  ctx.cgContext.scaleBy(x: 2, y: 2)
  draw()
  NSGraphicsContext.current = nil
  bitmap.size = NSSize(width: w, height: h)
  try bitmap.representation(using: .png, properties: [:])!.write(
    to: root.appendingPathComponent(name + ".png"))
}
try render("background", 660, 422) {
  let bounds = NSRect(x: 0, y: 0, width: 660, height: 422)
  NSGradient(colors: [gray(0.055), gray(0.13), gray(0.25)])!.draw(in: bounds, angle: 72)
  for i in 0..<6 {
    let p = NSBezierPath()
    p.move(to: .init(x: -10, y: 50 + i * 9))
    p.curve(
      to: .init(x: 700, y: 312 + i * 15), controlPoint1: .init(x: 150, y: 200 + i * 8),
      controlPoint2: .init(x: 520, y: -60 + i * 12))
    gray(1, 0.06).setStroke()
    p.lineWidth = 0.8
    p.stroke()
  }
  label("Install Veyl", 30, 330, 355, .white, .semibold)
  label("Drag Veyl into Applications to get started.", 15, 330, 319, gray(0.82))
  for x in [170, 490] {
    let tile = NSBezierPath(
      roundedRect: NSRect(x: x - 72, y: 133, width: 144, height: 144), xRadius: 35, yRadius: 35)
    NSGradient(colors: [gray(1, 0.03), gray(1, 0.12)])!.draw(in: tile, angle: 75)
    gray(1, 0.17).setStroke()
    tile.stroke()
  }
  line([.init(x: 291, y: 205), .init(x: 369, y: 205)], gray(1, 0.83), 2)
  line([.init(x: 356, y: 218), .init(x: 369, y: 205), .init(x: 356, y: 192)], gray(1, 0.83), 2)
  label(
    "Open Veyl from Applications, then look for the lock in your menu bar.", 13, 330, 62, gray(0.85)
  )
  label(
    "VEYL    /    " + target.uppercased() + "    /    macOS 13+", 10, 330, 32, gray(0.65), .medium)
}
