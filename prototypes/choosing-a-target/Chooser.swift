import AppKit
import Carbon.HIToolbox

struct Edges: OptionSet {
  let rawValue: Int
  static let bottom = Edges(rawValue: 1)
  static let left = Edges(rawValue: 2)
  static let right = Edges(rawValue: 4)
  static let top = Edges(rawValue: 8)
}

final class Chooser {
  enum Mode { case area, window }
  enum Choice {
    case area(CGRect, FrozenDisplay)
    case window(FrozenWindow)
  }
  enum Drag {
    case drawing(anchor: CGPoint)
    case moving
    case resizing(Edges)
  }

  let freeze: Freeze
  let options: Options
  var look: Look
  private(set) var area: CGRect?
  private(set) var areaDisplay: FrozenDisplay?
  private(set) var drag: Drag?
  private(set) var mode: Mode
  private(set) var pointer: CGPoint
  /// The keys may still be down from the shortcut, so they count only once released.
  private var hasReleasedKeys = false
  private(set) var isMagnifierKeyDown = false
  private let previousApp = NSWorkspace.shared.frontmostApplication
  private var isSpaceDown = false
  private var shownCursor: NSCursor?
  private let finished: (Choice?) -> Void
  private var panels: [OverlayPanel] = []

  var hovered: FrozenWindow? { mode == .window ? freeze.window(at: pointer) : nil }
  var isMagnifying: Bool {
    guard mode == .area, !isAdjusting else { return false }
    switch look.aim {
    case .held: return isMagnifierKeyDown
    case .loupe: return true
    case .lines, .plain: return false
    }
  }
  var isAdjusting: Bool { area != nil && look.release == .adjust && !isDrawing }
  var isDrawing: Bool { if case .drawing = drag { true } else { false } }

  init(freeze: Freeze, look: Look, mode: Mode, options: Options, finished: @escaping (Choice?) -> Void) {
    self.finished = finished
    self.freeze = freeze
    self.look = look
    self.mode = mode
    self.options = options
    pointer = CGEvent(source: nil)?.location ?? .zero
    hasReleasedKeys = !NSEvent.modifierFlags.contains(.command)
  }

  func show() {
    panels = freeze.displays.map { OverlayPanel(display: $0, chooser: self) }
    panels.forEach { $0.orderFrontRegardless() }
    let current = panels.first { $0.display.frame.contains(pointer) } ?? panels.first
    current?.makeKey()
    // Only the active app can change the pointer, and macOS refuses a plain activate() after a menu.
    NSApp.activate(ignoringOtherApps: true)
    render()
  }

  func render() {
    panels.forEach { $0.overlay.render() }
    cursor.set()
    guard cursor != shownCursor else { return }
    shownCursor = cursor
    panels.forEach { $0.invalidateCursorRects(for: $0.overlay) }
  }

  func close() {
    panels.forEach { $0.orderOut(nil) }
    panels = []
  }

  private func finish(_ choice: Choice?) {
    close()
    if choice == nil { previousApp?.activate() }
    finished(choice)
  }

  func pointerMoved(to point: CGPoint) {
    pointer = point
    // Only the key window can set the pointer, so it follows the pointer between displays.
    if let panel = panels.first(where: { $0.display.frame.contains(point) }), !panel.isKeyWindow {
      panel.makeKey()
    }
    render()
  }

  func pointerDown(at point: CGPoint, clicks: Int) {
    pointer = point
    if mode == .window {
      if let hovered { finish(.window(hovered)) }
      return
    }
    if isAdjusting, let area {
      if clicks == 2, area.contains(point) { return captureArea() }
      let edges = edges(at: point)
      if !edges.isEmpty { drag = .resizing(edges); return }
      if area.contains(point) { drag = .moving; return }
    }
    area = nil
    areaDisplay = freeze.display(at: point)
    drag = .drawing(anchor: point)
    render()
  }

  func pointerDragged(to point: CGPoint) {
    guard let bounds = areaDisplay?.frame, let drag else { return }
    let point = CGPoint(
      x: min(max(point.x, bounds.minX), bounds.maxX), y: min(max(point.y, bounds.minY), bounds.maxY))
    let delta = CGSize(width: point.x - pointer.x, height: point.y - pointer.y)
    pointer = point

    switch drag {
    case .drawing(let anchor):
      if isSpaceDown, let area {
        let moved = moved(area, by: delta)
        self.area = moved
        self.drag = .drawing(
          anchor: CGPoint(x: anchor.x + moved.minX - area.minX, y: anchor.y + moved.minY - area.minY))
      } else {
        area = CGRect(
          x: min(anchor.x, point.x), y: min(anchor.y, point.y),
          width: abs(anchor.x - point.x), height: abs(anchor.y - point.y))
      }
    case .moving:
      area = area.map { moved($0, by: delta) }
    case .resizing(let edges):
      area = area.map { resized($0, edges, to: point) }
    }
    render()
  }

  func pointerUp() {
    let wasDrawing = isDrawing
    drag = nil
    if let area, area.width < 4 || area.height < 4 { self.area = nil }
    if wasDrawing, area != nil, look.release == .capture { return captureArea() }
    render()
  }

  func keyDown(_ event: NSEvent) {
    let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
    switch Int(event.keyCode) {
    case kVK_Escape: finish(nil)
    case kVK_Return, kVK_ANSI_KeypadEnter: if isAdjusting { captureArea() }
    case kVK_Space: if !event.isARepeat { spaceDown() }
    case kVK_Tab: cycleLook(by: event.modifierFlags.contains(.shift) ? -1 : 1)
    case kVK_LeftArrow: nudge(-step, 0)
    case kVK_RightArrow: nudge(step, 0)
    case kVK_UpArrow: nudge(0, -step)
    case kVK_DownArrow: nudge(0, step)
    default: break
    }
  }

  func modifiersChanged(_ flags: NSEvent.ModifierFlags) {
    let isDown = flags.contains(.command)
    if !isDown { hasReleasedKeys = true }
    guard isMagnifierKeyDown != (isDown && hasReleasedKeys) else { return }
    isMagnifierKeyDown.toggle()
    render()
  }

  func keyUp(_ event: NSEvent) {
    if Int(event.keyCode) == kVK_Space { isSpaceDown = false }
  }

  private func spaceDown() {
    if drag != nil {
      isSpaceDown = true
      return
    }
    mode = mode == .area ? .window : .area
    area = nil
    render()
  }

  private func cycleLook(by step: Int) {
    guard drag == nil else { return }
    let all = Look.Variant.allCases
    let index = all.firstIndex(of: look.variant)!
    look = Look(all[(index + step + all.count) % all.count])
    area = nil
    render()
  }

  private func nudge(_ x: CGFloat, _ y: CGFloat) {
    guard isAdjusting, let area, let scale = areaDisplay?.scale else { return }
    self.area = moved(area, by: CGSize(width: x / scale, height: y / scale))
    render()
  }

  private func captureArea() {
    guard let area, let areaDisplay else { return }
    finish(.area(area, areaDisplay))
  }

  private func moved(_ rect: CGRect, by delta: CGSize) -> CGRect {
    guard let bounds = areaDisplay?.frame else { return rect }
    var rect = rect.offsetBy(dx: delta.width, dy: delta.height)
    rect.origin.x = min(max(rect.minX, bounds.minX), bounds.maxX - rect.width)
    rect.origin.y = min(max(rect.minY, bounds.minY), bounds.maxY - rect.height)
    return rect
  }

  private func resized(_ rect: CGRect, _ edges: Edges, to point: CGPoint) -> CGRect {
    let smallest: CGFloat = 8
    var (minX, minY, maxX, maxY) = (rect.minX, rect.minY, rect.maxX, rect.maxY)
    if edges.contains(.left) { minX = min(point.x, maxX - smallest) }
    if edges.contains(.right) { maxX = max(point.x, minX + smallest) }
    if edges.contains(.top) { minY = min(point.y, maxY - smallest) }
    if edges.contains(.bottom) { maxY = max(point.y, minY + smallest) }
    return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
  }

  private func edges(at point: CGPoint) -> Edges {
    let reach: CGFloat = 8
    guard let area, area.insetBy(dx: -reach, dy: -reach).contains(point) else { return [] }
    var edges: Edges = []
    if abs(point.x - area.minX) <= reach { edges.insert(.left) }
    if abs(point.x - area.maxX) <= reach { edges.insert(.right) }
    if abs(point.y - area.minY) <= reach { edges.insert(.top) }
    if abs(point.y - area.maxY) <= reach { edges.insert(.bottom) }
    return edges
  }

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

  var cursor: NSCursor {
    if mode == .window { return Self.camera }
    guard isAdjusting, let area else { return .crosshair }
    switch edges(at: pointer) {
    case [.top, .left]: return .frameResize(position: .topLeft, directions: .all)
    case [.top, .right]: return .frameResize(position: .topRight, directions: .all)
    case [.bottom, .left]: return .frameResize(position: .bottomLeft, directions: .all)
    case [.bottom, .right]: return .frameResize(position: .bottomRight, directions: .all)
    case .top: return .frameResize(position: .top, directions: .all)
    case .bottom: return .frameResize(position: .bottom, directions: .all)
    case .left: return .frameResize(position: .left, directions: .all)
    case .right: return .frameResize(position: .right, directions: .all)
    default: return area.contains(pointer) ? .openHand : .crosshair
    }
  }
}
