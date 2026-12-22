import AppKit

let root = URL(fileURLWithPath: "Sources/Brand.xcassets")
let output = root.appendingPathComponent("VeylMark.appiconset")
let info: [String: Any] = ["author": "xcode", "version": 1]
func save(_ object: [String: Any], _ folder: URL) throws {
  try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(
    to: folder.appendingPathComponent("Contents.json"))
}
try save(["info": info], root)
var images = [[String: String]]()
func rgb(_ n: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(n >> 16) / 255, green: CGFloat((n >> 8) & 255) / 255,
    blue: CGFloat(n & 255) / 255, alpha: 1)
}
var rendered = Set<Int>()
for base in [16, 32, 128, 256, 512] {
  for factor in 1...2 {
    let size = base * factor
    let name = "Mark-\(size).png"
    images.append([
      "filename": name, "size": "\(base)x\(base)", "scale": "\(factor)x", "idiom": "mac",
    ])
    // Some Retina and standard slots use the same pixel dimensions.
    guard rendered.insert(size).inserted else { continue }
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.clear(CGRect(x: 0, y: 0, width: size, height: size))
    let scale = CGFloat(size) / 100
    ctx.cgContext.scaleBy(x: scale, y: scale)
    let tile = NSBezierPath(
      roundedRect: CGRect(x: 9, y: 9, width: 82, height: 82), xRadius: 19, yRadius: 19)
    NSGradient(colors: [rgb(0x090909), rgb(0x191919), rgb(0x484848)])!.draw(in: tile, angle: 115)
    tile.lineWidth = 1
    NSColor.white.withAlphaComponent(0.28).setStroke()
    tile.stroke()

    // Two folded silver wings form a V and the point of a shield.
    func facet(_ points: [(CGFloat, CGFloat)], _ colors: [Int], _ angle: CGFloat) {
      let path = NSBezierPath()
      path.move(to: CGPoint(x: points[0].0, y: points[0].1))
      for (x, y) in points.dropFirst() { path.line(to: CGPoint(x: x, y: y)) }
      path.close()
      NSGradient(colors: colors.map(rgb))!.draw(in: path, angle: angle)
    }
    facet([(23, 68), (39, 72), (57, 37), (50, 23), (33, 41)], [0x777777, 0xffffff], 110)
    facet([(50, 23), (42, 38), (61, 72), (77, 68), (67, 41)], [0xb0b0b0, 0xffffff, 0xd4d4d4], 65)
    facet([(50, 23), (67, 41), (77, 68)], [0x696969, 0xeeeeee], 80)
    facet([(23, 68), (33, 41), (50, 23)], [0x555555, 0xbfbfbf], 105)
    NSGraphicsContext.current = nil
    try rep.representation(using: .png, properties: [:])!.write(
      to: output.appendingPathComponent(name))
  }
}
try save(["info": info, "images": images], output)
