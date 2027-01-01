import AppKit

func setupSteps(_ parts: Parts, width: CGFloat) -> NSView {
  let model = parts.model
  func step(_ title: String, _ detail: String, _ isDone: @escaping () -> Bool, _ control: NSView) -> NSView {
    let icon = NSImageView()
    icon.symbolConfiguration = .init(textStyle: .title2)
    model.observe(icon) {
      $0.image = NSImage(
        systemSymbolName: isDone() ? "checkmark.circle.fill" : "circle",
        accessibilityDescription: isDone() ? "Done" : "Not done")
      $0.contentTintColor = isDone() ? .systemGreen : .tertiaryLabelColor
    }
    let words = stack(.vertical, 2, [label(title, .headline), caption(detail, width: width - 200)])
    let row = stack(.horizontal, 10, [icon, words, NSView(), control])
    row.widthAnchor.constraint(equalToConstant: width).isActive = true
    return row
  }
  let allow = button("Allow…") { model.situation = .ready }
  model.observe(allow) { $0.isHidden = model.situation != .permission }
  let keyboard = button("Open Settings…") { model.situation = .ready }
  model.observe(keyboard) { $0.isHidden = model.situation != .clash }
  return stack(.vertical, 18, [
    step("Screen Recording", "Lets SimpleShot see the screen. macOS asks twice.",
      { model.situation != .permission }, allow),
    step("Save Folder", "Saves Captures in Pictures ▸ SimpleShot, unless you choose another folder.",
      { !model.isFolderMissing }, parts.change()),
    step("macOS’s shortcuts", "Turn off ⇧⌘3, ⇧⌘4, and ⇧⌘5 in macOS, so SimpleShot can use them.",
      { model.situation != .clash }, keyboard),
  ])
}

final class SetupWindow: NSWindow {
  init(_ parts: Parts) {
    super.init(contentRect: .zero, styleMask: [.closable, .titled], backing: .buffered, defer: false)
    title = "Set Up SimpleShot"
    let done = button("Done") { [unowned self] in close() }
    done.keyEquivalent = "\r"
    let bottom = stack(.horizontal, 8, [parts.toggle("Open at login", \.opensAtLogin), NSView(), done])
    bottom.widthAnchor.constraint(equalToConstant: 440).isActive = true
    contentView = padded(stack(.vertical, 22, [setupSteps(parts, width: 440), bottom]), 20)
    setContentSize(contentView!.fittingSize)
  }
}
