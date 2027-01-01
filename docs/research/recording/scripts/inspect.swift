// Decodes every frame with AVAssetReader and reads the time strip drawn by fixture.
// Usage: inspect <movie> <scale> [--end <code ms>] [--png <seconds,...> <dir>] [--trace]
// scale is pixels per point; the strip sits 20 points in from the left and 26 points up from the bottom.
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let url = URL(fileURLWithPath: args[1])
let scale = Double(args[2])!
func option(_ name: String) -> Int? { args.firstIndex(of: name) }
let pngTimes = option("--png").map { args[$0 + 1].split(separator: ",").map { Double($0)! } } ?? []
let pngDirectory = option("--png").map { args[$0 + 2] } ?? ""
let trace = option("--trace") != nil
let end = option("--end").map { Int(args[$0 + 1])! }

func decode(_ buffer: CVPixelBuffer) -> Int? {
  let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
  let stride = CVPixelBufferGetBytesPerRow(buffer), height = CVPixelBufferGetHeight(buffer), width = CVPixelBufferGetWidth(buffer)
  let y = height - Int(20 * scale)
  var bits: [Bool] = []
  for i in 0..<40 {
    let x = Int((20 + (Double(i) + 0.5) * 12) * scale)
    guard y >= 0, x < width else { return nil }
    let value = Int(base[y * stride + x * 4 + 1])
    if value > 90 && value < 165 { return nil }
    bits.append(value >= 165)
  }
  let code = bits[0..<32].reduce(UInt32(0)) { $0 << 1 | ($1 ? 1 : 0) }
  let sum = bits[32..<40].reduce(UInt8(0)) { $0 << 1 | ($1 ? 1 : 0) }
  let expected = UInt8(truncatingIfNeeded: (code & 0xff) &+ (code >> 8 & 0xff) &+ (code >> 16 & 0xff) &+ (code >> 24) &+ 0x5a)
  return sum == expected ? Int(code) : nil
}
func luminance(_ buffer: CVPixelBuffer) -> Int {
  let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
  let stride = CVPixelBufferGetBytesPerRow(buffer), height = CVPixelBufferGetHeight(buffer), width = CVPixelBufferGetWidth(buffer)
  var total = 0, count = 0
  for y in Swift.stride(from: 0, to: height, by: 37) { for x in Swift.stride(from: 0, to: width, by: 41) { total += Int(base[y * stride + x * 4 + 1]); count += 1 } }
  return total / count
}
func save(_ buffer: CVPixelBuffer, _ path: String) {
  let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
  let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
  CGImageDestinationAddImage(destination, context.makeImage()!, nil)
  CGImageDestinationFinalize(destination)
}

let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
let asset = AVURLAsset(url: url)
do {
  let duration = try await asset.load(.duration).seconds
  guard let track = try await asset.loadTracks(withMediaType: .video).first else { print("NO VIDEO TRACK, \(bytes) bytes"); exit(1) }
  let (size, rate, bitrate) = try await track.load(.naturalSize, .nominalFrameRate, .estimatedDataRate)
  let reader = try AVAssetReader(asset: asset)
  let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
  reader.add(output)
  reader.startReading()
  var frames = 0, unique = Set<Int>(), last: (pts: Double, code: Int?) = (0, nil), lastCode: Int?, longest = 0.0, previous = -1.0, unread = 0
  var pending = pngTimes.sorted(), held: CVPixelBuffer?
  while let sample = output.copyNextSampleBuffer() {
    guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
    while let next = pending.first, pts > next, let shown = held {
      CVPixelBufferLockBaseAddress(shown, .readOnly)
      save(shown, "\(pngDirectory)/\(url.deletingPathExtension().lastPathComponent)-\(next).png")
      CVPixelBufferUnlockBaseAddress(shown, .readOnly)
      pending.removeFirst()
    }
    let code = decode(buffer)
    if let code { unique.insert(code); lastCode = code } else { unread += 1 }
    if previous >= 0 { longest = max(longest, pts - previous) }
    if trace && (previous < 0 || pts - previous > 0.25 || (code == nil) != (last.code == nil)) { print(String(format: "  pts %.3f gap %.3f code %@ luma %d", pts, pts - max(previous, 0), code.map(String.init) ?? "unreadable", luminance(buffer))) }
    previous = pts
    last = (pts, code)
    frames += 1
    CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
    held = buffer
  }
  if let held, !pending.isEmpty { CVPixelBufferLockBaseAddress(held, .readOnly); for time in pending { save(held, "\(pngDirectory)/\(url.deletingPathExtension().lastPathComponent)-\(time).png") }; CVPixelBufferUnlockBaseAddress(held, .readOnly) }
  print(String(format: "%@ %dx%d duration %.3f lastPTS %.3f frames %d unique %d unread %d nominal %.1f fps longestGap %.3f s %d bytes %.2f Mbit/s status %@ %@", url.lastPathComponent, Int(size.width), Int(size.height), duration, last.pts, frames, unique.count, unread, rate, longest, bytes, bitrate / 1e6, reader.status == .completed ? "COMPLETED" : "FAILED", reader.error.map { "\($0)" } ?? ""))
  if let end, let lastCode { print(String(format: "  last frame drawn %.3f s before the end mark", Double(end - lastCode) / 1000)) }
} catch { print("UNREADABLE \(bytes) bytes: \((error as NSError).domain) \((error as NSError).code) \(error.localizedDescription)"); exit(1) }
