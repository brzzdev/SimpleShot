import AppKit

/// B, the chosen one: like System Settings, with one pane per feature. Setup keeps its own window.
final class SidebarWindow: NSWindow, NSTableViewDataSource, NSTableViewDelegate {
  private let detail = NSViewController()
  private let notice: NSView
  private let panes: [(title: String, symbol: String, color: NSColor, view: NSView)]
  private let table = NSTableView()
  private static let width: CGFloat = 460

  init(_ parts: Parts) {
    let model = parts.model
    let width = Self.width
    func shortcut(_ command: Command, _ title: String? = nil) -> (String, String?, NSView) {
      (title ?? command.title, nil, ShortcutField(command, model))
    }
    notice = parts.notice(width: width)
    panes = [
      ("General", "gearshape.fill", .systemGray, stack(.vertical, 16, [
        rows(width, [
          ("Open at login", nil, parts.miniSwitch("Open at login", \.opensAtLogin)),
          ("Hide menu bar icon", "Open SimpleShot again to get back to these settings.",
            parts.miniSwitch("Hide menu bar icon", \.hidesIcon)),
          ("Check for updates automatically", nil, stack(.horizontal, 10, [
            button("Check Now") {}, parts.miniSwitch("Check for updates automatically", \.updates),
          ])),
        ]),
        rows(width, [
          ("Save Folder", nil, stack(.horizontal, 8, [parts.folderPath(width: 180), parts.change()])),
          ("Also copy saved Captures", nil, parts.miniSwitch("Also copy saved Captures", \.copiesSaved)),
        ]),
        rows(width, [("Shortcuts", nil, parts.restore())]),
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
      ("Recordings", "record.circle.fill", .systemRed, rows(width, [
        ("Shortcut", "Starts and stops a Recording. Choose video or GIF, and audio, before it starts.",
          ShortcutField(.recording, model)),
      ])),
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
    let detailItem = NSSplitViewItem(viewController: detail)
    detailItem.titlebarSeparatorStyle = .none
    split.addSplitViewItem(detailItem)
    contentViewController = split
    toolbar = NSToolbar()
    toolbarStyle = .unified
    titlebarSeparatorStyle = .none
    setContentSize(CGSize(width: 190 + width + 40, height: 480))
    let pane = UserDefaults.standard.object(forKey: "Pane").map { _ in UserDefaults.standard.integer(forKey: "Pane") }
    table.selectRowIndexes([pane ?? 0], byExtendingSelection: false)
  }

  func numberOfRows(in tableView: NSTableView) -> Int { panes.count }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    let pane = panes[row]
    let icon = NSImageView(image: NSImage(systemSymbolName: pane.symbol, accessibilityDescription: nil)!)
    icon.contentTintColor = .white
    icon.symbolConfiguration = .init(pointSize: 11, weight: .medium)
    let tile = NSBox()
    tile.boxType = .custom
    tile.borderWidth = 0
    tile.cornerRadius = 5
    tile.fillColor = pane.color
    tile.contentViewMargins = .zero
    tile.contentView = icon
    tile.widthAnchor.constraint(equalToConstant: 20).isActive = true
    tile.heightAnchor.constraint(equalToConstant: 20).isActive = true
    return stack(.horizontal, 7, [tile, label(pane.title), NSView()])
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    guard panes.indices.contains(table.selectedRow) else { return }
    let pane = panes[table.selectedRow]
    title = pane.title
    detail.view.subviews.forEach { $0.removeFromSuperview() }
    let content = stack(.vertical, 16, [notice, pane.view])
    content.translatesAutoresizingMaskIntoConstraints = false
    detail.view.addSubview(content)
    NSLayoutConstraint.activate([
      content.topAnchor.constraint(equalTo: detail.view.safeAreaLayoutGuide.topAnchor, constant: 12),
      content.centerXAnchor.constraint(equalTo: detail.view.centerXAnchor),
      content.widthAnchor.constraint(equalToConstant: Self.width),
    ])
  }
}
