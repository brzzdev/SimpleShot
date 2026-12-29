import AppKit

final class PreviewWindow: NSWindow {
  init(_ pictures: [(title: String, image: CGImage)], details: String) {
    super.init(
      contentRect: CGRect(x: 0, y: 0, width: 960, height: 620),
      styleMask: [.closable, .resizable, .titled], backing: .buffered, defer: false)
    title = "What you'd get. Nothing is saved."
    isReleasedWhenClosed = false
    level = .floating

    let columns = pictures.map { picture in
      let view = NSImageView(image: NSImage(cgImage: picture.image, size: .zero))
      view.imageScaling = .scaleProportionallyDown
      view.setContentCompressionResistancePriority(.init(1), for: .horizontal)
      view.setContentCompressionResistancePriority(.init(1), for: .vertical)
      view.setContentHuggingPriority(.init(1), for: .vertical)
      let label = NSTextField(
        labelWithString: "\(picture.title)   \(picture.image.width) × \(picture.image.height) px")
      label.font = .boldSystemFont(ofSize: 13)
      let column = NSStackView(views: [label, view])
      column.orientation = .vertical
      return column
    }
    let row = NSStackView(views: columns)
    row.distribution = .fillEqually
    let footer = NSTextField(wrappingLabelWithString: details)
    footer.textColor = .secondaryLabelColor
    let stack = NSStackView(views: [row, footer])
    stack.orientation = .vertical
    stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
    contentView = stack
    setContentSize(CGSize(width: 960, height: 620))
    center()
  }

  override func cancelOperation(_ sender: Any?) { close() }
}

/// Two overlapping windows; the covered one keeps changing, so the two moments differ.
final class TestWindows {
  private let clock = NSTextField(labelWithString: "")
  private let front: NSWindow
  private let back: NSWindow
  private var timer: Timer?

  init() {
    func window(_ title: String, _ frame: CGRect) -> NSWindow {
      let window = NSWindow(
        contentRect: frame, styleMask: [.closable, .miniaturizable, .resizable, .titled],
        backing: .buffered, defer: false)
      window.title = title
      window.isReleasedWhenClosed = false
      return window
    }
    let screen = NSScreen.main?.visibleFrame ?? .zero
    back = window("Clock", CGRect(x: screen.minX + 120, y: screen.midY - 100, width: 520, height: 320))
    front = window("In the way", CGRect(x: screen.minX + 420, y: screen.midY - 200, width: 420, height: 300))
    clock.font = .monospacedDigitSystemFont(ofSize: 56, weight: .bold)
    clock.frame = CGRect(x: 24, y: 120, width: 480, height: 80)
    back.contentView?.addSubview(clock)
    let note = NSTextField(wrappingLabelWithString: "This window covers part of the clock.")
    note.frame = CGRect(x: 24, y: 120, width: 360, height: 60)
    front.contentView?.addSubview(note)
    back.orderFrontRegardless()
    front.orderFrontRegardless()
    timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [clock] _ in
      MainActor.assumeIsolated {
        clock.stringValue = Date.now.formatted(
          .dateTime.hour().minute().second().secondFraction(.fractional(2)))
      }
    }
  }
}
