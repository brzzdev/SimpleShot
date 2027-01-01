import AppKit
@preconcurrency import ScreenCaptureKit

/// Records a real video whichever format is chosen. Making the GIF isn't part of this question.
final class Recorder: NSObject, SCRecordingOutputDelegate, SCStreamDelegate {
  let url = URL.temporaryDirectory.appending(path: "recording-\(Int(Date.now.timeIntervalSince1970)).mp4")
  private var ended: ((Error?) -> Void)?
  /// Without this, stopping from macOS's own menu bar icon ends the file and never tells us.
  private var recording: SCRecordingOutput?
  private var stream: SCStream?

  func start(_ target: Target, design: Design, ended: @escaping (Error?) -> Void) async throws {
    self.ended = ended
    let configuration = SCStreamConfiguration()
    let scale = target.display.scale
    var size = target.frame.size
    let filter: SCContentFilter
    switch target {
    case .window(let window, _):
      filter = SCContentFilter(desktopIndependentWindow: window.source)
      size = filter.contentRect.size
    case .area, .screen:
      let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
      let display = content.displays.first { $0.displayID == target.display.id }!
      let hidden = content.windows.filter(Freeze.isHidden)
      let ours = content.windows.filter {
        $0.owningApplication?.processID == getpid() && $0.windowLayer == Int(NSWindow.Level.statusBar.rawValue)
      }
      let keepsOurs = UserDefaults.standard.bool(forKey: "RecordOurWindows")
      note("recording sees \(ours.count) of our windows, excluded: \(!keepsOurs)")
      filter = SCContentFilter(display: display, excludingWindows: hidden + (keepsOurs ? [] : ours))
      filter.includeMenuBar = true
      if case .area(let rect, let display) = target {
        configuration.sourceRect = rect.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
      }
    }
    configuration.width = Int((size.width * scale).rounded())
    configuration.height = Int((size.height * scale).rounded())
    configuration.minimumFrameInterval = CMTime(value: 1, timescale: 60)
    configuration.showsCursor = true
    if design.format == .video {
      configuration.capturesAudio = design.hasSystemAudio
      configuration.captureMicrophone = design.hasMicrophone
      configuration.excludesCurrentProcessAudio = true
    }
    let output = SCRecordingOutputConfiguration()
    output.mixesAudioWithMicrophone = true
    output.outputFileType = .mp4
    output.outputURL = url
    output.videoCodecType = .hevc
    let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
    let recording = SCRecordingOutput(configuration: output, delegate: self)
    try stream.addRecordingOutput(recording)
    self.recording = recording
    self.stream = stream
    try await stream.startCapture()
  }

  func stop() async {
    do { try await stream?.stopCapture() } catch { finish(error) }
  }

  private func finish(_ error: Error?) {
    ended?(error)
    ended = nil
  }

  nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
    Task { @MainActor in note("recording started") }
  }
  nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
    Task { @MainActor in
      note("recording finished \(url.path)")
      finish(nil)
    }
  }
  nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
    Task { @MainActor in
      note("recording failed \(error)")
      finish(error)
    }
  }
  nonisolated func streamDidBecomeActive(_ stream: SCStream) {
    Task { @MainActor in note("stream active") }
  }
  nonisolated func streamDidBecomeInactive(_ stream: SCStream) {
    Task { @MainActor in note("stream inactive") }
  }
  nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
    Task { @MainActor in note("stream stopped \(error)") }
  }
}
