// Nexus's mark as a Windows icon (several sizes in one .ico) and a picture for reminders. usage: xcrun swift Artwork/windows-icon.swift
import AppKit
func draw(_ n: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!, s = CGFloat(n)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); let c = NSGraphicsContext.current!.cgContext; func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x / 1024 * s, y: s - y / 1024 * s) }
    c.addPath(CGPath(roundedRect: CGRect(x: s * 0.03, y: s * 0.03, width: s * 0.94, height: s * 0.94), cornerWidth: s * 0.21, cornerHeight: s * 0.21, transform: nil)); c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [CGColor(red: 0.478, green: 0.424, blue: 0.961, alpha: 1), CGColor(red: 0.29, green: 0.235, blue: 0.753, alpha: 1)] as CFArray, locations: nil)!, start: CGPoint(x: 0, y: s), end: .zero, options: [])
    c.setStrokeColor(CGColor(red: 0.81, green: 0.784, blue: 1, alpha: 1)); c.setLineWidth(max(1.2, s * 54 / 1024)); c.setLineJoin(.round); c.move(to: p(512, 306)); c.addLine(to: p(296, 690)); c.addLine(to: p(728, 690)); c.closePath(); c.strokePath()
    for (x, y, q, col) in [(296, 690, 104, CGColor.white), (728, 690, 104, .white), (512, 306, 112, CGColor(red: 1, green: 0.627, blue: 0.302, alpha: 1))] as [(CGFloat, CGFloat, CGFloat, CGColor)] { c.setFillColor(col); let o = p(x, y), k = q / 1024 * s * (n < 40 ? 1.15 : 1); c.fillEllipse(in: CGRect(x: o.x - k, y: o.y - k, width: 2 * k, height: 2 * k)) }
    return r.representation(using: .png, properties: [:])!
}
let sizes = [16, 20, 24, 32, 40, 48, 64, 256], all = sizes.map(draw); var d = Data([0, 0, 1, 0, UInt8(sizes.count), 0]), at = 6 + 16 * sizes.count
func le(_ v: Int, _ n: Int) -> Data { Data((0..<n).map { UInt8(v >> (8 * $0) & 255) }) }
for (n, p) in zip(sizes, all) { d += Data([UInt8(n % 256), UInt8(n % 256), 0, 0, 1, 0, 32, 0]) + le(p.count, 4) + le(at, 4); at += p.count }
for p in all { d += p }
try d.write(to: URL(fileURLWithPath: "NexusWindows/Assets/nexus.ico")); try all.last!.write(to: URL(fileURLWithPath: "NexusWindows/Assets/nexus.png"))
