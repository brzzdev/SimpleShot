import AppKit
import Carbon.HIToolbox

/// Click it, then press the new shortcut. Esc keeps the old one, and Delete removes it.
final class ShortcutField: NSButton {
  static var isRecording = false { didSet { hotKeys?.update(isPaused: isRecording) } }
  static var hotKeys: HotKeys?

  private let command: Command
  private var isRecording = false
  private let model: Model
  private let popover = NSPopover()
  private let hint = NSTextField(wrappingLabelWithString: "")

  init(_ command: Command, _ model: Model) {
    self.command = command
    self.model = model
    super.init(frame: .zero)
    bezelStyle = .push
    setButtonType(.momentaryPushIn)
    target = self
    action = #selector(clicked)
    setAccessibilityLabel("\(command.title) shortcut")
    widthAnchor.constraint(equalToConstant: 128).isActive = true
    hint.preferredMaxLayoutWidth = 220
    hint.alignment = .center
    let content = NSViewController()
    content.view = padded(hint, 12)
    popover.contentViewController = content
    popover.behavior = .applicationDefined
    popover.animates = false
    model.observe(self) { $0.update() }
  }
  required init?(coder: NSCoder) { fatalError() }

  override var acceptsFirstResponder: Bool { true }

  private func update() {
    guard !isRecording else { return }
    let shortcut = model.shortcuts[command] ?? nil
    title = shortcut?.text ?? "Add Shortcut"
    let clashes = model.clashes(command)
    image = clashes ? NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "Off")?
      .withSymbolConfiguration(.init(paletteColors: [.white, .systemOrange])) : nil
    imagePosition = clashes ? .imageLeading : .noImage
    toolTip = clashes ? "Off while macOS uses it" : nil
  }

  @objc private func clicked() {
    guard !isRecording else { return finish() }
    window?.makeFirstResponder(self)
    isRecording = true
    Self.isRecording = true
    image = nil
    imagePosition = .noImage
    title = "Type shortcut"
    bezelColor = .controlAccentColor
    say((model.shortcuts[command] ?? nil) == nil ? "Esc cancels." : "Delete removes it. Esc cancels.")
  }

  private func say(_ text: String) {
    hint.stringValue = text
    popover.contentSize = popover.contentViewController!.view.fittingSize
    popover.show(relativeTo: bounds, of: self, preferredEdge: .maxY)
  }

  private func finish() {
    guard isRecording else { return }
    isRecording = false
    Self.isRecording = false
    bezelColor = nil
    popover.close()
    update()
  }

  override func resignFirstResponder() -> Bool {
    finish()
    return super.resignFirstResponder()
  }

  override func flagsChanged(with event: NSEvent) {
    guard isRecording else { return super.flagsChanged(with: event) }
    let symbols = Shortcut.symbols(event.modifierFlags)
    title = symbols.isEmpty ? "Type shortcut" : symbols + "…"
  }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard isRecording, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
    take(event)
    return true
  }

  override func keyDown(with event: NSEvent) {
    guard isRecording else { return super.keyDown(with: event) }
    take(event)
  }

  private func take(_ event: NSEvent) {
    let shortcut = Shortcut(Int(event.keyCode), event.modifierFlags)
    note("field \(command.title) got \(shortcut.text)")
    if shortcut.modifiers.isEmpty {
      if shortcut.key == kVK_Escape { return finish() }
      if shortcut.key == kVK_Delete || shortcut.key == kVK_ForwardDelete {
        model.shortcuts[command] = .some(nil)
        return finish()
      }
    }
    guard !shortcut.modifiers.subtracting(.shift).isEmpty || Shortcut.functionKeys.contains(shortcut.key) else {
      return say("Include ⌘, ⌃, or ⌥.")
    }
    if let other = Command.allCases.first(where: { $0 != command && model.shortcuts[$0] == shortcut }) {
      return say("\(shortcut.text) is already used for \(other.title).")
    }
    model.shortcuts[command] = shortcut
    finish()
  }
}

/// Real global shortcuts, only with `-HotKeys YES`, to see how they and the field get on.
final class HotKeys {
  private let model: Model
  private var references: [EventHotKeyRef] = []

  init(_ model: Model) {
    self.model = model
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var id = EventHotKeyID()
        GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &id)
        let command = Command(rawValue: id.id)!
        MainActor.assumeIsolated { note("global \(command.title)") }
        return noErr
      }, 1, &spec, nil, nil)
    update(isPaused: false)
  }

  func update(isPaused: Bool) {
    references.forEach { UnregisterEventHotKey($0) }
    references = []
    guard !isPaused || UserDefaults.standard.bool(forKey: "NeverPause") else { return }
    for (command, shortcut) in model.shortcuts {
      guard let shortcut else { continue }
      var reference: EventHotKeyRef?
      RegisterEventHotKey(
        UInt32(shortcut.key), UInt32(shortcut.carbonModifiers), EventHotKeyID(signature: 0, id: command.rawValue),
        GetApplicationEventTarget(), 0, &reference)
      if let reference { references.append(reference) }
    }
  }
}
