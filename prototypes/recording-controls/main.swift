import AVFoundation
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private enum State {
    case choosing(Chooser)
    case idle
    case ready(Target, Bar, Outline?)
    case recording(Recorder, StopButton, Outline?)
    case working
  }

  private let design = Design()
  private lazy var hotKeys = HotKeys { [self] key in
    note("pressed \(key)")
    key == .escape ? cancel() : shortcutPressed()
  }
  private var lastApp: NSRunningApplication?
  private let menu = NSMenu()
  private var preview: PreviewWindow?
  private var state = State.idle
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private lazy var switcher = Switcher(design: design) { [self] in showControls() }

  func applicationDidFinishLaunching(_ notification: Notification) {
    if UserDefaults.standard.string(forKey: "Mode") == "Dark" { NSApp.appearance = NSAppearance(named: .darkAqua) }
    setIdleIcon(statusItem)
    menu.delegate = self
    statusItem.menu = menu
    statusItem.isVisible = !UserDefaults.standard.bool(forKey: "HideIcon")
    hotKeys.hold(.record)
    remember(NSWorkspace.shared.frontmostApplication)
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { [self] notification in
      let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
      MainActor.assumeIsolated { remember(app) }
    }
  }

  private func remember(_ app: NSRunningApplication?) {
    note("active \(app?.localizedName ?? "none")")
    if app?.processIdentifier != getpid() { lastApp = app }
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    menu.addItem(actionItem("Record   ⌃⌥⌘5") { [self] in shortcutPressed() })
    menu.addItem(.separator())
    addPicker("Bar", \.bar)
    addPicker("Outline", \.outline)
    addPicker("Stop button", \.stop)
    menu.addItem(.separator())
    menu.addItem(actionItem("Hide this icon until recording   (⌃⌥⌘5 still works)") { [self] in
      statusItem.isVisible = false
    })
    menu.addItem(actionItem("Quit") { NSApp.terminate(nil) })
  }

  private func addPicker<Value: CaseIterable & Equatable & RawRepresentable>(
    _ title: String, _ path: ReferenceWritableKeyPath<Design, Value>
  ) where Value.RawValue == String {
    menu.addItem(.sectionHeader(title: title))
    for value in Value.allCases {
      menu.addItem(actionItem(value.rawValue, isOn: design[keyPath: path] == value) { [self] in
        design[keyPath: path] = value
        showControls()
      })
    }
  }

  private func shortcutPressed() {
    switch state {
    case .choosing, .working: break
    case .idle: choose()
    case .ready: record()
    case .recording(let recorder, _, _): stop(recorder)
    }
  }

  private func choose() {
    state = .working
    preview?.close()
    Task {
      do {
        let freeze = try await Freeze.take()
        let chooser = Chooser(freeze: freeze) { [self] target in chosen(target) }
        state = .choosing(chooser)
        Task { await freeze.loadWindows() }
        try await Task.sleep(for: .milliseconds(10))
        chooser.show()
      } catch {
        state = .idle
        show(error, "Allow SimpleShot Recording Prototype under Screen Recording, then open it again.")
      }
    }
  }

  private func chosen(_ target: Target?) {
    guard case .choosing(let chooser) = state else { return }
    state = .working
    Task {
      // The frozen screen still shows the app as active, so it hides the moment of changing back.
      await giveFocusBack()
      chooser.close()
      guard let target else {
        state = .idle
        return
      }
      let bar = Bar(design: design, target: target, setMicrophone: { [self] in setMicrophone($0) }) {
        [self] action in
        action == .cancel ? cancel() : record()
      }
      var outline: Outline?
      if case .area(let rect, let display) = target { outline = Outline(area: rect, display: display) }
      state = .ready(target, bar, outline)
      hotKeys.hold(.escape)
      showControls()
    }
  }

  private func giveFocusBack() async {
    guard let lastApp else { return }
    let start = ContinuousClock.now
    NSApp.yieldActivation(to: lastApp)
    let accepted = lastApp.activate()
    while NSWorkspace.shared.frontmostApplication != lastApp, ContinuousClock.now - start < .milliseconds(500) {
      try? await Task.sleep(for: .milliseconds(5))
    }
    let isBack = NSWorkspace.shared.frontmostApplication == lastApp
    note("focus back: \(isBack) accepted: \(accepted) in \((ContinuousClock.now - start) / .milliseconds(1)) ms")
  }

  private func showControls() {
    guard case .ready(let target, let bar, let outline) = state else { return }
    bar.show()
    outline?.show(design.outline, isRecording: false)
    switcher.show(on: target.display)
  }

  private func cancel() {
    guard case .ready(_, let bar, let outline) = state else { return }
    bar.panel.orderOut(nil)
    hotKeys.release(.escape)
    outline?.close()
    state = .idle
    switcher.close()
  }

  private func record() {
    guard case .ready(let target, let bar, let outline) = state else { return }
    state = .working
    hotKeys.release(.escape)
    bar.panel.orderOut(nil)
    switcher.close()
    outline?.show(design.outline, isRecording: true)
    note("bar gone, active app: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none")")
    Task {
      let recorder = Recorder()
      // Shown before the sound, so the menu bar has settled by the first frame.
      let button = StopButton(item: statusItem, menu: menu, style: design.stop) { [self] in
        note("stop clicked")
        stop(recorder)
      }
      await play("begin_record")
      do {
        try await recorder.start(target, design: design) { [self] error in
          ended(recorder, target: target, error: error)
        }
        button.startCounting()
        state = .recording(recorder, button, outline)
      } catch {
        button.close()
        outline?.close()
        state = .idle
        show(error, "The Recording didn't start.")
      }
    }
  }

  private func stop(_ recorder: Recorder) {
    Task { await recorder.stop() }
  }

  private func ended(_ recorder: Recorder, target: Target, error: Error?) {
    guard case .recording(_, let button, let outline) = state else { return }
    button.close()
    outline?.close()
    state = .idle
    if let error { return show(error, "The Recording stopped early.") }
    Task {
      await play("end_record")
      let kind = design.format == .gif ? "You chose GIF. This is the video it would be made from" : "Video"
      let preview = PreviewWindow(recorder.url, title: "\(kind), \(target.pixels). Nothing is saved.")
      self.preview = preview
      NSApp.activate(ignoringOtherApps: true)
      preview.makeKeyAndOrderFront(nil)
    }
  }

  private func setMicrophone(_ isOn: Bool) {
    guard isOn else {
      design.hasMicrophone = false
      return showControls()
    }
    Task {
      design.hasMicrophone = await AVCaptureDevice.requestAccess(for: .audio)
      showControls()
    }
  }

  private func play(_ name: String) async {
    let folder = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system"
    guard let sound = NSSound(contentsOfFile: "\(folder)/\(name).caf", byReference: true) else {
      return note("no sound \(name)")
    }
    sound.play()
    note("sound \(name) \(sound.duration) s")
    try? await Task.sleep(for: .seconds(sound.duration))
  }

  private func show(_ error: Error, _ advice: String) {
    note("error \(error)")
    let alert = NSAlert(error: error)
    alert.informativeText = advice
    NSApp.activate(ignoringOtherApps: true)
    alert.runModal()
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
