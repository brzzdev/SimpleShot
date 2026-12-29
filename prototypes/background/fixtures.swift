// PROTOTYPE for https://github.com/brzzdev/SimpleShot/issues/7, throwaway.
// Opens made-up windows, then captures each one and the wallpaper separately with ScreenCaptureKit.
// usage: fixtures <output directory> <wallpaper path>...
import AppKit
import ScreenCaptureKit

struct Captured: Codable {
	let appearance: String
	let bodyX, bodyY, bodyWidth, bodyHeight: Double
	let file: String
	let isKey: Bool
	let name: String
	let screenX, screenY: Double
}

struct Manifest: Codable {
	var scale: Double
	var screenHeight: Double
	var screenWidth: Double
	var wallpapers: [String]
	var windows: [Captured]
}

let output = URL(filePath: CommandLine.arguments[1])
let wallpapers = CommandLine.arguments.dropFirst(2).map { URL(filePath: $0) }

func write(_ image: CGImage, _ name: String) throws {
	let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
	let context = CGContext(
		data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
		space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
	context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
	let data = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
	try data.write(to: output.appending(path: name))
}

@MainActor func label(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSTextField {
	let label = NSTextField(wrappingLabelWithString: text)
	label.font = .systemFont(ofSize: size, weight: weight)
	return label
}

@MainActor func pinned(_ child: NSView, inset: CGFloat) -> NSView {
	let parent = NSView()
	child.translatesAutoresizingMaskIntoConstraints = false
	parent.addSubview(child)
	NSLayoutConstraint.activate([
		child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: inset),
		child.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -inset),
		child.topAnchor.constraint(equalTo: parent.safeAreaLayoutGuide.topAnchor, constant: inset),
	])
	return parent
}

let story = """
	The lighthouse at Pellin Point has been dark since the spring, and nobody in the village agrees on why. \
	The harbour log says the lamp was lit on the third of April. The baker says it was the ninth, because that \
	was the morning the bread did not rise.

	Every evening since, someone has walked up the cliff path with a lantern and left it on the bottom step. \
	By morning it is always at the top, burning, with the oil still full.
	"""

@MainActor func article(_ paragraphs: Int) -> NSView {
	let stack = NSStackView(views: [label("Notes from Pellin Point", 26, .bold), label("Chapter one", 13)])
	stack.orientation = .vertical
	stack.alignment = .leading
	stack.spacing = 14
	for _ in 0..<paragraphs { stack.addArrangedSubview(label(story, 15)) }
	return pinned(stack, inset: 32)
}

@MainActor func documentController() -> NSViewController {
	let split = NSSplitViewController()
	let sidebar = NSViewController()
	let rows = NSStackView(views: ["Lighthouse", "Harbour log", "The baker", "Tide tables", "Loose ends"].map { label($0, 13) })
	rows.orientation = .vertical
	rows.alignment = .leading
	rows.spacing = 12
	sidebar.view = pinned(rows, inset: 18)
	let detail = NSViewController()
	detail.view = article(3)
	let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
	sidebarItem.minimumThickness = 190
	split.addSplitViewItem(sidebarItem)
	split.addSplitViewItem(NSSplitViewItem(viewController: detail))
	return split
}

@MainActor func makeWindow(_ name: String, _ screen: NSScreen) -> NSWindow {
	let visible = screen.visibleFrame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
	let style: NSWindow.StyleMask = [.closable, .miniaturizable, .resizable, .titled]
	let window = NSWindow(contentRect: .zero, styleMask: style, backing: .buffered, defer: false)
	window.isReleasedWhenClosed = false
	window.title = name
	var frame = CGRect.zero
	switch name {
	case "document", "maximised":
		window.styleMask.insert(.fullSizeContentView)
		window.title = "Pellin Point"
		window.contentViewController = documentController()
		window.toolbar = NSToolbar(identifier: "document")
		window.toolbarStyle = .unified
		frame = name == "maximised" ? visible : CGRect(x: 420, y: 260, width: 900, height: 600)
	case "small":
		window.styleMask.remove(.resizable)
		window.title = "Tea timer"
		let progress = NSProgressIndicator()
		progress.isIndeterminate = false
		progress.doubleValue = 62
		let stack = NSStackView(views: [
			label("2:14", 34, .semibold), progress, NSButton(title: "Stop", target: nil, action: nil),
		])
		stack.orientation = .vertical
		stack.spacing = 12
		window.contentView = pinned(stack, inset: 20)
		frame = CGRect(x: 1180, y: 700, width: 280, height: 200)
	case "tall":
		window.title = "Pellin Point, chapter one"
		window.contentView = article(6)
		frame = CGRect(x: 120, y: visible.minY, width: 760, height: visible.height)
	default:
		window.title = "tides, 80×24"
		window.hasShadow = false
		let text = label(
			"~ % tides --port pellin --today\nHigh  04:12  5.1 m\nLow   10:31  0.9 m\nHigh  16:40  5.3 m\nLow   22:58  0.7 m\n~ % ", 13)
		text.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
		window.contentView = pinned(text, inset: 14)
		frame = CGRect(x: 560, y: 380, width: 640, height: 400)
	}
	window.setFrame(frame.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY), display: true)
	return window
}

@MainActor func run() async throws {
	try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
	let screen = NSScreen.screens.max { $0.backingScaleFactor < $1.backingScaleFactor }!
	print("screen", screen.frame, screen.backingScaleFactor)
	let scale = screen.backingScaleFactor
	var manifest = Manifest(
		scale: scale, screenHeight: screen.frame.height, screenWidth: screen.frame.width, wallpapers: [], windows: [])

	for (appearanceName, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
		NSApp.appearance = NSAppearance(named: appearance)
		for name in ["document", "maximised", "no-shadow", "small", "tall"] {
			let window = makeWindow(name, screen)
			NSApp.activate(ignoringOtherApps: true)
			window.makeKeyAndOrderFront(nil)
			try await Task.sleep(for: .seconds(1))
			let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
			let target = content.windows.first { $0.windowID == CGWindowID(window.windowNumber) }!
			let filter = SCContentFilter(desktopIndependentWindow: target)
			let configuration = SCScreenshotConfiguration()
			configuration.showsCursor = false
			configuration.ignoreShadows = true
			let body = try await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: configuration).sdrImage!
			configuration.ignoreShadows = false
			let shadowed = try await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: configuration).sdrImage!
			let file = "\(name)-\(appearanceName)"
			try write(body, "\(file)-body.png")
			try write(shadowed, "\(file).png")
			let origin = bodyOrigin(shadowed, body)
			manifest.windows.append(Captured(
				appearance: appearanceName, bodyX: origin.x, bodyY: origin.y, bodyWidth: Double(body.width),
				bodyHeight: Double(body.height), file: file, isKey: window.isKeyWindow && NSApp.isActive, name: name,
				screenX: (window.frame.minX - screen.frame.minX) * scale, screenY: (screen.frame.maxY - window.frame.maxY) * scale))
			print(file, "body", body.width, body.height, "with shadow", shadowed.width, shadowed.height, "at", origin, "key", window.isKeyWindow, NSApp.isActive)
			window.orderOut(nil)
		}
	}

	for url in wallpapers {
		try NSWorkspace.shared.setDesktopImageURL(url, for: screen)
		try await Task.sleep(for: .seconds(4))
		let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
		let candidates = content.windows.filter {
			$0.owningApplication?.bundleIdentifier == "com.apple.WindowManager" && ($0.title ?? "").hasPrefix("Wallpaper") && $0.frame.size == screen.frame.size
		}
		let configuration = SCScreenshotConfiguration()
		configuration.showsCursor = false
		let image = try await SCScreenshotManager.captureScreenshot(
			contentFilter: SCContentFilter(desktopIndependentWindow: candidates.first!), configuration: configuration).sdrImage!
		let name = "wallpaper-" + url.deletingPathExtension().lastPathComponent.lowercased().replacing(" ", with: "-")
		try write(image, "\(name).png")
		manifest.wallpapers.append(name)
		print(name, image.width, image.height)
	}
	let encoder = JSONEncoder()
	encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
	try encoder.encode(manifest).write(to: output.appending(path: "manifest.json"))
}

// The shadow is symmetrical left to right, so x is half the added width; y is where the centre column first turns opaque.
func bodyOrigin(_ shadowed: CGImage, _ body: CGImage) -> CGPoint {
	guard shadowed.width > body.width else { return .zero }
	let rep = NSBitmapImageRep(cgImage: shadowed)
	let y = (0..<shadowed.height).first { rep.colorAt(x: shadowed.width / 2, y: $0)!.alphaComponent > 0.95 } ?? 0
	return CGPoint(x: (shadowed.width - body.width) / 2, y: y)
}

NSApplication.shared.setActivationPolicy(.regular)
Task { @MainActor in
	do { try await run(); exit(0) } catch { print("failed:", error); exit(1) }
}
NSApplication.shared.run()
