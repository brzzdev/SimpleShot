import AppKit

/// A: the usual Mac settings window. Panes by kind of setting, with every shortcut in one list.
final class TabsWindow: NSWindow {
  init(_ parts: Parts) {
    super.init(contentRect: .zero, styleMask: [.closable, .titled], backing: .buffered, defer: false)
    let tabs = Panes()
    tabs.tabStyle = .toolbar
    let model = parts.model

    let keepsIcon = caption("Open SimpleShot again to get back to these settings.", width: 300)
    add(tabs, "General", "gearshape", stack(.vertical, 12, [
      form([
        ("Start-up:", parts.toggle("Open at login", \.opensAtLogin)),
        ("Menu bar:", stack(.vertical, 4, [parts.toggle("Hide menu bar icon", \.hidesIcon), keepsIcon])),
        ("Updates:", stack(.horizontal, 12, [
          parts.toggle("Check automatically", \.updates), button("Check Now") {},
        ])),
      ]),
      parts.about(),
    ]))

    let list = form(Command.allCases.map { ($0.title + ":", ShortcutField($0, model)) })
    add(tabs, "Shortcuts", "command", stack(.vertical, 16, [parts.notice(width: 440), list, parts.restore()]))

    add(tabs, "Captures", "camera.viewfinder", form([
      ("Save Folder:", stack(.horizontal, 10, [parts.folderPath(width: 200), parts.change()])),
      ("After saving:", parts.toggle("Also copy to the clipboard", \.copiesSaved)),
      ("Screenshot format:", parts.format()),
      ("Window Screenshots:", parts.toggle("Add the wallpaper as a Background", \.showsBackground)),
      ("Area Screenshots:", parts.toggle("Trim to even padding", \.trims)),
      ("Text Recognition:", parts.toggle("Keep line breaks", \.keepsLineBreaks)),
    ]))
    contentViewController = tabs
    toolbarStyle = .preference
    tabs.selectedTabViewItemIndex = UserDefaults.standard.integer(forKey: "Pane")
  }

  private func add(_ tabs: NSTabViewController, _ title: String, _ symbol: String, _ content: NSView) {
    let controller = NSViewController()
    controller.title = title
    controller.view = padded(content, 20)
    controller.view.widthAnchor.constraint(equalToConstant: 480).isActive = true
    let item = NSTabViewItem(viewController: controller)
    item.label = title
    item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
    tabs.addTabViewItem(item)
  }

  private func form(_ items: [(String, NSView)]) -> NSView {
    let grid = NSGridView(views: items.map { [label($0.0), $0.1] })
    grid.column(at: 0).xPlacement = .trailing
    grid.column(at: 0).width = 150
    grid.rowSpacing = 12
    grid.columnSpacing = 8
    grid.rowAlignment = .firstBaseline
    return grid
  }
}

private final class Panes: NSTabViewController {
  override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
    super.tabView(tabView, didSelect: tabViewItem)
    fit()
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    fit()
  }

  private func fit() {
    let tabViewItem = tabView.selectedTabViewItem
    guard let window = view.window, let pane = tabViewItem?.view else { return }
    window.title = tabViewItem?.label ?? ""
    let size = window.frameRect(forContentRect: CGRect(origin: .zero, size: pane.fittingSize)).size
    let top = window.frame.maxY
    window.setFrame(
      CGRect(x: window.frame.minX, y: top - size.height, width: size.width, height: size.height), display: true)
  }
}
