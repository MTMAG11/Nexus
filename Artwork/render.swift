// swift Artwork/render.swift <out folder> [w h frames samples] scene...      draws <scene>-<frame>.png for each
import Foundation; import Metal; import CoreGraphics; import ImageIO
setvbuf(stdout, nil, _IOLBF, 0)
let here = URL(fileURLWithPath: ProcessInfo.processInfo.environment["ART"] ?? FileManager.default.currentDirectoryPath + "/Artwork"), a = Array(CommandLine.arguments.dropFirst())
let out = URL(fileURLWithPath: a[0]), W = Int(a[1])!, H = Int(a[2])!, F = Int(a[3])!, N = Float(a[4])!, only = a.dropFirst(5)
let device = MTLCreateSystemDefaultDevice()!, queue = device.makeCommandQueue()!
let files = try FileManager.default.contentsOfDirectory(atPath: here.appendingPathComponent("scenes").path).filter { $0.hasSuffix(".metal") && $0 != "lib.metal" }.sorted()
let lib = try String(contentsOf: here.appendingPathComponent("scenes/lib.metal"), encoding: .utf8)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let still = ProcessInfo.processInfo.environment["AT"].flatMap(Float.init)
for f in files {
    let text = try String(contentsOf: here.appendingPathComponent("scenes/\(f)"), encoding: .utf8)
    let names = text.matches(of: #/(?m)^SCENE\((\w+)\)/#).map { String($0.1) }.filter { only.isEmpty || only.contains($0) || only.contains(String(f.dropLast(6))) }
    if names.isEmpty { continue }
    let l: MTLLibrary
    do { l = try device.makeLibrary(source: lib + "\n" + text, options: nil) } catch { print("\(f): \(error)".prefix(3000)); exit(1) }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: W, height: H, mipmapped: false); d.usage = [.shaderWrite]; d.storageMode = .shared
    for n in names {
        let p = try device.makeComputePipelineState(function: l.makeFunction(name: "k_" + n)!), t0 = Date()
        for i in 0..<F {
            let tex = device.makeTexture(descriptor: d)!; var u = SIMD4<Float>(still ?? Float(i) / Float(F), N, 1, 0)
            // In bands, so one heavy picture never holds the screen up.
            let c = queue.makeCommandBuffer()!, e = c.makeComputeCommandEncoder()!; e.setComputePipelineState(p); e.setTexture(tex, index: 0); e.setBytes(&u, length: 16, index: 0)
            e.dispatchThreads(MTLSize(width: W, height: H, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1)); e.endEncoding(); c.commit(); c.waitUntilCompleted()
            if let x = c.error { print("\(n): \(x.localizedDescription)"); exit(1) }
            var b = [UInt8](repeating: 0, count: W * H * 4); tex.getBytes(&b, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
            let g = CGDataProvider(data: Data(b) as CFData)!, im = CGImage(width: W, height: H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: g, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
            let o = CGImageDestinationCreateWithURL(out.appendingPathComponent(String(format: "%@-%03d.png", n, i)) as CFURL, "public.png" as CFString, 1, nil)!; CGImageDestinationAddImage(o, im, nil); CGImageDestinationFinalize(o)
        }
        print("\(n) \(F) frames \(String(format: "%.1f", Date().timeIntervalSince(t0))) s")
    }
}
