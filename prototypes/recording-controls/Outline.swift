import AppKit

/// Four thin windows, so that nothing of ours ever lies over the Area.
/// `-SingleOutlineWindow YES` uses one window across the Area instead, to compare.
final class Outline {
  private var panels: [BarPanel] = []
  private let area: CGRect
  private let display: FrozenDisplay

  init(area: CGRect, display: FrozenDisplay) {
    self.area = area
    self.display = display
  }

  func show(_ style: OutlineStyle, isRecording: Bool) {
    close()
    let reach: CGFloat = 6
    let outer = area.insetBy(dx: -reach, dy: -reach)
    let strips =
      UserDefaults.standard.bool(forKey: "SingleOutlineWindow")
      ? [outer]
      : [
        CGRect(x: outer.minX, y: outer.minY, width: outer.width, height: reach),
        CGRect(x: outer.minX, y: area.maxY, width: outer.width, height: reach),
        CGRect(x: outer.minX, y: area.minY, width: reach, height: area.height),
        CGRect(x: area.maxX, y: area.minY, width: reach, height: area.height),
      ]
    for strip in strips {
      let strip = strip.intersection(display.frame)
      guard !strip.isEmpty else { continue }
      let panel = BarPanel()
      panel.hasShadow = false
      panel.ignoresMouseEvents = true
      panel.isMovableByWindowBackground = false
      panel.contentView = OutlineView(
        area: area.offsetBy(dx: -strip.minX, dy: -strip.minY), size: strip.size, style: style,
        isRecording: isRecording)
      panel.setFrame(appKit(strip), display: true)
      panel.orderFrontRegardless()
      panels.append(panel)
    }
  }

  func close() {
    panels.forEach { $0.orderOut(nil) }
    panels = []
  }
}

final class OutlineView: NSView {
  private let area: CGRect
  private let isRecording: Bool
  private let style: OutlineStyle

  init(area: CGRect, size: CGSize, style: OutlineStyle, isRecording: Bool) {
    self.area = area
    self.isRecording = isRecording
    self.style = style
    super.init(frame: CGRect(origin: .zero, size: size))
  }
  @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    func line(_ distance: CGFloat, _ width: CGFloat, _ colour: NSColor) {
      let path = NSBezierPath(rect: area.insetBy(dx: -distance - width / 2, dy: -distance - width / 2))
      path.lineWidth = width
      colour.setStroke()
      path.stroke()
    }
    let edge = NSColor.black.withAlphaComponent(0.35)
    switch style {
    case .white:
      line(0, 1, .white)
      line(1, 1, edge)
    case .red:
      line(0, isRecording ? 2 : 1, isRecording ? .systemRed : .white)
      line(isRecording ? 2 : 1, 1, edge)
    case .corners:
      let arm = min(24, area.width / 3, area.height / 3)
      for (width, colour) in [(CGFloat(5), edge), (3, NSColor.white)] {
        let rect = area.insetBy(dx: -2.5, dy: -2.5)
        let path = NSBezierPath()
        path.lineWidth = width
        for (x, y, dx, dy) in [
          (rect.minX, rect.minY, arm, arm), (rect.maxX, rect.minY, -arm, arm),
          (rect.minX, rect.maxY, arm, -arm), (rect.maxX, rect.maxY, -arm, -arm),
        ] {
          path.move(to: CGPoint(x: x + dx, y: y))
          path.line(to: CGPoint(x: x, y: y))
          path.line(to: CGPoint(x: x, y: y + dy))
        }
        colour.setStroke()
        path.stroke()
      }
    }
  }
}
