import AppKit

enum Layout: String, CaseIterable {
  case tabs = "A  Tabs"
  case sidebar = "B  Sidebar"
  case onePage = "C  One page"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  private let model = Model()
  private lazy var parts = Parts(model) { [self] in openSetup() }
  private var layout = Layout.allCases.first { $0.rawValue.hasPrefix(UserDefaults.standard.string(forKey: "Layout") ?? "A") }!
  private var settings: NSWindow?
  private var setup: NSWindow?
  private let strip = NSPanel(
    contentRect: .zero, styleMask: [.nonactivatingPanel, .hudWindow, .titled, .utilityWindow], backing: .buffered, defer: false)
  private let name = label("")

  func applicationDidFinishLaunching(_ notification: Notification) {
    let defaults = UserDefaults.standard
    if defaults.string(forKey: "Mode") == "Dark" { NSApp.appearance = NSAppearance(named: .darkAqua) }
    if let start = defaults.string(forKey: "Situation") {
      model.situation = Situation.allCases.first { $0.rawValue.hasPrefix(start) } ?? .ready
    }
    if defaults.bool(forKey: "LongFolder") {
      model.folder = URL.homeDirectory.appending(path: "Documents/Made-up Projects/Website redesign/Reference/Screenshots and Recordings")
    }
    if defaults.bool(forKey: "HotKeys") { ShortcutField.hotKeys = HotKeys(model) }
    addMenu()
    addStrip()
    showSettings()
    if defaults.bool(forKey: "Setup") { openSetup() }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    showSettings()
    return false
  }

  private func addMenu() {
    let app = NSMenu()
    app.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
    app.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    let item = NSMenuItem()
    item.submenu = app
    NSApp.mainMenu = NSMenu()
    NSApp.mainMenu?.addItem(item)
  }

  private func addStrip() {
    strip.title = "Prototype. Nothing is saved"
    strip.level = .floating
    let situations = NSPopUpButton()
    situations.addItems(withTitles: Situation.allCases.map(\.rawValue))
    situations.onAction { [model, unowned situations] in
      model.situation = Situation.allCases[situations.indexOfSelectedItem]
    }
    model.observe(situations) { [model] in $0.selectItem(withTitle: model.situation.rawValue) }
    name.alignment = .center
    name.widthAnchor.constraint(equalToConstant: 90).isActive = true
    let content = padded(stack(.horizontal, 8, [
      button("◀") { [self] in step(-1) }, name, button("▶") { [self] in step(1) },
      situations, parts.toggle("Save Folder missing", \.isFolderMissing),
      button("Setup") { [self] in openSetup() },
      button("Light/Dark") {
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        NSApp.appearance = NSAppearance(named: isDark ? .aqua : .darkAqua)
      },
    ]), 10)
    strip.contentView = content
    strip.setContentSize(content.fittingSize)
    if let screen = NSScreen.main {
      strip.setFrameOrigin(CGPoint(x: screen.frame.midX - strip.frame.width / 2, y: screen.visibleFrame.minY + 8))
    }
    strip.orderFrontRegardless()
  }

  private func step(_ by: Int) {
    let all = Layout.allCases
    layout = all[(all.firstIndex(of: layout)! + by + all.count) % all.count]
    settings?.close()
    settings = nil
    showSettings()
  }

  private func showSettings() {
    name.stringValue = layout.rawValue
    let window = settings ?? make()
    if settings == nil { place(window) }
    settings = window
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }

  private func make() -> NSWindow {
    switch layout {
    case .onePage: OnePageWindow(parts)
    case .sidebar: SidebarWindow(parts, setup: setupSteps(parts, width: 460))
    case .tabs: TabsWindow(parts)
    }
  }

  private func place(_ window: NSWindow) {
    window.isReleasedWhenClosed = false
    window.center()
    if let screen = NSScreen.main { window.setFrameTopLeftPoint(CGPoint(x: window.frame.minX, y: screen.visibleFrame.maxY - 20)) }
  }

  private func openSetup() {
    let window = setup ?? SetupWindow(parts)
    if setup == nil { place(window) }
    setup = window
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApp.run()
