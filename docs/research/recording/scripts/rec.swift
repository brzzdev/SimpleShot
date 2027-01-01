// Records a window or display and runs a list of steps while it does, logging every callback.
// Usage: rec <out> <filter> <codec> <fps> <step>...
// filter: window:<title> | others:<title> | others-wallpaper:<title> | display:<id>
// others excludes every window but the title from a display filter, and crops with sourceRect.
// WRITER=<seconds> in the environment writes the file with AVAssetWriter in this process instead, with
// that movieFragmentInterval (0 for none).
// Steps: sleep:<s> | fix:<fixture command> | sh:<command> | ax:<title> | follow | refilter | list:<title> | windows | counts | stop
import AppKit
import AVFoundation
@preconcurrency import ScreenCaptureKit

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
let out = URL(fileURLWithPath: args[1])
let filterParts = args[2].split(separator: ":", maxSplits: 1).map(String.init)
let codec: AVVideoCodecType = args[3] == "hevc" ? .hevc : .h264
let fps = Int32(args[4])!
let steps = Array(args[5...])
let started = Date()
func log(_ text: String) {
  let now = Date()
  print(String(format: "%7.3f %u %@", now.timeIntervalSince(started), UInt32(truncatingIfNeeded: UInt64(now.timeIntervalSince1970 * 1000)), text))
}

final class Watcher: NSObject, SCStreamDelegate, SCRecordingOutputDelegate, SCStreamOutput {
  nonisolated(unsafe) var counts: [Int: Int] = [:]
  nonisolated(unsafe) var finished = false
  func stream(_ stream: SCStream, didStopWithError error: any Error) { let e = error as NSError; log("stream didStopWithError \(e.domain) \(e.code) \(e.localizedDescription)") }
  func streamDidBecomeActive(_ stream: SCStream) { log("streamDidBecomeActive") }
  func streamDidBecomeInactive(_ stream: SCStream) { log("streamDidBecomeInactive") }
  func recordingOutputDidStartRecording(_ output: SCRecordingOutput) { log("recording didStart") }
  func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: any Error) { let e = error as NSError; log("recording didFail \(e.domain) \(e.code) \(e.localizedDescription) underlying \(e.userInfo[NSUnderlyingErrorKey] ?? "none")"); finished = true }
  func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) { log("recording didFinish duration \(output.recordedDuration.seconds) bytes \(output.recordedFileSize)"); finished = true }
  func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
    guard type == .screen, let info = (CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first, let status = info[.status] as? Int else { return }
    counts[status, default: 0] += 1
  }
}

final class FileWriter: NSObject, SCStreamOutput {
  let writer: AVAssetWriter, input: AVAssetWriterInput
  nonisolated(unsafe) var began = false, appended = 0, dropped = 0, lastPTS = CMTime.invalid
  init(width: Int, height: Int, fragment: Double) throws {
    writer = try AVAssetWriter(outputURL: out, fileType: out.pathExtension == "mov" ? .mov : .mp4)
    if fragment > 0 { writer.movieFragmentInterval = CMTime(seconds: fragment, preferredTimescale: 600) }
    input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: codec, AVVideoWidthKey: width, AVVideoHeightKey: height])
    input.expectsMediaDataInRealTime = true
    writer.add(input)
  }
  func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
    guard type == .screen, CMSampleBufferGetImageBuffer(buffer) != nil else { return }
    let pts = CMSampleBufferGetPresentationTimeStamp(buffer)
    if !began { began = true; writer.startWriting(); writer.startSession(atSourceTime: pts); log("writer started") }
    if lastPTS.isValid, (pts - lastPTS).seconds > 0.25 { log("writer gap \((pts - lastPTS).seconds) s") }
    lastPTS = pts
    if writer.status == .failed { log("writer failed \(writer.error!)"); return }
    if input.isReadyForMoreMediaData { input.append(buffer); appended += 1 } else { dropped += 1 }
  }
  func finish() async { input.markAsFinished(); await writer.finishWriting(); log("writer finished status \(writer.status.rawValue) appended \(appended) dropped \(dropped)") }
}

func content() async throws -> SCShareableContent { try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) }
func find(_ title: String, _ content: SCShareableContent) -> SCWindow? { content.windows.first { $0.title == title } }

func makeFilter(_ content: SCShareableContent) throws -> (SCContentFilter, CGRect?, SCDisplay?) {
  let name = filterParts[1]
  switch filterParts[0] {
  case "window":
    guard let window = find(name, content) else { throw CocoaError(.fileNoSuchFile) }
    return (SCContentFilter(desktopIndependentWindow: window), nil, nil)
  case "display":
    let display = content.displays.first { $0.displayID == UInt32(name) }!
    return (SCContentFilter(display: display, excludingWindows: []), nil, display)
  default:
    guard let window = find(name, content) else { throw CocoaError(.fileNoSuchFile) }
    let display = content.displays.first { $0.frame.contains(CGPoint(x: window.frame.midX, y: window.frame.midY)) }!
    let keepWallpaper = filterParts[0] == "others-wallpaper"
    let others = content.windows.filter { $0.windowID != window.windowID && !(keepWallpaper && $0.title == "Wallpaper") && !(keepWallpaper && $0.windowLayer <= Int(CGWindowLevelForKey(.desktopWindow))) }
    let filter = SCContentFilter(display: display, excludingWindows: others)
    filter.includeMenuBar = false
    return (filter, window.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY), display)
  }
}

let configuration = SCStreamConfiguration()
func configure(_ rect: CGRect?, _ filter: SCContentFilter) {
  let scale = CGFloat(filter.pointPixelScale)
  let size = rect?.size ?? filter.contentRect.size
  if let rect { configuration.sourceRect = rect }
  configuration.width = Int(size.width * scale)
  configuration.height = Int(size.height * scale)
  configuration.minimumFrameInterval = CMTime(value: 1, timescale: fps)
  configuration.showsCursor = false
  configuration.queueDepth = 6
}

Task {
  do {
    let first = try await content()
    let (filter, rect, _) = try makeFilter(first)
    configure(rect, filter)
    log("size \(configuration.width)x\(configuration.height) scale \(filter.pointPixelScale) style \(filter.style.rawValue)")
    let watcher = Watcher()
    let stream = SCStream(filter: filter, configuration: configuration, delegate: watcher)
    try stream.addStreamOutput(watcher, type: .screen, sampleHandlerQueue: DispatchQueue(label: "frames"))
    let recordingConfiguration = SCRecordingOutputConfiguration()
    recordingConfiguration.outputURL = out
    recordingConfiguration.videoCodecType = codec
    recordingConfiguration.outputFileType = out.pathExtension == "mov" ? .mov : .mp4
    var fileWriter: FileWriter?
    if let fragment = ProcessInfo.processInfo.environment["WRITER"] {
      fileWriter = try FileWriter(width: configuration.width, height: configuration.height, fragment: Double(fragment)!)
      try stream.addStreamOutput(fileWriter!, type: .screen, sampleHandlerQueue: DispatchQueue(label: "writer"))
    } else {
      try stream.addRecordingOutput(SCRecordingOutput(configuration: recordingConfiguration, delegate: watcher))
    }
    try await stream.startCapture()
    log("startCapture returned")
    for step in steps {
      let parts = step.split(separator: ":", maxSplits: 1).map(String.init)
      switch parts[0] {
      case "sleep": try await Task.sleep(for: .seconds(Double(parts[1])!))
      case "fix":
        let handle = FileHandle(forWritingAtPath: "/tmp/fixture.fifo")!
        handle.write(Data((parts[1] + "\n").utf8))
        handle.closeFile()
        log("fixture \(parts[1])")
      case "sh":
        log("run \(parts[1])")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", parts[1]]
        try process.run()
      case "follow":
        let now = try await content()
        let (_, rect, _) = try makeFilter(now)
        configuration.sourceRect = rect!
        do { try await stream.updateConfiguration(configuration); log("follow \(rect!) ok") } catch { log("follow failed \(error)") }
      case "refilter":
        let now = try await content()
        let (filter, _, _) = try makeFilter(now)
        do { try await stream.updateContentFilter(filter); log("refilter ok") } catch { log("refilter failed \(error)") }
      case "list":
        let now = try await content()
        if let window = find(parts[1], now) { log("list \(parts[1]): present id \(window.windowID) onScreen \(window.isOnScreen) active \(window.isActive) frame \(window.frame)") } else { log("list \(parts[1]): absent from SCShareableContent") }
        let info = (CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []).first { $0[kCGWindowName as String] as? String == parts[1] }
let owner = (info?[kCGWindowOwnerPID as String] as? pid_t).flatMap { NSRunningApplication(processIdentifier: $0) }
        log("  CGWindowList \(info.map { entry in entry.keys.sorted().filter { $0 != "kCGWindowBounds" && $0 != "kCGWindowName" }.map { "\($0.dropFirst(9))=\(entry[$0]!)" }.joined(separator: " ") } ?? "absent"), app isHidden \(owner.map { "\($0.isHidden)" } ?? "unknown")")
      case "ax":  // needs the Accessibility permission
        let pid = (CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []).first { $0[kCGWindowName as String] as? String == parts[1] }?[kCGWindowOwnerPID as String] as? pid_t
        var value: CFTypeRef?
        let status = pid.map { AXUIElementCopyAttributeValue(AXUIElementCreateApplication($0), kAXWindowsAttribute as CFString, &value) }
        let found = (value as? [AXUIElement] ?? []).map { element in
          var title: CFTypeRef?, minimised: CFTypeRef?
          AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &title)
          AXUIElementCopyAttributeValue(element, kAXMinimizedAttribute as CFString, &minimised)
          return "\(title as? String ?? "?") minimised=\(minimised as? Bool ?? false)"
        }
        log("  AX windows status \(status?.rawValue ?? -1): \(found)")
      case "windows":
        for window in try await content().windows where window.isOnScreen { log("  window \(window.windowID) layer \(window.windowLayer) \(window.owningApplication.map { "\($0.applicationName)/\($0.bundleIdentifier)" } ?? "?") '\(window.title ?? "")' \(window.frame)") }
      case "counts": log("frame statuses \(watcher.counts)")
      case "stop": do { try await stream.stopCapture(); log("stopCapture returned") } catch { log("stopCapture failed \(error)") }
        if let fileWriter { await fileWriter.finish(); watcher.finished = true }
      default: log("unknown step \(step)")
      }
    }
    for _ in 0..<50 where !watcher.finished { try await Task.sleep(for: .milliseconds(100)) }
    log("done finished=\(watcher.finished) statuses \(watcher.counts)")
    exit(0)
  } catch { log("error \(error)"); exit(1) }
}
let notices = NSWorkspace.shared.notificationCenter
for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification] {
  notices.addObserver(forName: name, object: nil, queue: .main) { notice in
    log("NSWorkspace \(notice.name.rawValue) \((notice.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.localizedName ?? "")")
  }
}
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()
