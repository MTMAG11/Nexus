// Draws the Nexus Desk mark (three linked nodes) at every size needed.
// Usage: swift scripts/make_icons.swift <iconset dir> <extra icon dir (16, 48 and 128 px copies for the browser extension)>
import AppKit

func draw(_ size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(size)
    let rect = NSRect(x: s * 0.09, y: s * 0.09, width: s * 0.82, height: s * 0.82)
    NSGradient(colors: [NSColor(srgbRed: 0.45, green: 0.45, blue: 0.93, alpha: 1), NSColor(srgbRed: 0.18, green: 0.16, blue: 0.45, alpha: 1)])!
        .draw(in: NSBezierPath(roundedRect: rect, xRadius: s * 0.19, yRadius: s * 0.19), angle: -65)
    let points = [NSPoint(x: s * 0.31, y: s * 0.36), NSPoint(x: s * 0.70, y: s * 0.34), NSPoint(x: s * 0.50, y: s * 0.70)]
    let lines = NSBezierPath()
    lines.move(to: points[0]); lines.line(to: points[1]); lines.line(to: points[2]); lines.close()
    lines.lineWidth = s * 0.038
    lines.lineJoinStyle = .round
    NSColor.white.withAlphaComponent(0.75).setStroke()
    lines.stroke()
    for (i, p) in points.enumerated() {
        let r = s * (i == 2 ? 0.105 : 0.08)
        (i == 2 ? NSColor(srgbRed: 0.98, green: 0.66, blue: 0.25, alpha: 1) : .white).setFill()
        NSBezierPath(ovalIn: NSRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = URL(fileURLWithPath: CommandLine.arguments[1])
let ext = URL(fileURLWithPath: CommandLine.arguments[2])
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try draw(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try draw(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
for size in [16, 48, 128] { try draw(size).write(to: ext.appendingPathComponent("icon\(size).png")) }
