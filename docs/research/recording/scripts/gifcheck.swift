// Usage: gifcheck <gif>... Counts the frames ImageIO decodes, and the length they play for.
import Foundation
import ImageIO
for path in CommandLine.arguments.dropFirst() {
  guard let data = FileManager.default.contents(atPath: path) else { print("\(path): no file"); continue }
  guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { print("\(path): \(data.count) bytes, ImageIO cannot open it"); continue }
  var decoded = 0, seconds = 0.0
  for i in 0..<CGImageSourceGetCount(source) {
    autoreleasepool {
      guard let image = CGImageSourceCreateImageAtIndex(source, i, [kCGImageSourceShouldCacheImmediately: true, kCGImageSourceShouldCache: false] as CFDictionary), image.dataProvider?.data != nil else { return }
      decoded += 1
      let gif = (CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
      seconds += gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0
    }
  }
  print("\(path): \(data.count) bytes, \(decoded) of \(CGImageSourceGetCount(source)) frames decode, \(seconds) s, status \(CGImageSourceGetStatus(source).rawValue), ends with trailer \(data.last == 0x3b)")
}
