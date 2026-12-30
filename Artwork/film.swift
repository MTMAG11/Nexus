// Turns the packed loops into films for the iPhone and the Mac, whose hardware plays HEVC for next to nothing.
//   film <folder of .avif> <out folder> [names...]
import AVFoundation
import ImageIO
let a = CommandLine.arguments, from = URL(fileURLWithPath: a[1]), to = URL(fileURLWithPath: a[2]), only = Set(a.dropFirst(3))
try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
func frames(_ folder: URL, _ name: String, _ quality: Double = 0.6) throws {
    let list = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).sorted { $0.path < $1.path }, w = 800, h = 320, out = to.appendingPathComponent(name + ".mp4"); try? FileManager.default.removeItem(at: out)
    let writer = try AVAssetWriter(outputURL: out, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: w, AVVideoHeightKey: h,
        AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        AVVideoCompressionPropertiesKey: [AVVideoQualityKey: quality, AVVideoMaxKeyFrameIntervalKey: 60, AVVideoAllowFrameReorderingKey: true] as [String: Any]])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
    writer.add(input); writer.startWriting(); writer.startSession(atSourceTime: .zero)
    for (i, u) in list.enumerated() { try autoreleasepool {
        while !input.isReadyForMoreMediaData { usleep(1000) }
        var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &b); CVPixelBufferLockBaseAddress(b!, [])
        let c = CGContext(data: CVPixelBufferGetBaseAddress(b!), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b!), space: CGColorSpace(name: CGColorSpace.itur_709)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let picture = CGImageSourceCreateImageAtIndex(s, 0, nil) else { throw CocoaError(.fileReadCorruptFile) }
        c.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h)); CVPixelBufferUnlockBaseAddress(b!, [])
        adaptor.append(b!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 15))
    } }
    input.markAsFinished(); writer.endSession(atSourceTime: CMTime(value: CMTimeValue(list.count), timescale: 15))
    let done = DispatchSemaphore(value: 0); writer.finishWriting { done.signal() }; done.wait()
    let size = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int ?? 0)!; if size > 420_000, quality > 0.4 { return try frames(folder, name, quality - 0.1) }      // fine stripes that all move
    print(name, list.count, (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int ?? 0)! / 1024, "KB", writer.status == .completed ? "" : "FAILED \(writer.error!)")
}
for f in try FileManager.default.contentsOfDirectory(at: from, includingPropertiesForKeys: nil).sorted(by: { $0.path < $1.path }) {
    let name = f.deletingPathExtension().lastPathComponent
    if f.hasDirectoryPath, only.isEmpty || only.contains(name) { try frames(f, name); continue }      // a folder of pictures (living.py), fifteen a second
    guard f.pathExtension == "avif", !name.hasSuffix("-still"), !name.hasSuffix("-wide"), only.isEmpty || only.contains(name), let s = CGImageSourceCreateWithURL(f as CFURL, nil) else { continue }
    let w = 800, h = 320, n = CGImageSourceGetCount(s), out = to.appendingPathComponent(name + ".mp4"); try? FileManager.default.removeItem(at: out)
    // Loops made by the painter run at ten pictures a second, the others at fifteen; the file says so, whatever name ImageIO gives the key.
    let avis = (CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any])?[kCGImagePropertyAVISDictionary] as? [String: Any]
    let step = avis?.first { $0.key.hasSuffix("DelayTime") && !$0.key.hasPrefix("Unclamped") }?.value as? Double ?? 0.0667, fps = Int32((1 / max(step, 0.01)).rounded())
    let writer = try AVAssetWriter(outputURL: out, fileType: .mp4)
    let small = (CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any])?[kCGImagePropertyPixelWidth] as? Int ?? w < 400
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: w, AVVideoHeightKey: h,
        AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        AVVideoCompressionPropertiesKey: [AVVideoQualityKey: small ? 0.68 : 0.66, AVVideoMaxKeyFrameIntervalKey: 60, AVVideoAllowFrameReorderingKey: true] as [String: Any]])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
    writer.add(input); writer.startWriting(); writer.startSession(atSourceTime: .zero)
    for i in 0..<n {
        while !input.isReadyForMoreMediaData { usleep(1000) }
        var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &b); CVPixelBufferLockBaseAddress(b!, [])
        let c = CGContext(data: CVPixelBufferGetBaseAddress(b!), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b!), space: CGColorSpace(name: CGColorSpace.itur_709)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        c.interpolationQuality = small ? .none : .high; c.draw(CGImageSourceCreateImageAtIndex(s, i, nil)!, in: CGRect(x: 0, y: 0, width: w, height: h)); CVPixelBufferUnlockBaseAddress(b!, [])
        adaptor.append(b!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
    }
    input.markAsFinished(); writer.endSession(atSourceTime: CMTime(value: CMTimeValue(n), timescale: fps))
    let done = DispatchSemaphore(value: 0); writer.finishWriting { done.signal() }; done.wait()
    print(name, n, (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int ?? 0)! / 1024, "KB", writer.status == .completed ? "" : "FAILED \(writer.error!)")
}
