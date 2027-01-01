import AppKit

final class OverlayPanel: NSPanel {
  let display: FrozenDisplay
  let overlay: OverlayView

  init(display: FrozenDisplay, chooser: Chooser) {
    self.display = display
    overlay = OverlayView(display: display, chooser: chooser)
    let mainHeight = NSScreen.screens.first?.frame.height ?? 0
    let frame = CGRect(
      x: display.frame.minX, y: mainHeight - display.frame.maxY,
      width: display.frame.width, height: display.frame.height)
    super.init(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    animationBehavior = .none
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    contentView = overlay
    hasShadow = false
    isReleasedWhenClosed = false
    level = .screenSaver
    setFrame(frame, display: false)
    makeFirstResponder(overlay)
  }

  override var canBecomeKey: Bool { true }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class OverlayView: NSView {
  private let display: FrozenDisplay
  private unowned let chooser: Chooser
  private let border = CAShapeLayer()
  private let hint = Pill(size: 13)
  private let lines = CAShapeLayer()
  private let loupe = CALayer()
  private let loupeCentre = CAShapeLayer()
  private let numbers = PlainNumbers()
  private let tint = CAShapeLayer()

  private static let loupePixels = 19
  private static let loupeCell: CGFloat = 7

  init(display: FrozenDisplay, chooser: Chooser) {
    self.chooser = chooser
    self.display = display
    super.init(frame: CGRect(origin: .zero, size: display.frame.size))
    wantsLayer = true
    layerContentsRedrawPolicy = .never
    layer?.contents = display.image
    layer?.contentsGravity = .resize

    // Measured from macOS's own window highlight.
    tint.fillColor = CGColor(srgbRed: 135 / 255, green: 185 / 255, blue: 231 / 255, alpha: 0.5)
    border.fillColor = nil
    border.strokeColor = NSColor.white.cgColor
    border.lineWidth = 1
    lines.strokeColor = NSColor.white.cgColor
    lines.lineWidth = 1
    lines.shadowColor = .black
    lines.shadowOffset = .zero
    lines.shadowOpacity = 0.8
    lines.shadowRadius = 1

    let size = CGFloat(Self.loupePixels) * Self.loupeCell
    loupe.borderColor = NSColor(white: 0.4, alpha: 1).cgColor
    loupe.borderWidth = 2
    loupe.bounds = CGRect(x: 0, y: 0, width: size, height: size)
    loupe.cornerRadius = 9
    loupe.magnificationFilter = .nearest
    loupe.masksToBounds = true
    let centre = (size - Self.loupeCell) / 2
    let bands = CGMutablePath()
    bands.addRect(CGRect(x: 0, y: centre, width: centre, height: Self.loupeCell))
    bands.addRect(CGRect(x: centre + Self.loupeCell, y: centre, width: centre, height: Self.loupeCell))
    bands.addRect(CGRect(x: centre, y: 0, width: Self.loupeCell, height: centre))
    bands.addRect(CGRect(x: centre, y: centre + Self.loupeCell, width: Self.loupeCell, height: centre))
    loupeCentre.fillColor = NSColor.black.withAlphaComponent(0.45).cgColor
    loupeCentre.path = bands
    loupe.addSublayer(loupeCentre)

    for sublayer in [tint, lines, border, loupe, numbers.layer, hint.layer] {
      sublayer.contentsScale = display.scale
      layer?.addSublayer(sublayer)
    }
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved], owner: self))
  }

  @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

  override var acceptsFirstResponder: Bool { true }
  override var isFlipped: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func resetCursorRects() { addCursorRect(bounds, cursor: chooser.cursor) }
  override func keyDown(with event: NSEvent) { chooser.keyDown(event) }
  override func keyUp(with event: NSEvent) { chooser.keyUp(event) }
  override func mouseMoved(with event: NSEvent) {
    chooser.modifiersChanged(event.modifierFlags)
    chooser.pointerMoved(to: point(event))
  }
  override func mouseDown(with event: NSEvent) {
    window?.makeKey()
    chooser.pointerDown(at: point(event))
  }
  override func mouseDragged(with event: NSEvent) {
    chooser.modifiersChanged(event.modifierFlags)
    chooser.pointerDragged(to: point(event))
  }
  override func mouseUp(with event: NSEvent) { chooser.pointerUp() }
  override func flagsChanged(with event: NSEvent) { chooser.modifiersChanged(event.modifierFlags) }
  // Control-click can arrive as a right click.
  override func rightMouseDown(with event: NSEvent) { mouseDown(with: event) }
  override func rightMouseDragged(with event: NSEvent) { mouseDragged(with: event) }
  override func rightMouseUp(with event: NSEvent) { mouseUp(with: event) }

  private func point(_ event: NSEvent) -> CGPoint {
    let local = convert(event.locationInWindow, from: nil)
    let snapped = CGPoint(
      x: (local.x * display.scale).rounded() / display.scale,
      y: (local.y * display.scale).rounded() / display.scale)
    return CGPoint(x: snapped.x + display.frame.minX, y: snapped.y + display.frame.minY)
  }

  private func local(_ rect: CGRect) -> CGRect {
    rect.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
  }

  func render() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }

    let isHere = display.frame.contains(chooser.pointer)
    let pointer = CGPoint(
      x: chooser.pointer.x - display.frame.minX, y: chooser.pointer.y - display.frame.minY)
    let area = chooser.areaDisplay?.id == display.id ? chooser.area.map(local) : nil
    let isAiming = chooser.mode == .area && isHere

    tint.path = chooser.hovered.map(visiblePath)
    if chooser.mode == .screen, isHere { tint.path = CGPath(rect: bounds, transform: nil) }

    border.fillColor = NSColor.gray.withAlphaComponent(0.25).cgColor
    border.path = area.map { CGPath(rect: $0.insetBy(dx: -0.5, dy: -0.5), transform: nil) }

    lines.isHidden = !(isAiming && chooser.isMagnifying)
    loupe.isHidden = lines.isHidden
    if !lines.isHidden {
      lines.path = linePath(pointer)
      renderLoupe(pointer)
    }

    numbers.layer.isHidden = area == nil || !isAiming
    if let area {
      func pixels(_ length: CGFloat) -> Int { Int((length * display.scale).rounded()) }
      numbers.set("\(pixels(area.width))\n\(pixels(area.height))")
      numbers.layer.position = CGPoint(
        x: min(pointer.x + 8, bounds.maxX - numbers.layer.bounds.width),
        y: min(pointer.y + 3, bounds.maxY - numbers.layer.bounds.height))
    }

    hint.layer.isHidden = !isHere || chooser.isDrawing
    hint.set("PROTOTYPE   \(chooser.mode.rawValue)   Space: Area, Window, Screen   Esc: cancel")
    hint.centre(at: CGPoint(x: bounds.midX, y: bounds.maxY - 90), in: bounds)
  }

  private func outline(_ window: FrozenWindow) -> CGPath {
    CGPath(roundedRect: local(window.frame), cornerWidth: 16, cornerHeight: 16, transform: nil)
  }

  private func visiblePath(_ window: FrozenWindow) -> CGPath {
    var path = outline(window)
    for other in chooser.freeze.windows {
      if other === window { break }
      if other.frame.intersects(window.frame) { path = path.subtracting(outline(other)) }
    }
    return path
  }

  private func linePath(_ pointer: CGPoint) -> CGPath {
    let gap: CGFloat = 12
    let (x, y) = (pointer.x.rounded(.down) + 0.5, pointer.y.rounded(.down) + 0.5)
    let path = CGMutablePath()
    path.addLines(between: [CGPoint(x: 0, y: y), CGPoint(x: x - gap, y: y)])
    path.addLines(between: [CGPoint(x: x + gap, y: y), CGPoint(x: bounds.maxX, y: y)])
    path.addLines(between: [CGPoint(x: x, y: 0), CGPoint(x: x, y: y - gap)])
    path.addLines(between: [CGPoint(x: x, y: y + gap), CGPoint(x: x, y: bounds.maxY)])
    return path
  }

  private func renderLoupe(_ pointer: CGPoint) {
    let count = Self.loupePixels
    let (x, y) = (Int(pointer.x * display.scale), Int(pointer.y * display.scale))
    let sample = CGRect(x: x - count / 2, y: y - count / 2, width: count, height: count)
    // Drawn into a full square so the centre stays put at the edges of the display.
    let context = CGContext(
      data: nil, width: count, height: count, bitsPerComponent: 8, bytesPerRow: 0,
      space: display.image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    let inside = sample.intersection(
      CGRect(x: 0, y: 0, width: display.image.width, height: display.image.height))
    if let context, let piece = display.image.cropping(to: inside) {
      context.interpolationQuality = .none
      context.draw(
        piece,
        in: CGRect(
          x: inside.minX - sample.minX, y: sample.maxY - inside.maxY,
          width: inside.width, height: inside.height))
      loupe.contents = context.makeImage()
    }
    let reach = loupe.bounds.width / 2 + 20
    loupe.position = CGPoint(
      x: pointer.x + (pointer.x + reach * 2 > bounds.maxX ? -reach : reach),
      y: pointer.y + (pointer.y + reach * 2 + 30 > bounds.maxY ? -reach : reach + 8))
  }

}

/// Two lines of black text with a white edge, readable on anything without a background.
final class PlainNumbers {
  let layer = CATextLayer()

  init() {
    layer.anchorPoint = .zero
    layer.shadowColor = .white
    layer.shadowOffset = .zero
    layer.shadowOpacity = 1
    layer.shadowRadius = 1
  }

  func set(_ string: String) {
    let text = NSAttributedString(
      string: string,
      attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium),
        .foregroundColor: NSColor.black,
      ])
    layer.string = text
    layer.bounds.size = CGSize(width: ceil(text.size().width) + 1, height: ceil(text.size().height))
  }
}

final class Pill {
  let layer = CALayer()
  private let font: NSFont
  private let text = CATextLayer()

  init(size: CGFloat) {
    font = .monospacedDigitSystemFont(ofSize: size, weight: .medium)
    layer.backgroundColor = NSColor.black.withAlphaComponent(0.75).cgColor
    layer.cornerRadius = 6
    text.contentsScale = 2
    layer.addSublayer(text)
  }

  func set(_ string: String) {
    let attributed = NSAttributedString(
      string: string, attributes: [.font: font, .foregroundColor: NSColor.white])
    let size = attributed.size()
    text.string = attributed
    text.frame = CGRect(x: 8, y: 4, width: ceil(size.width) + 1, height: ceil(size.height))
    layer.bounds = CGRect(x: 0, y: 0, width: text.frame.width + 16, height: text.frame.height + 8)
  }

  func centre(at point: CGPoint, in bounds: CGRect) {
    let (halfWidth, halfHeight) = (layer.bounds.width / 2 + 4, layer.bounds.height / 2 + 4)
    layer.position = CGPoint(
      x: min(max(point.x, halfWidth), bounds.maxX - halfWidth).rounded(),
      y: min(max(point.y, halfHeight), bounds.maxY - halfHeight).rounded())
  }
}
