import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private var chooser: Chooser?
  private var isFreezing = false
  private var look = Look(.cleanShot)
  private var options = Options()
  private var preview: PreviewWindow?
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private var testWindows: TestWindows?

  func applicationDidFinishLaunching(_ notification: Notification) {
    statusItem.button?.image = NSImage(
      systemSymbolName: "viewfinder", accessibilityDescription: "SimpleShot Prototype")
    let menu = NSMenu()
    menu.delegate = self
    statusItem.menu = menu
    registerHotKeys()
  }

  func applicationDidBecomeActive(_ notification: Notification) { chooser?.render() }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    menu.addItem(actionItem("Choose an Area   ⌃⌥⌘4") { [self] in choose(.area) })
    menu.addItem(actionItem("Choose a Window   ⌃⌥⌘5") { [self] in choose(.window) })
    menu.addItem(actionItem("Take the Screen   ⌃⌥⌘3") { [self] in takeScreen() })
    menu.addItem(.separator())
    menu.addItem(.sectionHeader(title: "Look (Tab while choosing)"))
    for variant in Look.Variant.allCases {
      menu.addItem(actionItem(variant.rawValue, isOn: look.variant == variant) { [self] in
        look = Look(variant)
      })
    }
    menu.addItem(.sectionHeader(title: "Mix your own"))
    menu.addItem(submenu("Aiming", \.look.aim))
    menu.addItem(submenu("Dimming", \.look.dimming))
    menu.addItem(submenu("Letting go", \.look.release))
    menu.addItem(submenu("Window highlight", \.look.highlight))
    menu.addItem(.sectionHeader(title: "Options"))
    menu.addItem(submenu("Hide from the desktop", \.options.hidden))
    menu.addItem(submenu("Sizes in", \.options.unit))
    menu.addItem(actionItem("Pointer in the Screenshot", isOn: options.showsPointer) { [self] in
      options.showsPointer.toggle()
    })
    menu.addItem(actionItem("Position before drawing", isOn: options.showsPosition) { [self] in
      options.showsPosition.toggle()
    })
    menu.addItem(.separator())
    menu.addItem(actionItem("Open test windows") { [self] in testWindows = TestWindows() })
    menu.addItem(actionItem("Quit") { NSApp.terminate(nil) })
  }

  private func submenu<Value: CaseIterable & Equatable & RawRepresentable>(
    _ title: String, _ path: ReferenceWritableKeyPath<AppDelegate, Value>
  ) -> NSMenuItem where Value.RawValue == String {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    let menu = NSMenu()
    for value in Value.allCases {
      menu.addItem(actionItem(value.rawValue, isOn: self[keyPath: path] == value) { [self] in
        self[keyPath: path] = value
      })
    }
    item.submenu = menu
    return item
  }

  private func freeze(_ use: @escaping (Freeze) async -> Void) {
    guard chooser == nil, !isFreezing else { return }
    isFreezing = true
    let hadPreview = preview?.isVisible == true
    preview?.orderOut(nil)
    Task {
      defer { isFreezing = false }
      do {
        if hadPreview { try await Task.sleep(for: .milliseconds(80)) }
        await use(try await Freeze.take(options))
      } catch {
        let alert = NSAlert(error: error)
        alert.informativeText = "Allow SimpleShot Prototype under Screen Recording, then try again."
        NSApp.activate()
        alert.runModal()
      }
    }
  }

  func choose(_ mode: Chooser.Mode) {
    freeze { [self] freeze in
      let chooser = Chooser(freeze: freeze, look: look, mode: mode, options: options) { [self] choice in
        look = self.chooser?.look ?? look
        self.chooser = nil
        guard let choice else { return }
        Task { await show(choice, from: freeze) }
      }
      self.chooser = chooser
      Task {
        await freeze.loadWindows()
        self.chooser?.render()
      }
      // Showing the overlay takes focus, which changes how the front window looks.
      try? await Task.sleep(for: .milliseconds(10))
      chooser.show()
    }
  }

  func takeScreen() {
    let pointer = CGEvent(source: nil)?.location ?? .zero
    freeze { [self] freeze in
      guard let display = freeze.display(at: pointer) else { return }
      present([("The Screen with the pointer", display.image)], from: freeze)
    }
  }

  private func show(_ choice: Chooser.Choice, from freeze: Freeze) async {
    switch choice {
    case .area(let rect, let display):
      guard let image = display.crop(rect) else { return }
      present([("Area", image)], from: freeze)
    case .window(let window):
      let frozen = await window.whenFrozen()
      // Long enough for an app that stopped drawing behind the overlay to catch up.
      try? await Task.sleep(for: .milliseconds(150))
      let now = await window.captureNow()
      let pictures = [("When the screen froze", frozen), ("When you chose it", now)]
      present(pictures.compactMap { title, image in image.map { (title, $0) } }, from: freeze)
    }
  }

  private func present(_ pictures: [(title: String, image: CGImage)], from freeze: Freeze) {
    func milliseconds(_ duration: Duration) -> String { "\(Int(duration / .milliseconds(1))) ms" }
    var details = "Froze \(freeze.displays.count) display(s) in \(milliseconds(freeze.frozenIn))."
    if let ready = freeze.windowsReadyIn {
      details += " \(freeze.windows.count) windows ready \(milliseconds(ready)) later,"
      details += " \(freeze.megabytes) MB in all."
    }
    let preview = PreviewWindow(pictures, details: details)
    self.preview = preview
    NSApp.activate()
    preview.makeKeyAndOrderFront(nil)
  }

  private func registerHotKeys() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var id = EventHotKeyID()
        GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &id)
        let key = id.id
        MainActor.assumeIsolated {
          switch key {
          case 3: delegate.takeScreen()
          case 4: delegate.choose(.area)
          default: delegate.choose(.window)
          }
        }
        return noErr
      }, 1, &spec, nil, nil)
    for (id, code) in [(3, kVK_ANSI_3), (4, kVK_ANSI_4), (5, kVK_ANSI_5)] {
      var reference: EventHotKeyRef?
      RegisterEventHotKey(
        UInt32(code), UInt32(cmdKey | controlKey | optionKey), EventHotKeyID(signature: 0, id: UInt32(id)),
        GetApplicationEventTarget(), 0, &reference)
    }
  }
}

final class MenuAction: NSObject {
  private let handler: () -> Void
  init(_ handler: @escaping () -> Void) { self.handler = handler }
  @objc func run() { handler() }
}

func actionItem(_ title: String, isOn: Bool = false, handler: @escaping () -> Void) -> NSMenuItem {
  let action = MenuAction(handler)
  let item = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: "")
  item.representedObject = action
  item.state = isOn ? .on : .off
  item.target = action
  return item
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApp.run()
