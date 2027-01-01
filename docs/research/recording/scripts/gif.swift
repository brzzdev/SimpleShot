// Draws an interface and encodes it with gifski, holding no frames on disk.
// Usage: gif <out.gif|none> <points wide> <points high> <scale> <fps> <seconds> [--abort <seconds>] [--stop <seconds>] [--callback] [--raw <file>] [--quality <n>] [--from <movie>] [--movie <out> <h264|hevc> <bits per second, 0 for default>]
// --abort returns 0 from the progress callback; --stop stops adding frames and finishes. --callback writes the file ourselves.
// --raw also saves the source frames as BGRA.
// none only draws, to measure the cost of drawing. --from reads frames from a movie made by --movie instead.
import AppKit
import AVFoundation
import VideoToolbox

let args = CommandLine.arguments
func option(_ name: String, _ offset: Int = 1) -> String? { args.firstIndex(of: name).map { args[$0 + offset] } }
let pointsWide = Double(args[2])!, pointsHigh = Double(args[3])!, scale = Double(args[4])!
let fps = Int(args[5])!, seconds = Double(args[6])!
let width = Int(pointsWide * scale), height = Int(pointsHigh * scale), count = Int(Double(fps) * seconds)
let quality = UInt8(option("--quality") ?? "90")!
let words = ["layout", "window", "button", "scroll", "render", "pointer", "frame", "colour", "palette", "toolbar", "sidebar", "gradient", "sample", "invoice", "draft", "harbour", "lantern", "orchard", "violet", "copper"]
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
var seed: UInt64 = 42
func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
func rgb(_ r: Double, _ g: Double, _ b: Double) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
func text(_ string: String, _ x: Double, _ y: Double, _ size: Double, _ colour: NSColor, _ weight: NSFont.Weight = .regular) {
  (string as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: colour])
}
func bitmap(_ w: Int, _ h: Int) -> CGContext { CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: info)! }
func flipped(_ context: CGContext, _ body: () -> Void) {
  context.translateBy(x: 0, y: CGFloat(context.height)); context.scaleBy(x: scale, y: -scale)
  NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
  body()
}

// Parts that do not change are drawn once; the list is one tall picture that is scrolled.
let rowHeight = 48.0, rows = 80
let listWidth = pointsWide - 250, listTop = 76.0, listHeight = pointsHigh - 106
let list = bitmap(Int(listWidth * scale), Int(rowHeight * Double(rows) * scale))
flipped(list) {
  NSColor.white.setFill(); NSRect(x: 0, y: 0, width: listWidth, height: rowHeight * Double(rows)).fill()
  let colours = [NSColor.gray, rgb(0.85, 0, 0), rgb(0, 0.2, 0.9), rgb(0, 0.5, 0.1)]
  for i in 0..<rows {
    let y = Double(i) * rowHeight
    NSColor(hue: Double(random(360)) / 360, saturation: 0.65, brightness: 0.85, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 14, y: y + 8, width: 28, height: 28)).fill()
    text("Item \(i + 1)", 54, y + 4, 13, .black, .semibold)
    var x = 54.0
    while x < listWidth - 60 { let word = words[random(words.count)]; text(word, x, y + 22, 11.5, colours[random(4)]); x += Double(word.count) * 7 + 8 }
    NSColor(white: 0.88, alpha: 1).setFill(); NSRect(x: 54, y: y + 46, width: listWidth, height: 1).fill()
  }
}
let listImage = list.makeImage()!
let back = bitmap(width, height)
flipped(back) {
  NSGradient(colors: [rgb(0.16, 0.22, 0.55), rgb(0.85, 0.45, 0.55), rgb(0.98, 0.8, 0.5)])!.draw(in: NSRect(x: 0, y: 0, width: pointsWide, height: pointsHigh), angle: 32)
  let window = NSBezierPath(roundedRect: NSRect(x: 40, y: 30, width: pointsWide - 80, height: pointsHigh - 60), xRadius: 12, yRadius: 12)
  back.saveGState()
  back.setShadow(offset: CGSize(width: 0, height: -8 * scale), blur: 24 * scale, color: NSColor.black.withAlphaComponent(0.4).cgColor)
  NSColor.white.setFill(); window.fill(); back.restoreGState()
  window.addClip()
  rgb(0.93, 0.94, 0.96).setFill(); NSRect(x: 40, y: 30, width: 170, height: pointsHigh - 60).fill()
  for i in 0..<9 {
    let y = 88 + Double(i) * 30
    if i == 2 { rgb(0.2, 0.45, 0.95).setFill(); NSBezierPath(roundedRect: NSRect(x: 50, y: y, width: 150, height: 26), xRadius: 6, yRadius: 6).fill() }
    text("Folder \(i + 1)", 62, y + 4, 13, i == 2 ? .white : .darkGray)
  }
  NSGradient(starting: NSColor(white: 0.99, alpha: 1), ending: NSColor(white: 0.91, alpha: 1))!.draw(in: NSRect(x: 40, y: 30, width: pointsWide - 80, height: 46), angle: 90)
  for (i, colour) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() { colour.setFill(); NSBezierPath(ovalIn: NSRect(x: 54 + Double(i) * 20, y: 46, width: 12, height: 12)).fill() }
  text("Sample Library", pointsWide / 2 - 50, 44, 14, .black, .semibold)
}
let backImage = back.makeImage()!

func ease(_ t: Double) -> Double { let x = min(max(t, 0), 1); return x * x * (3 - 2 * x) }
// Every 6 seconds: scroll down for 2.1 s, rest, scroll back for 1.5 s, rest, while a pointer moves.
func draw(_ i: Int, _ context: CGContext) {
  let time = Double(i) / Double(fps), t = (time / 6).truncatingRemainder(dividingBy: 1), turn = Double(Int(time / 6))
  let offset = (200 * turn + 900 * ease(t / 0.35) - 700 * ease((t - 0.55) / 0.25)).rounded()
  context.saveGState()
  context.draw(backImage, in: CGRect(x: 0, y: 0, width: width, height: height))
  context.clip(to: CGRect(x: 210 * scale, y: 30 * scale, width: listWidth * scale, height: listHeight * scale))
  let y = Double(height) - (listTop - offset) * scale - Double(listImage.height)
  context.draw(listImage, in: CGRect(x: 210 * scale, y: y, width: Double(listImage.width), height: Double(listImage.height)))
  context.restoreGState()
  context.saveGState()
  context.translateBy(x: 0, y: Double(height)); context.scaleBy(x: scale, y: -scale)
  NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
  let tip = CGPoint(x: pointsWide / 2 + pointsWide * 0.3 * sin(t * 6.28), y: pointsHigh / 2 + pointsHigh * 0.3 * sin(t * 12.56 + 0.6))
  let arrow = NSBezierPath()
  arrow.move(to: tip)
  for (x, y) in [(0.0, 17.0), (4, 13.5), (6.7, 19.5), (9.3, 18.3), (6.6, 12.5), (12, 12)] { arrow.line(to: NSPoint(x: tip.x + x, y: tip.y + y)) }
  arrow.close(); arrow.lineWidth = 2
  NSColor.white.setStroke(); arrow.stroke(); NSColor.black.setFill(); arrow.fill()
  context.restoreGState()
}

func usage() -> (cpu: Double, peak: Int, now: Int) {
  var value = rusage_info_v4()
  _ = withUnsafeMutablePointer(to: &value) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) } }
  var times = rusage(); getrusage(RUSAGE_SELF, &times)
  let cpu = Double(times.ru_utime.tv_sec + times.ru_stime.tv_sec) + Double(times.ru_utime.tv_usec + times.ru_stime.tv_usec) / 1e6
  return (cpu, Int(value.ri_lifetime_max_phys_footprint) / 1_000_000, Int(value.ri_phys_footprint) / 1_000_000)
}

let context = bitmap(width, height)
let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
let start = ContinuousClock.now
func elapsed() -> Double { let d = ContinuousClock.now - start; return Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18 }

if let movie = option("--movie") {
  let codec: AVVideoCodecType = option("--movie", 2) == "hevc" ? .hevc : .h264
  let rate = Int(option("--movie", 3)!)!
  let url = URL(fileURLWithPath: movie); try? FileManager.default.removeItem(at: url)
  let writer = try! AVAssetWriter(outputURL: url, fileType: .mp4)
  var settings: [String: Any] = [AVVideoCodecKey: codec, AVVideoWidthKey: width, AVVideoHeightKey: height]
  settings[AVVideoColorPropertiesKey] = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_IEC_sRGB, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
  if rate > 0 { settings[AVVideoCompressionPropertiesKey] = [AVVideoAverageBitRateKey: rate] }
  let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
  let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height])
  writer.add(input); precondition(writer.startWriting(), "\(writer.error!)"); writer.startSession(atSourceTime: .zero)
  for i in 0..<count {
    autoreleasepool {
      draw(i, context)
      var buffer: CVPixelBuffer?
      while !input.isReadyForMoreMediaData { usleep(500) }
      CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
      CVBufferSetAttachment(buffer!, kCVImageBufferCGColorSpaceKey, space, .shouldPropagate)
      CVPixelBufferLockBaseAddress(buffer!, [])
      let base = CVPixelBufferGetBaseAddress(buffer!)!, stride = CVPixelBufferGetBytesPerRow(buffer!)
      for y in 0..<height { memcpy(base + y * stride, pixels + y * width * 4, width * 4) }
      CVPixelBufferUnlockBaseAddress(buffer!, [])
      precondition(adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps))))
    }
  }
  input.markAsFinished()
  let done = DispatchSemaphore(value: 0); writer.finishWriting { done.signal() }; done.wait()
  let bytes = (try! FileManager.default.attributesOfItem(atPath: movie)[.size] as! Int)
  print(String(format: "movie %dx%d %d fps %.0f s: %.2f MB, %.2f Mbit/s, wall %.1f s", width, height, fps, seconds, Double(bytes) / 1e6, Double(bytes) * 8 / seconds / 1e6, elapsed()))
  exit(0)
}

// Reads frames back as sRGB, as a converter would.
final class MovieReader {
  let reader: AVAssetReader, output: AVAssetReaderTrackOutput
  init(_ path: String) {
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    reader = try! AVAssetReader(asset: asset)
    output = AVAssetReaderTrackOutput(track: asset.tracks(withMediaType: .video)[0], outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    reader.add(output); reader.startReading()
  }
  func next(into target: UnsafeMutablePointer<UInt8>) -> Bool {
    guard let sample = output.copyNextSampleBuffer(), let buffer = CMSampleBufferGetImageBuffer(sample) else { return false }
    CVPixelBufferLockBaseAddress(buffer, .readOnly); defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    let base = CVPixelBufferGetBaseAddress(buffer)!, stride = CVPixelBufferGetBytesPerRow(buffer)
    for y in 0..<height { memcpy(target + y * width * 4, base + y * stride, width * 4) }
    return true
  }
}
let movie = option("--from").map(MovieReader.init)

final class Progress { var written = 0; var limit = Int.max }
let progress = Progress()
var encoder: OpaquePointer?
if args[1] != "none" {
  var settings = GifskiSettings()
  settings.quality = quality; settings.width = UInt32(width); settings.height = UInt32(height)
  encoder = gifski_new(&settings)
  if let limit = option("--abort") { progress.limit = Int(Double(limit)! * Double(fps)) }
  gifski_set_progress_callback(encoder, { pointer in
    let progress = Unmanaged<Progress>.fromOpaque(pointer!).takeUnretainedValue()
    progress.written += 1
    return progress.written >= progress.limit ? 0 : 1
  }, Unmanaged.passUnretained(progress).toOpaque())
  if args.contains("--callback") {
    let file = fopen(args[1], "wb")!
    precondition(gifski_set_write_callback(encoder, { length, bytes, file in
      guard length > 0 else { return 0 }
      let file = file!.assumingMemoryBound(to: FILE.self)
      return fwrite(bytes!, 1, length, file) == length && fflush(file) == 0 ? 0 : 1
    }, file) == GIFSKI_OK)
  } else { precondition(gifski_set_file_output(encoder, args[1]) == GIFSKI_OK) }
}
let packed = UnsafeMutablePointer<UInt8>.allocate(capacity: width * height * 3)
let raw = option("--raw").map { fopen($0, "wb")! }
var samples: [Int] = [], result = GIFSKI_OK, added = 0
let stop = option("--stop").map { Int(Double($0)! * Double(fps)) } ?? Int.max
for i in 0..<min(count, stop) {
  let more: Bool = autoreleasepool {
    if let movie { guard movie.next(into: pixels) else { return false } } else { draw(i, context) }
    if let raw { fwrite(pixels, 1, width * height * 4, raw) }
    guard let encoder else { return true }
    for j in 0..<(width * height) { packed[j * 3] = pixels[j * 4 + 2]; packed[j * 3 + 1] = pixels[j * 4 + 1]; packed[j * 3 + 2] = pixels[j * 4] }
    result = gifski_add_frame_rgb(encoder, UInt32(i), UInt32(width), UInt32(width * 3), UInt32(height), packed, Double(i) / Double(fps))
    return result == GIFSKI_OK
  }
  if !more { break }
  added += 1
  if i % max(count / 6, 1) == 0 { samples.append(usage().now) }
}
let finish = encoder.map { gifski_finish($0) } ?? GIFSKI_OK
let used = usage()
let bytes = (try? FileManager.default.attributesOfItem(atPath: args[1])[.size] as? Int) ?? 0
print(String(format: "%@ %dx%d %d fps %d frames: %.2f MB, wall %.1f s, cpu %.1f s, peak %d MB, memory along the way %@, add %d finish %d, load %.1f", args[1] == "none" ? "draw only" : "gif", width, height, fps, added, Double(bytes) / 1e6, elapsed(), used.cpu, used.peak, samples.description, result.rawValue, finish.rawValue, { var l = [0.0, 0, 0]; getloadavg(&l, 3); return l[0] }()))
