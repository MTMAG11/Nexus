// The library's artwork for Windows, where neither AVIF nor HEVC can be counted on: JPEG stills and H.264 films, made on a Mac from the same files the other products carry.
// usage: xcrun swift Artwork/windows.swift          writes NexusWindows/Assets/art; what is there already and newer than its source is kept
import AVFoundation; import ImageIO; import UniformTypeIdentifiers
let from = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Shared/Sources/NexusArt"), to = URL(fileURLWithPath: "NexusWindows/Assets/art"), fm = FileManager.default
try fm.createDirectory(at: to, withIntermediateDirectories: true)
func date(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
func jpeg(_ a: URL, _ b: URL, _ q: Double) { guard let s = CGImageSourceCreateWithURL(a as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil), let d = CGImageDestinationCreateWithURL(b as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { fatalError(a.path) }; CGImageDestinationAddImage(d, i, [kCGImageDestinationLossyCompressionQuality: q] as CFDictionary); guard CGImageDestinationFinalize(d) else { fatalError(b.path) } }
func film(_ a: URL, _ b: URL) async throws {
    let asset = AVURLAsset(url: a), track = try await asset.loadTracks(withMediaType: .video)[0], size = try await track.load(.naturalSize); try? fm.removeItem(at: b)
    let r = try AVAssetReader(asset: asset), o = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]); r.add(o)
    let w = try AVAssetWriter(outputURL: b, fileType: .mp4); w.shouldOptimizeForNetworkUse = true
    let i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height), AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: b.lastPathComponent.hasPrefix("live-") ? 270_000 : 520_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264MainAutoLevel, AVVideoMaxKeyFrameIntervalKey: 240]]); w.add(i)
    r.startReading(); w.startWriting(); w.startSession(atSourceTime: .zero)
    while let s = o.copyNextSampleBuffer() { while !i.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }; i.append(s) }
    i.markAsFinished(); await w.finishWriting(); guard w.status == .completed else { throw w.error! }
}
var n = 0
for case let u as URL in fm.enumerator(at: from, includingPropertiesForKeys: nil)! {
    let name = u.deletingPathExtension().lastPathComponent
    if u.pathExtension == "avif", name.hasSuffix("-still") || name.hasSuffix("-wide") { let b = to.appendingPathComponent(name + ".jpg"); if date(b) < date(u) { jpeg(u, b, name.hasPrefix("live-") ? 0.6 : name.hasSuffix("-wide") ? 0.66 : 0.78); n += 1 } }
    if u.pathExtension == "mp4" { let b = to.appendingPathComponent(name + ".mp4"); if date(b) < date(u) { try await film(u, b); n += 1 } }
}
print("\(n) files written")
