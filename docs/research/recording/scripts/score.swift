// Composites every frame with ImageIO and compares it with the raw BGRA frames. Usage: score <raw> <w> <h> <n> <file> [crop.png frame x y w h]
import AppKit
let a = CommandLine.arguments, w = Int(a[2])!, h = Int(a[3])!, n = Int(a[4])!
let raw = fopen(a[1], "rb")!, source = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[5]) as CFURL, nil)!
let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
let p = c.data!.assumingMemoryBound(to: UInt8.self), r = UnsafeMutablePointer<UInt8>.allocate(capacity: w * h * 4)
var sum = 0.0, worst = Double.infinity
let found = CGImageSourceGetCount(source)
for i in 0..<min(n, found) {
  autoreleasepool {
    fread(r, 1, w * h * 4, raw)
    let image = CGImageSourceCreateImageAtIndex(source, i, nil)!
    precondition(image.width == w && image.height == h)
    c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var e = 0
    for j in 0..<(w * h) { for k in 0..<3 { let d = Int(p[j * 4 + k]) - Int(r[j * 4 + k]); e += d * d } }
    let psnr = 10 * log10(255.0 * 255 * Double(w * h * 3) / Double(max(e, 1)))
    sum += min(psnr, 99); worst = min(worst, psnr)
    if a.count > 6, Int(a[7]) == i {
      let crop = c.makeImage()!.cropping(to: CGRect(x: Int(a[8])!, y: Int(a[9])!, width: Int(a[10])!, height: Int(a[11])!))!
      try! NSBitmapImageRep(cgImage: crop).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[6]))
    }
  }
}
print(String(format: "%@: %d frames, mean PSNR %.1f dB, worst %.1f", (a[5] as NSString).lastPathComponent, found, sum / Double(min(n, found)), worst))
