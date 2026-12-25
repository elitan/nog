// Draws the app icon: swift icon.swift <output.iconset>
import AppKit

let out = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: rgb, components: [r, g, b, a])! }

func draw(_ px: Int) -> Data {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)

    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10 * CGFloat(px) / 1024), blur: 24 * CGFloat(px) / 1024, color: color(0, 0, 0, 0.35))
    c.addPath(shape); c.setFillColor(color(0.03, 0.035, 0.07)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(shape); c.clip()
    let sky = CGGradient(colorsSpace: rgb, colors: [color(0.03, 0.035, 0.08), color(0.10, 0.10, 0.27), color(0.24, 0.17, 0.42)] as CFArray, locations: [0, 0.55, 1])!
    c.drawLinearGradient(sky, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    func glow(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        c.saveGState()
        c.translateBy(x: 512, y: 80); c.scaleBy(x: w, y: h)
        let grad = CGGradient(colorsSpace: rgb, colors: [color(r, g, b, a), color(r, g, b, a * 0.45), color(r, g, b, 0)] as CFArray, locations: [0, 0.45, 1])!
        c.drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        c.restoreGState()
    }
    glow(0.93, 0.33, 0.45, 0.95, 640, 430)
    glow(1.0, 0.62, 0.36, 1.0, 460, 230)

    // Crescent: a disc minus a second disc shifted up and right.
    let moon = CGPath(ellipseIn: CGRect(x: 328, y: 342, width: 400, height: 400), transform: nil)
    let bite = CGPath(ellipseIn: CGRect(x: 450, y: 420, width: 360, height: 360), transform: nil)
    c.addPath(moon.subtracting(bite)); c.setFillColor(color(1, 0.975, 0.95)); c.fillPath()

    c.addPath(shape); c.setStrokeColor(color(1, 1, 1, 0.14)); c.setLineWidth(6); c.strokePath()
    c.restoreGState()
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try! draw(size).write(to: URL(fileURLWithPath: "\(out)/icon_\(size)x\(size).png"))
    try! draw(size * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(size)x\(size)@2x.png"))
}
