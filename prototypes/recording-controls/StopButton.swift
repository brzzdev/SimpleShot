import AppKit

/// Turns the menu bar icon into a stop button, showing it first if the user has hidden it.
final class StopButton {
  private let item: NSStatusItem
  private let menu: NSMenu
  private var started: ContinuousClock.Instant?
  private let style: StopStyle
  private var timer: Timer?
  private let wasVisible: Bool

  init(item: NSStatusItem, menu: NSMenu, style: StopStyle, stop: @escaping () -> Void) {
    self.item = item
    self.menu = menu
    self.style = style
    wasVisible = item.isVisible
    item.menu = nil
    item.isVisible = true
    let action = MenuAction(stop)
    self.action = action
    item.button?.target = action
    item.button?.action = #selector(MenuAction.run)
    item.button?.toolTip = "Stop Recording (⌘⇧5)"
    update()
  }
  private let action: MenuAction

  func startCounting() {
    started = .now
    timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.update() }
    }
    RunLoop.main.add(timer!, forMode: .common)
  }

  func close() {
    timer?.invalidate()
    item.button?.attributedTitle = NSAttributedString()
    item.button?.target = nil
    item.button?.action = nil
    item.menu = menu
    setIdleIcon(item)
    item.isVisible = wasVisible
  }

  private func update() {
    let seconds = started.map { Int((ContinuousClock.now - $0) / .seconds(1)) } ?? 0
    let pattern: Duration.TimeFormatStyle.Pattern = seconds < 3600 ? .minuteSecond : .hourMinuteSecond
    let time = Duration.seconds(seconds).formatted(.time(pattern: pattern))
    guard let button = item.button, button.accessibilityValue() as? String != time else { return }
    button.setAccessibilityLabel("Stop Recording")
    button.setAccessibilityValue(time)
    let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    func symbol(_ name: String, _ colour: NSColor?) -> NSImage? {
      let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
      guard let colour else { return image }
      return image?.withSymbolConfiguration(.init(paletteColors: [.white, colour]))
    }
    button.imagePosition = .imageLeading
    switch style {
    case .pill:
      let text = NSAttributedString(
        string: time, attributes: [.font: font, .foregroundColor: NSColor.white])
      let size = CGSize(width: ceil(text.size().width) + 28, height: 20)
      button.image = NSImage(size: size, flipped: false) { bounds in
        NSColor.systemRed.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).fill()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: CGRect(x: 9, y: 6, width: 8, height: 8), xRadius: 1.5, yRadius: 1.5).fill()
        text.draw(at: CGPoint(x: 21, y: (bounds.height - text.size().height) / 2))
        return true
      }
      button.imagePosition = .imageOnly
    case .plain:
      button.image = symbol("stop.circle", nil)
      button.attributedTitle = NSAttributedString(string: " " + time, attributes: [.font: font])
    case .symbol:
      button.image = symbol("stop.circle.fill", .systemRed)
      button.attributedTitle = NSAttributedString(string: " " + time, attributes: [.font: font])
    }
  }
}

func setIdleIcon(_ item: NSStatusItem) {
  item.button?.image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "SimpleShot Prototype")
}
