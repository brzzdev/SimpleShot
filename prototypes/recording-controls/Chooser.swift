// The look chosen in "Prototype choosing a Target", with Screen added to Space.
import AppKit
import Carbon.HIToolbox

final class Chooser {
  enum Mode: String { case area = "Area", window = "Window", screen = "Screen" }

  let freeze: Freeze
  private(set) var area: CGRect?
  private(set) var areaDisplay: FrozenDisplay?
  private(set) var isMagnifying = false
  private(set) var mode = Mode.area
  private(set) var pointer: CGPoint
  private var anchor: CGPoint?
  /// Command may still be down from the shortcut, so it counts only once released.
  private var hasReleasedCommand: Bool
  private var isSpaceDown = false
  private var panels: [OverlayPanel] = []
  private let finished: (Target?) -> Void

  var hovered: FrozenWindow? { mode == .window ? freeze.window(at: pointer) : nil }
  var isDrawing: Bool { anchor != nil }

  init(freeze: Freeze, finished: @escaping (Target?) -> Void) {
    self.finished = finished
    self.freeze = freeze
    hasReleasedCommand = !NSEvent.modifierFlags.contains(.command)
    pointer = CGEvent(source: nil)?.location ?? .zero
  }

  func show() {
    panels = freeze.displays.map { OverlayPanel(display: $0, chooser: self) }
    panels.forEach { $0.orderFrontRegardless() }
    (panels.first { $0.display.frame.contains(pointer) } ?? panels.first)?.makeKey()
    NSApp.activate(ignoringOtherApps: true)
    render()
  }

  func close() {
    panels.forEach { $0.orderOut(nil) }
    panels = []
  }

  func render() {
    panels.forEach { $0.overlay.render() }
    cursor.set()
    panels.forEach { $0.invalidateCursorRects(for: $0.overlay) }
  }

  func pointerMoved(to point: CGPoint) {
    pointer = point
    if let panel = panels.first(where: { $0.display.frame.contains(point) }), !panel.isKeyWindow {
      panel.makeKey()
    }
    render()
  }

  func pointerDown(at point: CGPoint) {
    pointer = point
    guard let display = freeze.display(at: point) else { return }
    switch mode {
    case .area:
      area = nil
      areaDisplay = display
      anchor = point
      render()
    case .screen: finished(.screen(display))
    case .window:
      guard let hovered else { return }
      finished(.window(hovered, display))
    }
  }

  func pointerDragged(to point: CGPoint) {
    guard let bounds = areaDisplay?.frame, let anchor else { return }
    let point = CGPoint(
      x: min(max(point.x, bounds.minX), bounds.maxX), y: min(max(point.y, bounds.minY), bounds.maxY))
    let delta = CGSize(width: point.x - pointer.x, height: point.y - pointer.y)
    pointer = point
    if isSpaceDown, let old = area {
      var rect = old.offsetBy(dx: delta.width, dy: delta.height)
      rect.origin.x = min(max(rect.minX, bounds.minX), bounds.maxX - rect.width)
      rect.origin.y = min(max(rect.minY, bounds.minY), bounds.maxY - rect.height)
      area = rect
      self.anchor = CGPoint(x: anchor.x + rect.minX - old.minX, y: anchor.y + rect.minY - old.minY)
    } else {
      area = CGRect(
        x: min(anchor.x, point.x), y: min(anchor.y, point.y),
        width: abs(anchor.x - point.x), height: abs(anchor.y - point.y))
    }
    render()
  }

  func pointerUp() {
    anchor = nil
    if let area, let areaDisplay, area.width >= 4, area.height >= 4 {
      return finished(.area(area, areaDisplay))
    }
    area = nil
    render()
  }

  func keyDown(_ event: NSEvent) {
    switch Int(event.keyCode) {
    case kVK_Escape: finished(nil)
    case kVK_Space where !event.isARepeat:
      if isDrawing {
        isSpaceDown = true
        return
      }
      mode = mode == .area ? .window : mode == .window ? .screen : .area
      render()
    default: break
    }
  }

  func keyUp(_ event: NSEvent) {
    if Int(event.keyCode) == kVK_Space { isSpaceDown = false }
  }

  func modifiersChanged(_ flags: NSEvent.ModifierFlags) {
    let isDown = flags.contains(.command)
    if !isDown { hasReleasedCommand = true }
    guard isMagnifying != (isDown && hasReleasedCommand) else { return }
    isMagnifying.toggle()
    render()
  }

  var cursor: NSCursor { mode == .area ? .crosshair : Self.camera }

  private static let camera: NSCursor = {
    func symbol(_ size: CGFloat, _ colour: NSColor) -> NSImage? {
      NSImage(systemSymbolName: "camera.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: .bold).applying(.init(paletteColors: [colour])))
    }
    let size = CGSize(width: 28, height: 24)
    let image = NSImage(size: size, flipped: false) { bounds in
      for image in [symbol(17, .white), symbol(14, .black)].compactMap(\.self) {
        image.draw(
          at: CGPoint(x: bounds.midX - image.size.width / 2, y: bounds.midY - image.size.height / 2),
          from: .zero, operation: .sourceOver, fraction: 1)
      }
      return true
    }
    return NSCursor(image: image, hotSpot: CGPoint(x: size.width / 2, y: size.height / 2))
  }()
}
