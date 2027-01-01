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
  private let dim = CAShapeLayer()
  private let handles = CAShapeLayer()
  private let hint = Pill(size: 13)
  private let lifted = CALayer()
  private let lines = CAShapeLayer()
  private let loupe = CALayer()
  private let loupeCentre = CAShapeLayer()
  private let numbers = PlainNumbers()
  private let readout = Pill(size: 12)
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

    dim.fillColor = NSColor.black.withAlphaComponent(0.45).cgColor
    dim.fillRule = .evenOdd
    // Measured from macOS's own window highlight.
    tint.fillColor = CGColor(srgbRed: 135 / 255, green: 185 / 255, blue: 231 / 255, alpha: 0.5)
    border.fillColor = nil
    border.strokeColor = NSColor.white.cgColor
    border.lineWidth = 1
    handles.fillColor = NSColor.white.cgColor
    handles.strokeColor = NSColor.black.withAlphaComponent(0.5).cgColor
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

    for sublayer in [dim, tint, lifted, lines, border, handles, loupe, numbers.layer, readout.layer, hint.layer] {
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
    chooser.pointerDown(at: point(event), clicks: event.clickCount)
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

    let look = chooser.look
    let isHere = display.frame.contains(chooser.pointer)
    let pointer = CGPoint(
      x: chooser.pointer.x - display.frame.minX, y: chooser.pointer.y - display.frame.minY)
    let isAreaHere = chooser.areaDisplay?.id == display.id
    let area = isAreaHere ? chooser.area.map(local) : nil
    let hovered = chooser.hovered
    let isAiming = chooser.mode == .area && isHere && !chooser.isAdjusting

    renderDim(area: area, hovered: hovered, look: look)
    renderWindow(hovered, look: look)

    border.fillColor = look.dimming == .never ? NSColor.gray.withAlphaComponent(0.25).cgColor : nil
    border.path = area.map { CGPath(rect: $0.insetBy(dx: -0.5, dy: -0.5), transform: nil) }
    handles.path = area.flatMap { chooser.isAdjusting ? handlePath($0) : nil }

    lines.isHidden = !(isAiming && (look.aim == .lines || look.aim == .held && chooser.isMagnifying))
    if !lines.isHidden { lines.path = linePath(pointer) }

    loupe.isHidden = !(isAiming && chooser.isMagnifying)
    if !loupe.isHidden { renderLoupe(pointer) }

    renderReadout(area: area, hovered: hovered, isAiming: isAiming, look: look, pointer: pointer)
    renderHint(isHere: isHere, look: look)
  }

  private func renderDim(area: CGRect?, hovered: FrozenWindow?, look: Look) {
    let isWindow = chooser.mode == .window
    dim.isHidden =
      isWindow
      ? look.highlight == .tint
      : look.dimming == .never || look.dimming == .whileDrawing && area == nil
    guard !dim.isHidden else { return }
    let path = CGMutablePath()
    path.addRect(bounds)
    if let area { path.addRect(area) }
    if isWindow, look.highlight == .spotlight, let hovered { path.addPath(outline(hovered)) }
    dim.path = path
  }

  private func renderWindow(_ hovered: FrozenWindow?, look: Look) {
    tint.path = nil
    lifted.isHidden = true
    guard let hovered else { return }
    switch look.highlight {
    case .spotlight: break
    case .tint: tint.path = visiblePath(hovered)
    case .lift:
      guard let picture = hovered.picture else { return }
      let inset = opaqueInset(picture)
      let frame = local(hovered.frame)
      lifted.isHidden = false
      lifted.contents = picture
      lifted.frame = CGRect(
        x: frame.minX - inset.x / display.scale, y: frame.minY - inset.y / display.scale,
        width: CGFloat(picture.width) / display.scale, height: CGFloat(picture.height) / display.scale)
    }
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

  /// How far the window itself sits inside a picture that includes its shadow, in pixels.
  private func opaqueInset(_ picture: CGImage) -> CGPoint {
    func firstOpaque(_ strip: CGRect) -> Int {
      guard let strip = picture.cropping(to: strip) else { return 0 }
      var pixels = [UInt8](repeating: 0, count: strip.width * strip.height * 4)
      let context = CGContext(
        data: &pixels, width: strip.width, height: strip.height, bitsPerComponent: 8,
        bytesPerRow: strip.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      context?.draw(strip, in: CGRect(x: 0, y: 0, width: strip.width, height: strip.height))
      return (0..<strip.width * strip.height).first { pixels[$0 * 4 + 3] > 250 } ?? 0
    }
    return CGPoint(
      x: firstOpaque(CGRect(x: 0, y: picture.height / 2, width: picture.width, height: 1)),
      y: firstOpaque(CGRect(x: picture.width / 2, y: 0, width: 1, height: picture.height)))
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

  private func handlePath(_ area: CGRect) -> CGPath {
    let path = CGMutablePath()
    for x in [area.minX, area.midX, area.maxX] {
      for y in [area.minY, area.midY, area.maxY] where !(x == area.midX && y == area.midY) {
        path.addEllipse(in: CGRect(x: x - 4, y: y - 4, width: 8, height: 8))
      }
    }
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

  private func renderReadout(
    area: CGRect?, hovered: FrozenWindow?, isAiming: Bool, look: Look, pointer: CGPoint
  ) {
    let factor = chooser.options.unit == .pixels ? display.scale : 1
    func size(_ size: CGSize) -> String {
      "\(Int((size.width * factor).rounded())) × \(Int((size.height * factor).rounded()))"
    }
    readout.layer.isHidden = true
    numbers.layer.isHidden = true
    if isAiming, look.aim == .held {
      let values = area.map { ($0.width, $0.height) } ?? (pointer.x, pointer.y)
      guard area != nil || chooser.options.showsPosition else { return }
      numbers.layer.isHidden = false
      numbers.set("\(Int((values.0 * factor).rounded()))\n\(Int((values.1 * factor).rounded()))")
      numbers.layer.position = CGPoint(
        x: min(pointer.x + 8, bounds.maxX - numbers.layer.bounds.width),
        y: min(pointer.y + 3, bounds.maxY - numbers.layer.bounds.height))
      return
    }
    readout.layer.isHidden = false

    if let hovered, hovered.frame.intersects(display.frame), look.highlight != .tint {
      guard look.variant != .cleanShot else {
        readout.layer.isHidden = true
        return
      }
      readout.set("\(hovered.owner)   \(size(hovered.frame.size))")
      let visible = local(hovered.frame).intersection(bounds)
      readout.centre(at: CGPoint(x: visible.midX, y: visible.midY), in: bounds)
      return
    }
    if let area, look.aim == .plain || chooser.isAdjusting {
      readout.set(size(area.size))
      let above = area.minY > 40
      readout.centre(at: CGPoint(x: area.midX, y: above ? area.minY - 22 : area.minY + 22), in: bounds)
      return
    }
    guard isAiming, look.aim != .plain else {
      readout.layer.isHidden = true
      return
    }
    guard let area else {
      readout.layer.isHidden = true
      return
    }
    readout.set(size(area.size))
    if !loupe.isHidden {
      readout.centre(
        at: CGPoint(x: loupe.position.x, y: loupe.position.y + loupe.bounds.height / 2 + 18), in: bounds)
    } else {
      readout.centre(at: CGPoint(x: pointer.x + 54, y: pointer.y + 24), in: bounds)
    }
  }

  private func renderHint(isHere: Bool, look: Look) {
    hint.layer.isHidden = !isHere || chooser.drag != nil
    let action =
      chooser.isAdjusting
      ? "Return captures   Arrows nudge"
      : chooser.mode == .area ? "Space: Window" : "Space: Area"
    hint.set("PROTOTYPE   \(look.variant.rawValue)   Tab: next look   \(action)   Esc: cancel")
    hint.centre(at: CGPoint(x: bounds.midX, y: bounds.maxY - 90), in: bounds)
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
