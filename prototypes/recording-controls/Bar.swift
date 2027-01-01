import AppKit

enum BarAction { case cancel, record }

/// Never key, so the app being recorded keeps the focus.
final class BarPanel: NSPanel {
  init() {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    allowsToolTipsWhenApplicationIsInactive = true
    animationBehavior = .none
    backgroundColor = .clear
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    hasShadow = true
    hidesOnDeactivate = false
    isMovableByWindowBackground = true
    isOpaque = false
    isReleasedWhenClosed = false
    level = .statusBar
  }
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

/// Draws its own colours, because AppKit's controls turn grey in a window that isn't key.
final class BarButton: NSButton {
  enum Look { case plain, record, segment, toggle }

  private let handler: () -> Void
  private let look: Look
  private let padding: CGSize
  private let isOn: Bool

  init(
    _ title: String = "", symbol: String? = nil, look: Look, isOn: Bool = false, isEnabled: Bool = true,
    padding: CGSize = CGSize(width: 12, height: 7), help: String? = nil, handler: @escaping () -> Void
  ) {
    self.handler = handler
    self.isOn = isOn
    self.look = look
    self.padding = padding
    super.init(frame: .zero)
    let colour: NSColor =
      look == .record || look == .toggle && isOn && isEnabled
      ? .white : isEnabled ? .labelColor : .tertiaryLabelColor
    attributedTitle = NSAttributedString(
      string: title,
      attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: look == .record ? .semibold : .medium),
        .foregroundColor: colour,
      ])
    if let symbol {
      image = NSImage(systemSymbolName: symbol, accessibilityDescription: help ?? title)?
        .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
      contentTintColor = colour
      imageHugsTitle = true
    }
    imagePosition = symbol == nil ? .noImage : title.isEmpty ? .imageOnly : .imageLeading
    isBordered = false
    self.isEnabled = isEnabled
    setAccessibilityLabel(help ?? title)
    toolTip = help
    target = self
    action = #selector(run)
    wantsLayer = true
    layer?.cornerCurve = .continuous
  }
  @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

  @objc private func run() { handler() }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
  override var wantsUpdateLayer: Bool { true }
  override var intrinsicContentSize: NSSize {
    let size = super.intrinsicContentSize
    return CGSize(width: size.width + padding.width * 2, height: 17 + padding.height * 2)
  }
  override func updateLayer() {
    layer?.cornerRadius = bounds.height / 2
    effectiveAppearance.performAsCurrentDrawingAppearance {
      let fill: NSColor =
        switch look {
        case .plain: .clear
        case .record: .systemRed
        case .segment: isOn ? .labelColor.withAlphaComponent(0.16) : .clear
        case .toggle: isOn && isEnabled ? .controlAccentColor : .labelColor.withAlphaComponent(0.07)
        }
      layer?.backgroundColor = (isHighlighted ? fill.blended(withFraction: 0.2, of: .black) ?? fill : fill).cgColor
    }
  }
}

final class FirstClickView: NSView {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { true }
}

func stack(
  _ views: [NSView], _ orientation: NSUserInterfaceLayoutOrientation = .horizontal, spacing: CGFloat = 8
) -> NSStackView {
  let stack = NSStackView(views: views)
  stack.orientation = orientation
  stack.spacing = spacing
  return stack
}

func label(_ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, colour: NSColor = .labelColor)
  -> NSTextField
{
  let label = NSTextField(labelWithString: text)
  label.font = .monospacedDigitSystemFont(ofSize: size, weight: weight)
  label.textColor = colour
  return label
}

final class Bar {
  let panel = BarPanel()
  private let act: (BarAction) -> Void
  private let design: Design
  private let setMicrophone: (Bool) -> Void
  private let target: Target

  init(
    design: Design, target: Target, setMicrophone: @escaping (Bool) -> Void, act: @escaping (BarAction) -> Void
  ) {
    self.act = act
    self.design = design
    self.setMicrophone = setMicrophone
    self.target = target
  }

  func show() {
    let content =
      switch design.bar {
      case .card: card()
      case .row: row()
      case .split: split()
      }
    let inset: CGFloat = design.bar == .card ? 16 : 8
    content.edgeInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
    let size = content.fittingSize
    let root = FirstClickView(frame: CGRect(origin: .zero, size: size))
    let glass = NSGlassEffectView(frame: root.bounds)
    glass.autoresizingMask = [.height, .width]
    glass.cornerRadius = design.bar == .card ? 22 : size.height / 2
    glass.contentView = content
    root.addSubview(glass)
    panel.contentView = root

    let place = placement(size)
    note("bar \(design.bar.rawValue) \(place.side) \(place.frame)")
    panel.setFrame(appKit(place.frame), display: true)
    panel.orderFrontRegardless()
  }

  func placement(_ size: CGSize) -> (side: String, frame: CGRect) {
    let screen = NSScreen.screens.first { appKit($0.frame) == target.display.frame } ?? NSScreen.screens[0]
    let room = appKit(screen.visibleFrame).insetBy(dx: 8, dy: 8)
    let target = target.frame.intersection(target.display.frame)
    let gap: CGFloat = 12
    let x = min(max(target.midX - size.width / 2, room.minX), room.maxX - size.width).rounded()
    let y = min(max(target.midY - size.height / 2, room.minY), room.maxY - size.height).rounded()
    let places: [(String, CGPoint)] = [
      ("below", CGPoint(x: x, y: target.maxY + gap)),
      ("above", CGPoint(x: x, y: target.minY - gap - size.height)),
      ("right", CGPoint(x: target.maxX + gap, y: y)),
      ("left", CGPoint(x: target.minX - gap - size.width, y: y)),
      ("inside", CGPoint(x: x, y: min(target.maxY, room.maxY) - gap - size.height)),
    ]
    for (side, origin) in places {
      let frame = CGRect(origin: origin, size: size)
      if side == "inside" || room.contains(frame) { return (side, frame) }
    }
    fatalError()
  }

  private func formats(fills: Bool = false) -> NSView {
    func segment(_ title: String, _ format: Format) -> BarButton {
      BarButton(title, look: .segment, isOn: design.format == format, padding: CGSize(width: 14, height: 5)) {
        [self] in
        design.format = format
        show()
      }
    }
    let track = stack([segment("Video", .video), segment("GIF", .gif)], spacing: 2)
    if fills { track.distribution = .fillEqually }
    track.edgeInsets = NSEdgeInsets(top: 2, left: 2, bottom: 2, right: 2)
    track.wantsLayer = true
    track.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.07).cgColor
    track.layer?.cornerRadius = 15
    return track
  }

  private func toggleSystemAudio() {
    design.hasSystemAudio.toggle()
    show()
  }

  private func row() -> NSStackView {
    let isVideo = design.format == .video
    let round = CGSize(width: 8, height: 7)
    func audio(_ name: String, _ on: String, _ off: String, _ isOn: Bool, _ toggle: @escaping () -> Void)
      -> BarButton
    {
      let button = BarButton(
        symbol: isOn && isVideo ? on : off, look: .toggle, isOn: isOn, isEnabled: isVideo, padding: round,
        help: "\(name): \(!isVideo ? "not in a GIF" : isOn ? "on" : "off")", handler: toggle)
      button.widthAnchor.constraint(equalToConstant: 38).isActive = true
      return button
    }
    return stack([
      BarButton(symbol: "xmark", look: .plain, padding: round, help: "Cancel (Esc)") { [self] in act(.cancel) },
      formats(),
      audio("System Audio", "speaker.wave.2.fill", "speaker.slash.fill", design.hasSystemAudio) { [self] in
        toggleSystemAudio()
      },
      audio("Microphone", "microphone.fill", "microphone.slash.fill", design.hasMicrophone) { [self] in
        setMicrophone(!design.hasMicrophone)
      },
      BarButton("Record", symbol: "record.circle", look: .record, help: "Record (⌘⇧5)") { [self] in act(.record) },
    ])
  }

  private func card() -> NSStackView {
    let isVideo = design.format == .video
    func audio(_ name: String, _ isOn: Bool, _ toggle: @escaping () -> Void) -> NSView {
      let text = label(name, colour: isVideo ? .labelColor : .tertiaryLabelColor)
      let button = BarButton(
        isOn && isVideo ? "On" : "Off", look: .toggle, isOn: isOn, isEnabled: isVideo,
        padding: CGSize(width: 10, height: 3), help: name, handler: toggle)
      button.widthAnchor.constraint(equalToConstant: 48).isActive = true
      let spacer = NSView()
      spacer.setContentHuggingPriority(.init(1), for: .horizontal)
      return stack([text, spacer, button])
    }
    let spacer = NSView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    let cancel = BarButton("Cancel", look: .toggle, help: "Cancel (Esc)") { [self] in act(.cancel) }
    let record = BarButton("Record", look: .record, help: "Record (⌘⇧5)") { [self] in act(.record) }
    let buttons = stack([cancel, record])
    buttons.distribution = .fillEqually
    let title = stack([
      label(target.name, weight: .semibold), spacer, label(target.pixels, size: 12, colour: .secondaryLabelColor),
    ])
    let rows = [
      title, formats(fills: true),
      audio("System Audio", design.hasSystemAudio) { [self] in toggleSystemAudio() },
      audio("Microphone", design.hasMicrophone) { [self] in setMicrophone(!design.hasMicrophone) },
      buttons,
    ]
    let card = stack(rows, .vertical, spacing: 12)
    for row in rows { row.widthAnchor.constraint(equalToConstant: 228).isActive = true }
    return card
  }

  private func split() -> NSStackView {
    func audio(_ name: String, _ symbol: String, _ isOn: Bool, _ toggle: @escaping () -> Void) -> BarButton {
      BarButton(name, symbol: symbol, look: .toggle, isOn: isOn, help: "\(name), for video only", handler: toggle)
    }
    func record(_ title: String, _ format: Format) -> BarButton {
      let isLast = design.format == format
      return BarButton(
        title, symbol: "record.circle", look: isLast ? .record : .toggle,
        help: isLast ? "\(title) (⌘⇧5)" : title
      ) { [self] in
        design.format = format
        act(.record)
      }
    }
    func divider() -> NSView {
      let line = NSView()
      line.wantsLayer = true
      line.layer?.backgroundColor = NSColor.separatorColor.cgColor
      line.widthAnchor.constraint(equalToConstant: 1).isActive = true
      line.heightAnchor.constraint(equalToConstant: 20).isActive = true
      return line
    }
    return stack([
      audio("System Audio", "speaker.wave.2.fill", design.hasSystemAudio) { [self] in toggleSystemAudio() },
      audio("Microphone", "microphone.fill", design.hasMicrophone) { [self] in
        setMicrophone(!design.hasMicrophone)
      },
      record("Record Video", .video), divider(), record("Record GIF", .gif), divider(),
      BarButton("Cancel", look: .plain, help: "Cancel (Esc)") { [self] in act(.cancel) },
    ])
  }
}

/// The prototype's own control, not part of any design.
final class Switcher {
  private let panel = BarPanel()
  private let design: Design
  private let changed: () -> Void

  init(design: Design, changed: @escaping () -> Void) {
    self.changed = changed
    self.design = design
  }

  func show(on display: FrozenDisplay) {
    func picker<Value: CaseIterable & Equatable & RawRepresentable>(
      _ title: String, _ path: ReferenceWritableKeyPath<Design, Value>
    ) -> NSView where Value.RawValue == String {
      func step(_ symbol: String, _ by: Int) -> BarButton {
        BarButton(symbol: symbol, look: .plain, padding: CGSize(width: 6, height: 4)) { [self] in
          let all = Array(Value.allCases)
          let index = all.firstIndex(of: design[keyPath: path])!
          design[keyPath: path] = all[(index + by + all.count) % all.count]
          show(on: display)
          changed()
        }
      }
      let name = label("\(title): \(design[keyPath: path].rawValue)", size: 11, weight: .medium)
      return stack([step("chevron.left", -1), name, step("chevron.right", 1)], spacing: 2)
    }
    let content = stack(
      [
        label("PROTOTYPE", size: 11, weight: .bold), picker("Bar", \.bar), picker("Outline", \.outline),
        picker("Stop", \.stop),
      ], spacing: 12)
    content.edgeInsets = NSEdgeInsets(top: 4, left: 14, bottom: 4, right: 8)
    content.appearance = NSAppearance(named: .aqua)
    let size = content.fittingSize
    let root = FirstClickView(frame: CGRect(origin: .zero, size: size))
    root.wantsLayer = true
    root.layer?.backgroundColor = NSColor.systemYellow.cgColor
    root.layer?.cornerRadius = 8
    content.frame = root.bounds
    root.addSubview(content)
    panel.contentView = root
    let top = display.frame.minY + 44
    panel.setFrame(
      appKit(CGRect(x: display.frame.maxX - size.width - 12, y: top, width: size.width, height: size.height)),
      display: true)
    panel.orderFrontRegardless()
  }

  func close() { panel.orderOut(nil) }
}
