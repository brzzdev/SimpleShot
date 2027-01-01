import AppKit

/// C: everything at once, with each feature's shortcut beside its options.
final class OnePageWindow: NSWindow {
  init(_ parts: Parts) {
    super.init(contentRect: .zero, styleMask: [.closable, .titled], backing: .buffered, defer: false)
    let model = parts.model
    let width: CGFloat = 460
    func shortcut(_ command: Command, _ title: String? = nil) -> (String, String?, NSView) {
      (title ?? command.title, nil, ShortcutField(command, model))
    }
    func section(_ title: String, _ items: [(String, String?, NSView)]) -> NSView {
      stack(.vertical, 6, [label(title, .headline), rows(width, items)])
    }
    let page = stack(.vertical, 14, [
      parts.notice(width: width),
      section("Screenshots", [
        shortcut(.screen), shortcut(.area), shortcut(.window), shortcut(.areaToClipboard),
        ("Format", nil, parts.format()),
        ("Wallpaper behind Windows", nil, parts.miniSwitch("Wallpaper behind Windows", \.showsBackground)),
        ("Trim Areas to even padding", nil, parts.miniSwitch("Trim Areas to even padding", \.trims)),
      ]),
      section("Recordings and text", [
        shortcut(.recording), shortcut(.textRecognition),
        ("Keep line breaks in text", nil, parts.miniSwitch("Keep line breaks in text", \.keepsLineBreaks)),
      ]),
      section("Saving", [
        ("Save Folder", nil, stack(.horizontal, 8, [parts.folderPath(width: 200), parts.change()])),
        ("Also copy saved Captures", nil, parts.miniSwitch("Also copy saved Captures", \.copiesSaved)),
      ]),
      section("SimpleShot", [
        ("Open at login", nil, parts.miniSwitch("Open at login", \.opensAtLogin)),
        ("Hide menu bar icon", "Open SimpleShot again to get back here.",
          parts.miniSwitch("Hide menu bar icon", \.hidesIcon)),
        ("Check for updates automatically", nil, parts.miniSwitch("Check for updates", \.updates)),
      ]),
      parts.restore(),
      parts.about(),
    ])
    title = "SimpleShot Settings"
    let scroll = NSScrollView()
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    let flipped = Flipped()
    let content = padded(page, 20)
    content.translatesAutoresizingMaskIntoConstraints = false
    flipped.translatesAutoresizingMaskIntoConstraints = false
    flipped.addSubview(content)
    scroll.documentView = flipped
    NSLayoutConstraint.activate([
      content.topAnchor.constraint(equalTo: flipped.topAnchor),
      content.bottomAnchor.constraint(equalTo: flipped.bottomAnchor),
      content.leadingAnchor.constraint(equalTo: flipped.leadingAnchor),
      content.trailingAnchor.constraint(equalTo: flipped.trailingAnchor),
    ])
    contentView = scroll
    model.observe(self) { [weak content] window in
      guard let content else { return }
      content.layoutSubtreeIfNeeded()
      let size = content.fittingSize
      note("one page needs \(Int(size.height)) pt")
      let most = (NSScreen.main?.visibleFrame.height ?? 900) - 40
      let top = window.frame.maxY
      window.setContentSize(CGSize(width: size.width, height: min(size.height, most)))
      window.setFrameTopLeftPoint(CGPoint(x: window.frame.minX, y: top))
    }
  }
}

private final class Flipped: NSView { override var isFlipped: Bool { true } }
