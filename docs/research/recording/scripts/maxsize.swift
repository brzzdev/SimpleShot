// Asks VideoToolbox to encode ten grey-to-black frames at each size. Usage: maxsize <h264|hevc>
import VideoToolbox
let codec = CommandLine.arguments[1] == "hevc" ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264
for (width, height) in [(3456, 2234), (4096, 2304), (4096, 2306), (4098, 2304), (4112, 2580), (5120, 2880), (6016, 3384), (7680, 4320), (8192, 4320), (8194, 4320), (2304, 4096), (2304, 4098), (4096, 4096)] {
  for software in [false, true] {
    var session: VTCompressionSession?
    let key = software ? kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder : kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder
    let status = VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height), codecType: codec, encoderSpecification: [key: !software] as CFDictionary, imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &session)
    guard let session else { print("\(width)x\(height) \(software ? "software" : "hardware"): create failed \(status)"); continue }
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
    var ok = 0, failure: OSStatus = 0, level = ""
    for i in 0..<10 {
      let result = VTCompressionSessionEncodeFrame(session, imageBuffer: buffer!, presentationTimeStamp: CMTime(value: CMTimeValue(i), timescale: 60), duration: .invalid, frameProperties: nil, infoFlagsOut: nil) { status, _, sample in
        if status == 0, sample != nil { ok += 1 } else { failure = status }
      }
      if result != 0 { failure = result }
    }
    VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
    var value: CFTypeRef?
    VTSessionCopyProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, allocator: nil, valueOut: &value)
    level = value as? String ?? "?"
    VTSessionCopyProperty(session, key: kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder, allocator: nil, valueOut: &value)
    print("\(width)x\(height) \(software ? "software" : "hardware"): \(ok)/10 frames, error \(failure), \(level), hardware \(value as? Bool ?? false)")
  }
}
