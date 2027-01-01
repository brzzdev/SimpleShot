import AppKit

/// B: like System Settings. One pane per feature, and setup is a pane too, so there is one window.
final class SidebarWindow: NSWindow, NSTableViewDataSource, NSTableViewDelegate {
  private let detail = NSViewController()
  private let panes: [(title: String, symbol: String, color: NSColor, view: NSView)]
  private let table = NSTableView()
  private static let width: CGFloat = 460

  init(_ parts: Parts, setup: NSView) {
    let model = parts.model
    let width = Self.width
    func shortcut(_ command: Command, _ title: String? = nil) -> (String, String?, NSView) {
      (title ?? command.title, nil, ShortcutField(command, model))
    }
    panes = [
      ("Setup", "checklist", .systemOrange, setup),
      ("General", "gearshape.fill", .systemGray, stack(.vertical, 16, [
        rows(width, [
          ("Open at login", nil, parts.miniSwitch("Open at login", \.opensAtLogin)),
          ("Hide menu bar icon", "Open SimpleShot again to get back to these settings.",
            parts.miniSwitch("Hide menu bar icon", \.hidesIcon)),
          ("Check for updates automatically", nil, parts.miniSwitch("Check for updates", \.updates)),
        ]),
        rows(width, [
          ("Save Folder", nil, stack(.horizontal, 8, [parts.folderPath(width: 180), parts.change()])),
          ("Also copy saved Captures", nil, parts.miniSwitch("Also copy saved Captures", \.copiesSaved)),
        ]),
        parts.about(),
      ])),
      ("Screenshots", "camera.fill", .systemBlue, stack(.vertical, 16, [
        rows(width, [shortcut(.screen), shortcut(.area), shortcut(.window), shortcut(.areaToClipboard)]),
        rows(width, [
          ("Format", nil, parts.format()),
          ("Background", "Puts the wallpaper behind a Window.", parts.miniSwitch("Background", \.showsBackground)),
          ("Trim to even padding", "Makes the space around an Area’s contents the same on every side.",
            parts.miniSwitch("Trim to even padding", \.trims)),
        ]),
      ])),
      ("Recordings", "record.circle", .systemRed, rows(width, [shortcut(.recording, "Start and stop")])),
      ("Text Recognition", "text.viewfinder", .systemIndigo, rows(width, [
        shortcut(.textRecognition, "Shortcut"),
        ("Keep line breaks", "Copies every line as shown, without joining wrapped ones.",
          parts.miniSwitch("Keep line breaks", \.keepsLineBreaks)),
      ])),
    ]
    super.init(contentRect: .zero, styleMask: [.closable, .fullSizeContentView, .titled], backing: .buffered, defer: false)
    table.addTableColumn(NSTableColumn())
    table.headerView = nil
    table.style = .sourceList
    table.rowHeight = 30
    table.dataSource = self
    table.delegate = self
    let scroll = NSScrollView()
    scroll.documentView = table
    scroll.drawsBackground = false
    let side = NSViewController()
    side.view = scroll
    detail.view = NSView()
    let split = NSSplitViewController()
    let sideItem = NSSplitViewItem(sidebarWithViewController: side)
    sideItem.minimumThickness = 190
    sideItem.maximumThickness = 190
    sideItem.canCollapse = false
    split.addSplitViewItem(sideItem)
    split.addSplitViewItem(NSSplitViewItem(viewController: detail))
    contentViewController = split
    toolbar = NSToolbar()
    toolbarStyle = .unified
    setContentSize(CGSize(width: 190 + width + 40, height: 440))
    let pane = UserDefaults.standard.object(forKey: "Pane").map { _ in UserDefaults.standard.integer(forKey: "Pane") }
    table.selectRowIndexes([pane ?? (model.notice == nil ? 2 : 0)], byExtendingSelection: false)
    model.observe(self) { [model] in
      let cell = $0.table.view(atColumn: 0, row: 0, makeIfNecessary: false)
      cell?.viewWithTag(1)?.isHidden = model.notice == nil
      $0.hasNotice = model.notice != nil
    }
  }
  private var hasNotice = false

  func numberOfRows(in tableView: NSTableView) -> Int { panes.count }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    let pane = panes[row]
    let icon = NSImageView(image: NSImage(systemSymbolName: pane.symbol, accessibilityDescription: nil)!)
    icon.contentTintColor = pane.color
    icon.widthAnchor.constraint(equalToConstant: 20).isActive = true
    let badge = NSImageView(
      image: NSImage(systemSymbolName: "exclamationmark.circle.fill", accessibilityDescription: "Not finished")!)
    badge.contentTintColor = .systemOrange
    badge.tag = 1
    badge.isHidden = row != 0 || !hasNotice
    return stack(.horizontal, 6, [icon, label(pane.title), NSView(), badge])
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    guard panes.indices.contains(table.selectedRow) else { return }
    let pane = panes[table.selectedRow]
    title = pane.title
    detail.view.subviews.forEach { $0.removeFromSuperview() }
    pane.view.translatesAutoresizingMaskIntoConstraints = false
    detail.view.addSubview(pane.view)
    NSLayoutConstraint.activate([
      pane.view.topAnchor.constraint(equalTo: detail.view.safeAreaLayoutGuide.topAnchor, constant: 12),
      pane.view.centerXAnchor.constraint(equalTo: detail.view.centerXAnchor),
      pane.view.widthAnchor.constraint(equalToConstant: Self.width),
    ])
  }
}
