import AppKit

final class Handler: NSObject {
  private let run: () -> Void
  init(_ run: @escaping () -> Void) { self.run = run }
  @objc func fire() { run() }
}

nonisolated(unsafe) private var handlerKey: UInt8 = 0
extension NSControl {
  func onAction(_ run: @escaping () -> Void) {
    let handler = Handler(run)
    objc_setAssociatedObject(self, &handlerKey, handler, .OBJC_ASSOCIATION_RETAIN)
    target = handler
    action = #selector(Handler.fire)
  }
}

func label(_ text: String, _ style: NSFont.TextStyle = .body, _ color: NSColor = .labelColor) -> NSTextField {
  let label = NSTextField(labelWithString: text)
  label.font = .preferredFont(forTextStyle: style)
  label.textColor = color
  return label
}

func caption(_ text: String, width: CGFloat) -> NSTextField {
  let label = NSTextField(wrappingLabelWithString: text)
  label.font = .preferredFont(forTextStyle: .subheadline)
  label.textColor = .secondaryLabelColor
  label.preferredMaxLayoutWidth = width
  label.isSelectable = false
  return label
}

func button(_ title: String, _ run: @escaping () -> Void) -> NSButton {
  let button = NSButton(title: title, target: nil, action: nil)
  button.onAction(run)
  return button
}

func stack(_ axis: NSUserInterfaceLayoutOrientation, _ spacing: CGFloat, _ views: [NSView]) -> NSStackView {
  let stack = NSStackView(views: views)
  stack.orientation = axis
  stack.spacing = spacing
  stack.alignment = axis == .vertical ? .leading : .centerY
  return stack
}

func padded(_ view: NSView, _ inset: CGFloat) -> NSView {
  let outer = NSView()
  view.translatesAutoresizingMaskIntoConstraints = false
  outer.addSubview(view)
  NSLayoutConstraint.activate([
    view.topAnchor.constraint(equalTo: outer.topAnchor, constant: inset),
    view.bottomAnchor.constraint(equalTo: outer.bottomAnchor, constant: -inset),
    view.leadingAnchor.constraint(equalTo: outer.leadingAnchor, constant: inset),
    view.trailingAnchor.constraint(equalTo: outer.trailingAnchor, constant: -inset),
  ])
  return outer
}

final class Parts {
  let model: Model
  let openSetup: () -> Void
  init(_ model: Model, openSetup: @escaping () -> Void) {
    self.model = model
    self.openSetup = openSetup
  }

  func toggle(_ title: String, _ path: ReferenceWritableKeyPath<Model, Bool>) -> NSButton {
    let box = NSButton(checkboxWithTitle: title, target: nil, action: nil)
    box.onAction { [model, unowned box] in model[keyPath: path] = box.state == .on }
    model.observe(box) { [model] in $0.state = model[keyPath: path] ? .on : .off }
    return box
  }

  func miniSwitch(_ title: String, _ path: ReferenceWritableKeyPath<Model, Bool>) -> NSSwitch {
    let control = NSSwitch()
    control.controlSize = .mini
    control.setAccessibilityLabel(title)
    control.onAction { [model, unowned control] in model[keyPath: path] = control.state == .on }
    model.observe(control) { [model] in $0.state = model[keyPath: path] ? .on : .off }
    return control
  }

  func format() -> NSPopUpButton {
    let popUp = NSPopUpButton()
    popUp.addItems(withTitles: ["JXL", "WebP"])
    popUp.setAccessibilityLabel("Screenshot format")
    popUp.onAction { [model, unowned popUp] in model.isWebP = popUp.indexOfSelectedItem == 1 }
    model.observe(popUp) { [model] in $0.selectItem(at: model.isWebP ? 1 : 0) }
    return popUp
  }

  func folderPath(width: CGFloat) -> NSView {
    let icon = NSImageView(image: NSWorkspace.shared.icon(for: .folder))
    icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
    icon.heightAnchor.constraint(equalToConstant: 18).isActive = true
    let name = label("")
    name.lineBreakMode = .byTruncatingMiddle
    name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    name.widthAnchor.constraint(lessThanOrEqualToConstant: width).isActive = true
    model.observe(name) { [model] in
      $0.stringValue = model.isFolderMissing ? "Can’t find “\(model.folder.lastPathComponent)”" : model.folderName
      $0.textColor = model.isFolderMissing ? .systemRed : .labelColor
      $0.toolTip = model.folderName
    }
    return stack(.horizontal, 6, [icon, name])
  }

  func change() -> NSButton {
    button("Change…") { [model] in
      let panel = NSOpenPanel()
      panel.canChooseDirectories = true
      panel.canChooseFiles = false
      panel.canCreateDirectories = true
      panel.prompt = "Choose"
      guard panel.runModal() == .OK, let url = panel.url else { return }
      model.folder = url
      model.isFolderMissing = false
    }
  }

  /// Shown only while something from setup is undone. Setup does the fixing.
  func notice(width: CGFloat) -> NSView {
    let icon = NSImageView(
      image: NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "Warning")!)
    icon.contentTintColor = .systemOrange
    let text = NSTextField(wrappingLabelWithString: "")
    text.isSelectable = false
    text.preferredMaxLayoutWidth = width - 150
    let row = stack(.horizontal, 8, [icon, text, NSView(), button("Open Setup…", openSetup)])
    let box = card(padded(row, 10))
    box.fillColor = .systemOrange.withAlphaComponent(0.12)
    box.widthAnchor.constraint(equalToConstant: width).isActive = true
    model.observe(box) { [model, weak text] box in
      box.isHidden = model.notice == nil
      text?.stringValue = model.notice ?? ""
    }
    return box
  }

  func restore() -> NSButton {
    let restore = button("Restore Defaults") { [model] in
      model.shortcuts = Dictionary(uniqueKeysWithValues: Command.allCases.map { ($0, $0.usual) })
    }
    restore.toolTip = "Restores every shortcut"
    model.observe(restore) { [model] in
      $0.isEnabled = Command.allCases.contains { model.shortcuts[$0] != .some($0.usual) }
    }
    return restore
  }

  func about() -> NSView {
    stack(.horizontal, 8, [
      label("SimpleShot 1.0", .subheadline, .secondaryLabelColor), NSView(),
      button("Licences…") {}, button("Quit SimpleShot") { NSApp.terminate(nil) },
    ])
  }
}

func card(_ content: NSView) -> NSBox {
  let box = NSBox()
  box.boxType = .custom
  box.borderWidth = 0
  box.cornerRadius = 10
  box.fillColor = .quaternarySystemFill
  box.contentViewMargins = .zero
  box.contentView = content
  return box
}

/// Rows in one rounded box, with a line between each.
func rows(_ width: CGFloat, _ items: [(String, String?, NSView)]) -> NSView {
  let column = stack(.vertical, 0, [])
  for (index, item) in items.enumerated() {
    if index > 0 {
      let line = NSBox()
      line.boxType = .separator
      column.addArrangedSubview(line)
      line.widthAnchor.constraint(equalToConstant: width - 20).isActive = true
    }
    var words: [NSView] = [label(item.0)]
    if let detail = item.1 { words.append(caption(detail, width: width - 120)) }
    let text = stack(.vertical, 1, words)
    let row = stack(.horizontal, 8, [text, NSView(), item.2])
    column.addArrangedSubview(row)
    row.widthAnchor.constraint(equalToConstant: width - 20).isActive = true
    row.heightAnchor.constraint(greaterThanOrEqualToConstant: 34).isActive = true
    row.heightAnchor.constraint(greaterThanOrEqualTo: text.heightAnchor, constant: 14).isActive = true
  }
  let inset = NSView()
  column.translatesAutoresizingMaskIntoConstraints = false
  inset.addSubview(column)
  NSLayoutConstraint.activate([
    column.topAnchor.constraint(equalTo: inset.topAnchor),
    column.bottomAnchor.constraint(equalTo: inset.bottomAnchor),
    column.leadingAnchor.constraint(equalTo: inset.leadingAnchor, constant: 10),
    column.trailingAnchor.constraint(equalTo: inset.trailingAnchor, constant: -10),
  ])
  return card(inset)
}
