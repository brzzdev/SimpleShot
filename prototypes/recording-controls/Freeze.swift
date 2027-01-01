import AppKit
@preconcurrency import ScreenCaptureKit

/// Rectangles are in points from the top left of the main display.
struct FrozenDisplay {
  let frame: CGRect
  let id: CGDirectDisplayID
  let image: CGImage
  var scale: CGFloat { CGFloat(image.width) / frame.width }

  func crop(_ rect: CGRect) -> CGImage? {
    let local = rect.offsetBy(dx: -frame.minX, dy: -frame.minY)
    return image.cropping(
      to: CGRect(
        x: local.minX * scale, y: local.minY * scale,
        width: local.width * scale, height: local.height * scale
      ).integral)
  }
}

final class FrozenWindow {
  let frame: CGRect
  let owner: String
  let source: SCWindow
  private(set) var picture: CGImage?
  private var loading: Task<CGImage?, Never>?

  init(_ source: SCWindow) {
    self.source = source
    frame = source.frame
    owner = source.owningApplication?.applicationName ?? "Window"
  }

  func load() {
    loading = Task {
      picture = await captureNow()
      return picture
    }
  }

  func whenFrozen() async -> CGImage? { await loading?.value }

  func captureNow() async -> CGImage? {
    let configuration = SCScreenshotConfiguration()
    configuration.ignoreShadows = false
    configuration.showsCursor = false
    let filter = SCContentFilter(desktopIndependentWindow: source)
    return try? await SCScreenshotManager.captureScreenshot(
      contentFilter: filter, configuration: configuration
    ).sdrImage
  }
}

final class Freeze {
  let displays: [FrozenDisplay]
  let frozenIn: Duration
  private(set) var windowsReadyIn: Duration?
  /// Front to back.
  let windows: [FrozenWindow]

  private init(displays: [FrozenDisplay], frozenIn: Duration, windows: [FrozenWindow]) {
    self.displays = displays
    self.frozenIn = frozenIn
    self.windows = windows
  }

  static func take() async throws -> Freeze {
    let start = ContinuousClock.now
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    let hidden = content.windows.filter { isHidden($0) }

    let captures = content.displays.map { display in
      Task {
        let configuration = SCScreenshotConfiguration()
        configuration.showsCursor = false
        let filter = SCContentFilter(display: display, excludingWindows: hidden)
        filter.includeMenuBar = true
        let output = try await SCScreenshotManager.captureScreenshot(
          contentFilter: filter, configuration: configuration)
        return output.sdrImage.map {
          FrozenDisplay(frame: display.frame, id: display.displayID, image: $0)
        }
      }
    }
    var displays: [FrozenDisplay] = []
    for capture in captures {
      if let display = try await capture.value { displays.append(display) }
    }

    let order = frontToBack()
    let windows = content.windows
      .filter { isChoosable($0, displays: displays) && order[$0.windowID] != nil }
      .sorted { order[$0.windowID]! < order[$1.windowID]! }
      .map(FrozenWindow.init)
    return Freeze(displays: displays, frozenIn: ContinuousClock.now - start, windows: windows)
  }

  func loadWindows() async {
    let start = ContinuousClock.now
    windows.forEach { $0.load() }
    for window in windows { _ = await window.whenFrozen() }
    windowsReadyIn = ContinuousClock.now - start
  }

  func display(at point: CGPoint) -> FrozenDisplay? {
    displays.first { $0.frame.contains(point) } ?? displays.first
  }

  func window(at point: CGPoint) -> FrozenWindow? {
    windows.first { $0.frame.contains(point) }
  }

  private static func frontToBack() -> [CGWindowID: Int] {
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    var order: [CGWindowID: Int] = [:]
    for (index, info) in list.enumerated() {
      guard let id = info[kCGWindowNumber as String] as? CGWindowID else { continue }
      if info[kCGWindowAlpha as String] as? Double == 0 { continue }
      order[id] = index
    }
    return order
  }

  static func isHidden(_ window: SCWindow) -> Bool {
    let app = window.owningApplication?.bundleIdentifier
    if app == "com.apple.finder" {
      return window.windowLayer == Int(CGWindowLevelForKey(.desktopIconWindow))
    }
    return app == "com.apple.notificationcenterui"
  }

  private static func isChoosable(_ window: SCWindow, displays: [FrozenDisplay]) -> Bool {
    let normalToMenu = 0...Int(CGWindowLevelForKey(.popUpMenuWindow))
    guard normalToMenu.contains(window.windowLayer) else { return false }
    guard window.frame.width >= 40, window.frame.height >= 40 else { return false }
    let system = ["com.apple.dock", "com.apple.WindowManager", "com.apple.notificationcenterui"]
    if system.contains(window.owningApplication?.bundleIdentifier ?? "") { return false }
    let coversDisplay = displays.contains { window.frame.contains($0.frame) }
    return !(coversDisplay && window.windowLayer > 0)
  }
}
